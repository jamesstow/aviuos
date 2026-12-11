{ config, lib, pkgs, modulesPath, plasma-manager, installTemplate, flakeSources, ... }:

# The live installer ISO: nixpkgs' Plasma 6 Calamares image, with the last
# install step swapped for one that sets the machine up as a small flake in
# /etc/nix-config (see ../../template) following a shared base repo, instead
# of a standalone /etc/nixos. The name, the base repo, the copy of the base
# on the disc and the template are aviuos.installer options (./options.nix),
# set by ../../flake.nix; a downstream flake building its own ISO sets its
# own. The Users page takes an optional GitHub account (account picture,
# SSH login keys); the "Source" page can install from an existing
# configuration repository instead of the template, public or private (with
# an SSH key made at boot).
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
  installer = config.aviuos.installer;
  template  = installer.template;

  # aviuos.installer.fixedUser: that account on the Users page, fixed, so
  # only its password is asked (usersq.qml also hides the GitHub account).
  fixedUserPresets = lib.optionalString (installer.fixedUser != null) ''
    cat >> $out/etc/calamares/modules/usersq.conf <<EOF
    presets:
        fullName:
            value: ${builtins.toJSON installer.fixedUser.fullName}
            editable: false
        loginName:
            value: ${builtins.toJSON installer.fixedUser.login}
            editable: false
    EOF
  '';

  # The SSH key for cloning a private configuration repository: made at
  # boot (aviuos-installer-key below), its public half shown on the
  # "Accounts and configuration" page, and handed to the new user.
  sshKey = "/run/aviuos-installer/id_ed25519";

  # What this machine is, as Features page item ids, detected at boot
  # (aviuos-installer-hardware below) so the page can preselect them:
  # Framework or Pi 5, AMD or NVIDIA graphics, a laptop (battery, or a
  # laptop chassis), a USB UPS (APC, CyberPower, Eaton), and a QEMU/KVM or
  # VirtualBox virtual machine (with its guest tools). Anything else stays
  # Generic PC.
  hardwareFile = "/run/aviuos-installer/hardware.json";
  detectHardware = pkgs.writeShellApplication {
    name = "aviuos-detect-hardware";
    runtimeInputs = [ pkgs.coreutils pkgs.gnugrep pkgs.jq config.systemd.package ];
    text = ''
      ids=()
      has_display() {  # a PCI display controller from this vendor
        local d
        for d in /sys/bus/pci/devices/*; do
          [[ $(cat "$d/class") == 0x03* && $(cat "$d/vendor") == "$1" ]] && return 0
        done
        return 1
      }
      has_usb() {
        grep -qx "$1" /sys/bus/usb/devices/*/idVendor 2>/dev/null
      }
      if grep -qi framework /sys/class/dmi/id/sys_vendor 2>/dev/null; then ids+=(framework); fi
      if grep -qai "raspberry pi 5" /proc/device-tree/model 2>/dev/null; then ids+=(pi5); fi
      if has_display 0x10de; then ids+=(graphics.nvidia); fi
      if has_display 0x1002; then ids+=(graphics.amd); fi
      chassis=$(cat /sys/class/dmi/id/chassis_type 2>/dev/null || true)
      battery=no
      for b in /sys/class/power_supply/BAT*; do [ -e "$b" ] && battery=yes; done
      if [ $battery = yes ] || [[ " 8 9 10 14 31 32 " == *" $chassis "* ]]; then ids+=(laptop); fi
      case "$(systemd-detect-virt --vm 2>/dev/null || true)" in
        kvm|qemu) ids+=(qemuGuest) ;;
        oracle)   ids+=(virtualboxGuest) ;;
      esac
      if has_usb 0764 || has_usb 051d || has_usb 0463; then ids+=(ups); fi
      jq -cn '$ARGS.positional' --args "''${ids[@]}"
    '';
  };

  # Runs as root (via pkexec) from the Calamares job.
  aviuosInstall = pkgs.writeShellApplication {
    name = "aviuos-install";
    runtimeInputs = [
      pkgs.coreutils pkgs.gnused pkgs.jq pkgs.git pkgs.curl pkgs.openssh
      config.nix.package
      config.system.build.nixos-install
    ];
    text = ''
      # install.json (from the "Accounts and configuration" page, checked by
      # the Calamares job): { github, repo, private, hostMode, host }.
      root=$1 machine=$2 hardware=$3 features=$4 settings=$5

      # The base a new configuration follows. Not asked in the installer:
      # a downstream flake building its own ISO sets
      # aviuos.installer.defaultBaseRepo.
      base=${lib.escapeShellArg installer.defaultBaseRepo}

      host=$(jq -r .host "$settings")
      user=$(jq -r .username "$machine")
      github=$(jq -r .github "$settings")
      url=$(jq -r .repo "$settings")
      private=$(jq -r .private "$settings")
      hostMode=$(jq -r .hostMode "$settings")
      repo=$root/etc/nix-config
      backup=/etc/aviuos-base
      key=${sshKey}
      git=(git -C "$repo" -c user.name="aviuos installer" -c user.email="root@$host")

      fail() { echo "$*" >&2; exit 1; }

      # The fallback base, as a real directory (not a store symlink) at the
      # same path on the live system and on the target, so a flake.lock that
      # points at it is valid both during the install and after it.
      if [ ! -d "$backup" ]; then
        cp -rT ${installer.baseSource} "$backup"
        chmod -R u+w "$backup"
      fi
      mkdir -p "$root/etc"
      cp -rT "$backup" "$root$backup"

      # A host from the template: hosts/<host>, with this machine's answers.
      add_host() {
        [ -e "$repo/hosts/$host" ] && fail "The repository already has a host called $host. Go back and pick it as an existing host, or choose another name."
        mkdir -p "$repo/hosts"
        cp -rT --no-preserve=mode,ownership ${template}/hosts/machine "$repo/hosts/$host"
        install -m644 "$machine"  "$repo/hosts/$host/machine.json"
        install -m644 "$features" "$repo/hosts/$host/features.nix"
      }

      # The user from the template, unless the repository has them already.
      add_user() {
      ${if installer.templateUser == null then ''
        # No accounts in this template's config (templateUser = null).
        :
      '' else ''
        [ -e "$repo/users/$user" ] && return 0
        mkdir -p "$repo/users"
        cp -rT --no-preserve=mode,ownership ${template}/users/${installer.templateUser} "$repo/users/$user"
        jq '{ username, fullname, stateVersion }' "$machine" > "$repo/users/$user/user.json"
      ''}
      }

      if [ -z "$url" ]; then
        echo "Writing this machine's configuration to /etc/nix-config"
        mkdir -p "$repo"
        cp --no-preserve=mode,ownership ${template}/flake.nix "$repo/flake.nix"
        add_host
        add_user
        sed -i "s|^  inputs.nix-base.url = .*|  inputs.nix-base.url = \"$base\";|" "$repo/flake.nix"
        # Flakes only see files git knows about; the history also records
        # every base update auto-update applies later.
        "''${git[@]}" init -q -b main
      else
        echo "Cloning $url into /etc/nix-config"
        if [ "$private" = true ]; then
          GIT_SSH_COMMAND="ssh -i $key -o IdentitiesOnly=yes -o StrictHostKeyChecking=accept-new -o UserKnownHostsFile=$key.known_hosts"
          export GIT_SSH_COMMAND
        fi
        git clone -q "$url" "$repo" \
          || fail "Couldn't clone $url. For a private repository, check the key shown in the installer was added to it."
        if [ "$hostMode" = new ]; then
          add_host
          add_user
        else
          [ -d "$repo/hosts/$host" ] \
            || fail "The repository has no hosts/$host. Go back and choose one of its hosts, or a new one."
        fi
      fi
      install -m644 "$hardware" "$repo/hosts/$host/hardware-configuration.nix"

      # The GitHub account's picture and public SSH keys, next to the user
      # (the template's user module picks them up). Best effort: offline, or
      # an account without keys, just goes without.
      if [ -n "$github" ] && [ -d "$repo/users/$user" ]; then
        curl -fsSL --max-time 15 "https://github.com/$github.png?size=256" \
          -o "$repo/users/$user/avatar.png" || rm -f "$repo/users/$user/avatar.png"
        if curl -fsSL --max-time 15 "https://github.com/$github.keys" -o "$repo/users/$user/github.keys" \
           && [ -s "$repo/users/$user/github.keys" ]; then :; else rm -f "$repo/users/$user/github.keys"; fi
      fi

      "''${git[@]}" add -A
      "''${git[@]}" commit -q -m "Install $host from the aviuos ISO"

      if [ -z "$url" ]; then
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
      else
        # The repository's own lock and inputs; it has to evaluate as is.
        nix eval --raw "$repo#nixosConfigurations.$host.config.system.build.toplevel.drvPath" >/dev/null \
          || fail "nixosConfigurations.$host in $url doesn't evaluate (see above). It needs to build with the aviuos base's lib.mkOutputs and a hosts/ directory."
        echo "Committed locally; push /etc/nix-config from the new machine when ready."
      fi

      chmod 755 "$root"

      echo "Installing $host"
      # build-dir: the chroot store sits under /tmp, which Nix refuses as a
      # parent of its build directory.
      nixos-install \
        --no-root-passwd \
        --root "$root" \
        --flake "$repo#$host" \
        --log-format internal-json \
        --option connect-timeout 5 \
        --option build-dir /nix/var/nix/builds

      # The installer's SSH key, for a private repository: now the user's
      # own, so the new machine can pull and push it too.
      if [ "$private" = true ] && ids=$(grep "^$user:" "$root/etc/passwd" | cut -d: -f3,4); then
        install -d -m700 "$root/home/$user/.ssh"
        install -m600 "$key"     "$root/home/$user/.ssh/id_ed25519"
        install -m644 "$key.pub" "$root/home/$user/.ssh/id_ed25519.pub"
        chown -R "$ids" "$root/home/$user/.ssh"
      fi
    '';
  };

  calamares = ../../calamares;

  assets = config.aviuos.assets;

  # The "Features" page's list, in sections. Everything is read from the
  # template machine, so the text and the defaults are always those of the
  # code being installed.
  #
  #   Hardware  one choice: generic PC, or one of modules/hardware/<name>
  #   Graphics  any number: the vendor modules in modules/hardware/graphics
  #   features  one section per features/<name>, from its _info (see
  #             lib/mkFeature.nix): a tick for the standard set, which
  #             expands to the individual apps and the extras
  #   the rest  every modules/system module with an enable switch, titled by
  #             its option description and explained by the first paragraph
  #             of its module's header comment, in the section
  #             moduleSections puts it in ("Other" if none)
  #
  # An id is the option path under aviuos ("podman", "graphics.nvidia",
  # "features.gaming", "features.gaming.steam"); the install job and the
  # template turn the choices back into aviuos.<id>.enable.

  # Plumbing every install needs (locale, Nix settings), theming that the
  # look drives (theme, icons), and telemetry, which pushes to one
  # particular homelab.
  hiddenFeatures = [ "locale" "nixSettings" "theme" "icons" "telemetry" ];

  moduleSections = {
    "Desktop"             = [ "plasmaLook" "greeter" "plymouth" "audio" "bluetooth" "printing" "appstore" ];
    "Containers and VMs"  = [ "podman" "k3s" "virtualisation" ];
    "Power and devices"   = [ "laptop" "ups" "openrgb" ];
    "System"              = [ "autoUpdate" "tools" "terminal" ];
  };
  sectionOrder = [ "Desktop" "Containers and VMs" "Power and devices" "System" "Other" ];

  # "Whether to enable KVM virtual machines (...)." -> "KVM virtual machines (...)"
  featureTitle = desc:
    let
      t  = lib.removeSuffix "." (lib.removePrefix "Whether to enable " desc);
      t' = lib.removePrefix "Enable " t;
    in lib.toUpper (lib.substring 0 1 t') + lib.substring 1 (-1) t';

  # The module file's opening comment, up to its first blank comment line.
  # (A module imported as a directory is declared by the directory.)
  headerComment = decl:
    let
      file  = if lib.pathIsDirectory decl then "${decl}/default.nix" else decl;
      lines = lib.splitString "\n" (builtins.readFile file);
      # Up to (not including) the first element that fails pred.
      takeWhile = pred: xs:
        lib.take (lib.lists.findFirstIndex (x: !(pred x)) (lib.length xs) xs) xs;
      para = takeWhile (l: lib.hasPrefix "#" l && l != "#") (lib.drop 2 lines);
      text = lib.concatMapStringsSep " " (l: lib.removePrefix "# " l) para;
      # Just the first sentence: the rest is usually notes for whoever
      # edits the module, not for someone choosing it.
      first = lib.head (lib.splitString ". " text);
    in if first == text then text else first + ".";

  tOpts = installTemplate.options.aviuos;
  # The template's aviuos settings for a role (aviuos.installer.roles), or
  # as it is when there are none: the Features page starts from these.
  roleConfig = role:
    if role == "" then installTemplate.config.aviuos
    else (installTemplate.extendModules {
      modules = [{ aviuos.role = role; }];
    }).config.aviuos;

  # The Features page's sections, with their defaults from tCfg.
  featuresFor = tCfg: let

  feature = path: o: {
    id          = lib.concatStringsSep "." path;
    title       = featureTitle o.enable.description;
    description = headerComment (lib.head o.enable.declarations);
    default     = lib.getAttrFromPath (path ++ [ "enable" ]) tCfg;
  };

  byTitle = lib.sort (a: b: lib.toLower a.title < lib.toLower b.title);

  # Top-level aviuos.<name> modules with an enable switch, declared in
  # modules/<dir>/.
  modulesIn = dir: lib.filterAttrs (name: o:
    o ? enable && o.enable ? declarations
    && lib.hasInfix "/modules/${dir}/" (lib.head o.enable.declarations)
    && !(lib.elem name hiddenFeatures)) tOpts;

  # Settings shown under an item while it's ticked, by item id. Each is an
  # option under aviuos that the page records in aviuos_choices.
  #   time: { option, label, default }   an hour and minute ("04:00")
  itemSettings = {
    autoUpdate.time = {
      option  = "autoUpdate.time";
      label   = "Every night at";
      default = tCfg.autoUpdate.time;
    };
  };

  systemFeatures = lib.mapAttrsToList (n: o: feature [ n ] o // (itemSettings.${n} or { }))
    (modulesIn "system");
  sectionOf = f: lib.findFirst (s: lib.elem f.id moduleSections.${s}) "Other"
    (lib.attrNames moduleSections);

  hardwareModels = byTitle (lib.mapAttrsToList (n: o: feature [ n ] o)
    (lib.filterAttrs (n: _: n != "graphics") (modulesIn "hardware")));

  # kind: "single" (one of, radio buttons), "multi" (any of), or "feature"
  # (a features/<name>: the section has its own id and default, and its
  # items are the apps).
  hardwareSection = {
    name  = "Hardware";
    kind  = "single";
    items = [{
      id          = "";
      title       = "Generic PC";
      description = "Any other desktop or laptop. Nothing model-specific is added.";
      default     = !(lib.any (m: m.default) hardwareModels);
    }] ++ hardwareModels;
  };

  graphicsSection = {
    name  = "Graphics";
    kind  = "multi";
    items = byTitle (lib.mapAttrsToList (n: o: feature [ "graphics" n ] o)
      (lib.filterAttrs (_: o: o ? enable) tOpts.graphics));
  };

  # Standard apps first, then the extras, each alphabetical.
  featureSection = name: info: {
    inherit (info) title description order;
    name    = info.title;
    kind    = "feature";
    id      = "features.${name}";
    default = tCfg.features.${name}.enable;
    # Which of the ticked apps is the default, for the features that have
    # one: the string option it sets, and its value on the template.
    defaultChoice = {
      browsers = {
        option  = "features.browsers.selected";
        label   = "Default browser";
        default = tCfg.features.browsers.selected;
      };
    }.${name} or null;
    items =
      let
        apps = lib.mapAttrsToList (app: a: {
          id       = "features.${name}.${app}";
          inherit (a) title description;
          standard = a.default;
          default  = tCfg.features.${name}.${app}.enable;
        }) info.apps;
        split = lib.partition (a: a.standard) apps;
      in byTitle split.right ++ byTitle split.wrong;
  };

  featureSections = lib.sort (a: b: a.order < b.order)
    (lib.mapAttrsToList (name: f: featureSection name f._info) tCfg.features);

  features =
    [ hardwareSection graphicsSection ]
    ++ featureSections
    ++ lib.filter (s: s.items != [ ]) (map (name: {
      inherit name;
      kind  = "multi";
      items = byTitle (lib.filter (f: sectionOf f == name) systemFeatures);
    }) sectionOrder);

  in features;

  # The roles to offer, in order ([] for none), and the Features page's
  # sections for each, by role ("" when there are none).
  roles = lib.sort (a: b: a.order < b.order || (a.order == b.order && a.id < b.id))
    (lib.mapAttrsToList (id: r: { inherit id; inherit (r) title description order; })
      installer.roles);
  featuresByRole =
    if roles == [ ] then { "" = featuresFor (roleConfig ""); }
    else lib.listToAttrs (map (r: lib.nameValuePair r.id (featuresFor (roleConfig r.id))) roles);

  featuresJson = pkgs.writeText "aviuos-features.json" (builtins.toJSON featuresByRole);
  rolesJson    = pkgs.writeText "aviuos-roles.json" (builtins.toJSON roles);
  colors = config.lib.stylix.colors.withHashtag;

  # The theme's background colour with the logo centred near the top, for
  # the boot menus. size is the canvas, logo the logo's height, top the gap
  # above it (kept clear of the menu, which starts 20% down in GRUB).
  #
  # 8-bit RGB PNG: GRUB and syslinux can't read 16-bit PNGs (ImageMagick's
  # default here, from the 16-bit logo), and draw them as coloured noise.
  bootBackground = name: size: logo: top:
    pkgs.runCommand name { nativeBuildInputs = [ pkgs.imagemagick ]; } ''
      magick -size ${size} xc:${colors.base00} \
        \( ${assets.logo-small.path} -resize x${toString logo} \) \
        -gravity north -geometry +0+${toString top} -composite \
        -depth 8 -type TrueColor PNG24:$out
    '';

  # Stylix's GRUB theme (colours and font), with the logo as its background.
  grubTheme = pkgs.runCommand "aviuos-grub-theme" { } ''
    cp -r ${config.boot.loader.grub.theme} $out
    chmod -R u+w $out
    cp ${bootBackground "grub-background.png" "1920x1080" 150 30} $out/background.png
  '';
in
{
  imports = [
    "${modulesPath}/installer/cd-dvd/installation-cd-graphical-calamares-plasma6.nix"
    ./options.nix
  ];


  systemd.services.aviuos-installer-hardware = {
    description = "Detect this machine's hardware for the installer";
    wantedBy    = [ "multi-user.target" ];
    before      = [ "display-manager.service" ];
    serviceConfig.Type = "oneshot";
    script = ''
      install -d -m755 "$(dirname ${hardwareFile})"
      ${lib.getExe detectHardware} > ${hardwareFile}
    '';
  };

  systemd.services.aviuos-installer-key = {
    description = "Generate the installer's SSH key";
    wantedBy    = [ "multi-user.target" ];
    before      = [ "display-manager.service" ];
    path        = [ pkgs.openssh ];
    serviceConfig.Type = "oneshot";
    script = ''
      install -d -m755 "$(dirname ${sshKey})"
      [ -e ${sshKey} ] || ssh-keygen -q -t ed25519 -N "" -C aviuos-installer -f ${sshKey}
      chmod 644 ${sshKey}.pub
    '';
  };

  nixpkgs.overlays = [
    # Calamares pages are QML, which may only read local files (the SSH
    # public key) with QML_XHR_ALLOW_FILE_READ set. Calamares starts through
    # pkexec, which drops the environment, so it's set by a wrapper.
    #
    # pkexec only lets a program keep the display (allow_gui) when it's the
    # exact path its polkit action names, so the wrapper gets its own copy
    # of the action pointing at itself; with the original's path, Calamares
    # started with no display and crashed.
    (final: prev: {
      calamares-nixos = final.symlinkJoin {
        name  = "calamares-nixos-aviuos";
        paths = [ prev.calamares-nixos ];
        nativeBuildInputs = [ final.makeWrapper ];
        postBuild = ''
          wrapProgram $out/bin/calamares --set QML_XHR_ALLOW_FILE_READ 1

          policy=share/polkit-1/actions/io.calamares.calamares.policy
          original=$(readlink -f $out/$policy)
          rm $out/$policy
          sed 's|\(<annotate key="org.freedesktop.policykit.exec.path">\)[^<]*|\1'"$out"'/bin/calamares|' \
            "$original" > $out/$policy
          grep -q "exec.path\">$out/bin/calamares<" $out/$policy \
            || { echo "calamares polkit policy patch failed" >&2; exit 1; }
        '';
      };
    })
    (final: prev: {
      calamares-nixos-extensions = prev.calamares-nixos-extensions.overrideAttrs (old: {
        postInstall = (old.postInstall or "") + ''
          # The install job.
          mkdir -p $out/lib/calamares/modules/aviuos
          cp ${calamares}/module.desc $out/lib/calamares/modules/aviuos/module.desc
          # After Calamares' users job: the password from Key Vault, if any.
          mkdir -p $out/lib/calamares/modules/aviuospassword
          cp ${calamares}/password.desc $out/lib/calamares/modules/aviuospassword/module.desc
          cp ${calamares}/password.py   $out/lib/calamares/modules/aviuospassword/password.py
          substitute ${calamares}/main.py $out/lib/calamares/modules/aviuos/main.py \
            --replace-fail @aviuosInstall@ ${aviuosInstall}/bin/aviuos-install

          # The "Accounts and configuration" page.
          cp ${calamares}/setup.conf $out/etc/calamares/modules/setup.conf
          substitute "${calamares}/notesqml@setup.qml" \
            "$out/share/calamares/branding/nixos/notesqml@setup.qml" \
            --replace-fail @sshPublicKey@ ${sshKey}.pub

          # The "Features" page, with the feature list baked in.
          cp ${calamares}/features.conf $out/etc/calamares/modules/features.conf
          substitute "${calamares}/notesqml@features.qml" \
            "$out/share/calamares/branding/nixos/notesqml@features.qml" \
            --replace-fail @features@ "$(cat ${featuresJson})" \
            --replace-fail @roles@ "$(cat ${rolesJson})" \
            --replace-fail @hardwareFile@ ${hardwareFile}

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

          # At least 4 GB of RAM: below that the install runs out of memory
          # part-way, even with zram (see zramSwap). Calamares' own check is
          # 2 GB, and says so up front instead of failing half-installed.
          sed -i 's|^\( *requiredRam: *\).*|\14.0|' $out/etc/calamares/modules/welcome.conf
          grep -q 'requiredRam: *4.0' $out/etc/calamares/modules/welcome.conf \
            || { echo "welcome.conf requiredRam patch failed" >&2; exit 1; }

          # Ask "What is the name of this computer?" on the Users page. NixOS's
          # config hides it (location: None) and the machine came out as
          # "nixos". Transient shows the field without Calamares writing it;
          # the aviuos job makes it networking.hostName and hosts/<name>.
          sed -i '/^hostname:/,/^[^ ]/ s|^\(  location: *\)None|\1Transient|' \
            $out/etc/calamares/modules/users.conf
          sed -n '/^hostname:/,/^[^ ]/p' $out/etc/calamares/modules/users.conf | grep -q 'location: *Transient' \
            || { echo "users.conf hostname patch failed" >&2; exit 1; }

          # The Users page as QML (usersq), so it can ask for a GitHub account
          # (calamares/usersq.qml): the same settings as the stock users page,
          # plus where to find the page.
          { cat $out/etc/calamares/modules/users.conf; echo; echo "qmlSearch: branding"; } \
            > $out/etc/calamares/modules/usersq.conf
          ${fixedUserPresets}
          substitute ${calamares}/usersq.qml $out/share/calamares/branding/nixos/usersq.qml \
            --replace-fail @signIn@ "$(cat ${pkgs.writeText "aviuos-signin.json" (builtins.toJSON installer.signIn)})" \
            --replace-fail @keyVault@ "$(cat ${pkgs.writeText "aviuos-keyvault.json" (builtins.toJSON installer.passwordFromKeyVault)})"

          # Internet is a warning, not a requirement: the ISO installs
          # offline (the base and the standard system are on the disc).
          sed -i '/^    required:/,$ {/^        - internet$/d}' \
            $out/etc/calamares/modules/welcome.conf
          if sed -n '/^    required:/,$p' $out/etc/calamares/modules/welcome.conf | grep -q internet; then
            echo "welcome.conf patch failed" >&2; exit 1
          fi

          # Run our job instead of the stock one, and show the base page where
          # the desktop picker and unfree notice were: the profile fixes the
          # desktop, and the base allows unfree packages.
          settings=$out/etc/calamares/settings.conf
          sed -i \
            -e 's/^  - nixos$/  - aviuos/' \
            -e 's/^- module:   nixos$/- module:   aviuos/' \
            -e '/^  - packagechooser$/d' \
            -e 's/^  - users$/  - usersq/' \
            -e 's/^  - notesqml@unfree$/  - notesqml@setup\n  - notesqml@features/' \
            -e '/^  - umount$/i\  - aviuospassword' \
            -e '/^instances:$/a - id:       setup\n  module:   notesqml\n  config:   setup.conf\n- id:       features\n  module:   notesqml\n  config:   features.conf' \
            "$settings"
          for want in '^  - aviuos$' '^  - aviuospassword$' '^  - notesqml@setup$' '^- id:       setup$' '^  - usersq$' \
                      '^  - notesqml@features$' '^- id:       features$'; do
            grep -q "$want" "$settings" || { echo "settings.conf patch failed: $want" >&2; exit 1; }
          done
        '';
      });
    })
  ];

  nix.settings.experimental-features = [ "nix-command" "flakes" ];

  # virt-manager (libosinfo) recognises an ISO by its exact volume label, and
  # knows NixOS's graphical ISO as nixos-graphical-<release>-<arch>; the
  # Plasma image's own label (nixos-plasma6-...) isn't on its list. Detected
  # as NixOS everywhere; on an aviuos host it's offered bigger VM sizes too
  # (modules/system/virtualisation).
  isoImage.volumeID = lib.mkForce
    "nixos-graphical-${config.system.nixos.release}-${pkgs.stdenv.hostPlatform.uname.processor}";

  # "aviuos <version> Installer" in the boot menus (and their titles), and
  # the live system's name; its ID stays nixos, so tools still know it.
  system.nixos.distroName = installer.name;

  # The file too: aviuos-<version>-<platform>.iso rather than
  # nixos-plasma6-<version>-<platform>.iso.
  image.baseName = lib.mkForce
    "${installer.fileName}-${config.system.nixos.label}-${pkgs.stdenv.hostPlatform.system}";

  # The boot menus and splash in the aviuos look rather than NixOS's:
  # GRUB (UEFI) and syslinux (BIOS) menus on the theme's dark background
  # with the logo, and the Plymouth splash with the logo
  # (modules/system/plymouth).
  isoImage.grubTheme   = grubTheme;
  isoImage.splashImage = bootBackground "syslinux-splash.png" "640x480" 90 20;
  aviuos.plymouth.enable = true;

  # British English, UK keyboard and London time on the live system, which
  # Calamares then offers as the defaults (modules/system/locale, en-gb).
  aviuos.locale.enable = true;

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

  # The live system keeps everything it writes in RAM, and the install has
  # to evaluate the whole new system: on a 3 GB machine nixos-install was
  # killed for running out of memory. Compressed swap in RAM roughly doubles
  # what fits, and costs nothing where there's plenty.
  zramSwap = {
    enable        = true;
    memoryPercent = 100;
  };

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
