{ config, lib, pkgs, modulesPath, plasma-manager, installTemplate, flakeSources, defaultBaseRepo, ... }:

# The live installer ISO: nixpkgs' Plasma 6 Calamares image, with the last
# install step swapped for one that sets the machine up as a small flake in
# /etc/nix-config (see ../../template) following a shared base repo on GitHub,
# instead of a standalone /etc/nixos. A "Base configuration" page lets the
# user pick that repo; it defaults to defaultBaseRepo (see ../../flake.nix).
#
# Works offline. The ISO carries:
#   - a copy of the base (this repo minus installs/, so no estate's config
#     leaks onto the disc), used when the chosen repo can't be reached or
#     doesn't build, and kept on the machine as /etc/aviuos-base;
#   - the template machine built as a complete system (UEFI and BIOS), so
#     installing mostly copies store paths instead of downloading them;
#   - the source of every flake input, so evaluation needs no network.
# A real machine differs from the template in hostname, user and hardware, so
# a few dozen small derivations (/etc, the initrd, the home-manager
# generation) are still built during the install; their build tools are
# included below.

let
  # The repo root, as copied into the store along with this flake.
  repoRoot = ../../../..;

  # The base as shipped on the ISO: everything except installs/.
  repoSrc = builtins.path {
    name   = "aviuos-base";
    path   = repoRoot;
    filter = path: _type:
      let rel = lib.removePrefix (toString repoRoot + "/") (toString path); in
      !(lib.elem rel [ "installs" ".git" ".direnv" ])
      && !(lib.hasPrefix "result" rel)
      && !(lib.hasPrefix ".devenv" rel);
  };

  template = ../../template;

  # Runs as root (via pkexec) from the Calamares job.
  aviuosInstall = pkgs.writeShellApplication {
    name = "aviuos-install";
    runtimeInputs = [
      pkgs.coreutils pkgs.gnused pkgs.jq pkgs.git
      config.nix.package
      config.system.build.nixos-install
    ];
    text = ''
      root=$1 machine=$2 hardware=$3 base=''${4:-}

      # The repo ends up quoted in flake.nix, so only accept flake-reference
      # characters; anything else falls back to the default.
      if [ -z "$base" ] || ! [[ $base =~ ^[A-Za-z0-9+:/._~?=\&%@-]+$ ]]; then
        base=${lib.escapeShellArg defaultBaseRepo}
      fi

      host=$(jq -r .hostname "$machine")
      user=$(jq -r .username "$machine")
      repo=$root/etc/nix-config
      backup=/etc/aviuos-base
      git=(git -C "$repo" -c user.name="aviuos installer" -c user.email="root@$host")

      # The fallback base, as a real directory (not a store symlink) at the
      # same path on the live system and on the target, so a flake.lock that
      # points at it is valid both during the install and after it.
      if [ ! -d "$backup" ]; then
        cp -rT ${repoSrc} "$backup"
        chmod -R u+w "$backup"
      fi
      mkdir -p "$root/etc"
      cp -rT "$backup" "$root$backup"

      echo "Writing this machine's configuration to /etc/nix-config"
      cp -rT --no-preserve=mode,ownership ${template} "$repo"
      [ "$host" = machine ] || mv "$repo/hosts/machine" "$repo/hosts/$host"
      [ "$user" = user ]    || mv "$repo/users/user"    "$repo/users/$user"
      install -m644 "$machine"  "$repo/machine.json"
      install -m644 "$hardware" "$repo/hosts/$host/hardware-configuration.nix"
      sed -i "s|^  inputs.nix-base.url = .*|  inputs.nix-base.url = \"$base\";|" "$repo/flake.nix"

      # Flakes only see files git knows about; the history also records
      # every base update auto-update applies later.
      "''${git[@]}" init -q -b main
      "''${git[@]}" add -A
      "''${git[@]}" commit -q -m "Install $host from the aviuos ISO"

      echo "Fetching the base configuration from $base"
      # connect-timeout: offline, give up quickly rather than hang.
      if nix flake lock "$repo" --option connect-timeout 5 \
         && nix eval --raw --option connect-timeout 5 \
              "$repo#nixosConfigurations.$host.config.system.build.toplevel.drvPath" >/dev/null
      then
        echo "Using the base from $base"
      else
        echo "Could not fetch or build $base; using the copy from the installer."
        echo "Auto-update switches to $base once the machine is online."
        rm -f "$repo/flake.lock"
        nix flake lock "$repo" --override-input nix-base "path:$backup"
      fi
      "''${git[@]}" add flake.lock
      "''${git[@]}" commit -q -m "Lock the base configuration"

      chmod 755 "$root"

      echo "Installing $host"
      # build-dir: the chroot store sits under /tmp, which Nix refuses as a
      # parent of its build directory.
      exec nixos-install \
        --no-root-passwd \
        --root "$root" \
        --flake "$repo#$host" \
        --log-format internal-json \
        --option connect-timeout 5 \
        --option build-dir /nix/var/nix/builds
    '';
  };

  calamares = ../../calamares;

  assets = config.aviuos.assets;
  colors = config.lib.stylix.colors.withHashtag;
in
{
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-graphical-calamares-plasma6.nix"
  ];

  nixpkgs.overlays = [
    (final: prev: {
      calamares-nixos-extensions = prev.calamares-nixos-extensions.overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          # The install job.
          mkdir -p $out/lib/calamares/modules/aviuos
          cp ${calamares}/module.desc $out/lib/calamares/modules/aviuos/module.desc
          substitute ${calamares}/main.py $out/lib/calamares/modules/aviuos/main.py \
            --replace-fail @aviuosInstall@ ${aviuosInstall}/bin/aviuos-install

          # The "Base configuration" page.
          cp ${calamares}/baserepo.conf $out/etc/calamares/modules/baserepo.conf
          substitute "${calamares}/notesqml@baserepo.qml" \
            "$out/share/calamares/branding/nixos/notesqml@baserepo.qml" \
            --replace-fail @defaultBase@ ${lib.escapeShellArg defaultBaseRepo}

          # aviuos branding: the logo in place of the NixOS one, and the
          # sidebar in the Stylix palette rather than NixOS blue.
          branding=$out/share/calamares/branding/nixos
          cp ${assets.logo-small.path} $branding/aviuos-icon.png
          cp ${assets.logo.path}       $branding/aviuos-logo.png
          sed -i \
            -e 's|^    productIcon: .*|    productIcon:         "aviuos-icon.png"|' \
            -e 's|^    productLogo: .*|    productLogo:         "aviuos-icon.png"|' \
            -e 's|^    productWelcome: .*|    productWelcome:      "aviuos-logo.png"|' \
            -e 's|^   SidebarBackground: .*|   SidebarBackground:        "${colors.base01}"|' \
            -e 's|^   SidebarText: .*|   SidebarText:              "${colors.base05}"|' \
            -e 's|^   SidebarTextCurrent: .*|   SidebarTextCurrent:       "${colors.base00}"|' \
            -e 's|^   SidebarBackgroundCurrent: .*|   SidebarBackgroundCurrent: "${colors.base0D}"|' \
            $branding/branding.desc
          grep -q aviuos-logo.png $branding/branding.desc \
            || { echo "branding.desc patch failed" >&2; exit 1; }

          # Run our job instead of the stock one, and show the base page where
          # the desktop picker and unfree notice were: the profile fixes the
          # desktop, and the base allows unfree packages.
          settings=$out/etc/calamares/settings.conf
          sed -i \
            -e 's/^  - nixos$/  - aviuos/' \
            -e 's/^- module:   nixos$/- module:   aviuos/' \
            -e '/^  - packagechooser$/d' \
            -e 's/^  - notesqml@unfree$/  - notesqml@baserepo/' \
            -e '/^instances:$/a - id:       baserepo\n  module:   notesqml\n  config:   baserepo.conf' \
            "$settings"
          for want in '^  - aviuos$' '^  - notesqml@baserepo$' '^- id:       baserepo$'; do
            grep -q "$want" "$settings" || { echo "settings.conf patch failed: $want" >&2; exit 1; }
          done
        '';
      });
    })
  ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  # virt-manager (libosinfo) recognises an ISO by its exact volume label, and
  # knows NixOS's as nixos-graphical-<release>-<arch>; the Plasma image's own
  # label (nixos-plasma6-...) isn't on its list, so it would ask for the OS.
  isoImage.volumeID = lib.mkForce
    "nixos-graphical-${config.system.nixos.release}-${pkgs.stdenv.hostPlatform.uname.processor}";

  # The live session gets the same look as an installed machine: dark Stylix
  # theme, wallpaper, icon theme and the aviuos logo on the launcher, applied
  # to the live user (nixos) through home-manager.
  aviuos.windowManager.session = "plasma6";
  aviuos.plasmaLook.enable     = true;
  home-manager = {
    useGlobalPkgs   = true;
    useUserPackages = true;
    sharedModules   = [ plasma-manager.homeModules.plasma-manager ];
    users.nixos.home.stateVersion = config.system.stateVersion;
  };

  environment.systemPackages = [ aviuosInstall pkgs.git ];

  isoImage.storeContents = [
    installTemplate.config.system.build.toplevel
    # The template boots with systemd-boot; this is it again with GRUB, so a
    # legacy-BIOS install doesn't have to compile GRUB and its tooling.
    (installTemplate.extendModules {
      modules = [{
        boot.loader.systemd-boot.enable      = lib.mkForce false;
        boot.loader.efi.canTouchEfiVariables = lib.mkForce false;
        boot.loader.grub = {
          enable = lib.mkForce true;
          device = lib.mkForce "nodev";
        };
      }];
    }).config.system.build.toplevel
  ]
  # Build tools for the ~60 small derivations that differ per machine (/etc,
  # the initrd, the kernel-module tree, the home-manager generation). Found by
  # diffing a sample install's derivations against the template's; re-check
  # that way if an offline install ever reports something missing.
  ++ (with pkgs; [
    stdenv stdenvNoCC
    perl lndir jq cpio zstd xz kmod makeInitrdNGTool
    shellcheck-minimal libxslt desktop-file-utils
    makeShellWrapper findXMLCatalogs
  ])
  ++ flakeSources;
}
