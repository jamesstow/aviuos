{ lib, ... }:

# The installer's answers live in ../../machine.json rather than being pasted
# into this file, so odd characters in a name can never produce broken Nix.
# Override anything below by setting it here directly.

let
  m = builtins.fromJSON (builtins.readFile ../../machine.json);
in
{
  # What was chosen on the installer's "Features" page, keyed by option path
  # under aviuos:
  #   features  { "podman": true, "graphics.nvidia": false } sets
  #             aviuos.podman.enable and aviuos.graphics.nvidia.enable
  #   choices   { "features.browsers.selected": "firefox" } sets
  #             aviuos.features.browsers.selected
  # Every choice the page showed is recorded, at normal priority, so the
  # base's defaults (all mkDefault) can never override them; features added
  # to the base later follow its defaults. Edit machine.json to change them,
  # or set the options here instead.
  imports = [{
    aviuos = lib.foldl lib.recursiveUpdate { }
      (lib.mapAttrsToList
        (id: on: lib.setAttrByPath (lib.splitString "." id ++ [ "enable" ]) on)
        (m.features or { })
      ++ lib.mapAttrsToList
        (path: value: lib.setAttrByPath (lib.splitString "." path) value)
        (m.choices or { }));
  }];

  networking.hostName = m.hostname;

  aviuos.allowedUsers = [ m.username ];

  # Plasma desktop, audio, printing, app store, ... (modules/system/profiles).
  aviuos.profiles.desktop.enable = true;

  aviuos.locale = {
    timezone        = m.timezone;
    defaultLocale   = m.locale;
    keyboardLayout  = m.keyboardLayout;
    keyboardVariant = m.keyboardVariant;
    consoleKeyMap   = m.consoleKeyMap;
  };

  # Nightly: pull the latest base from GitHub, then rebuild from this repo.
  # (Unless turned off on the installer's Features page.)
  aviuos.autoUpdate = {
    enable     = lib.mkDefault true;
    localFlake = "/etc/nix-config";
  };

  # Every locale, prebuilt, rather than just the ones picked above. Costs about
  # 200 MB, but building a locale subset needs the glibc source, which an
  # offline install from the ISO doesn't have. Safe to narrow once online.
  i18n.supportedLocales = [ "all" ];

  # UEFI machines get systemd-boot; legacy BIOS ones GRUB on the boot disk.
  boot.loader = if m.firmware == "efi" then {
    systemd-boot.enable      = true;
    efi.canTouchEfiVariables = true;
  } else {
    grub.enable = true;
    grub.device = m.bootDevice;
  };

  # nixos-generate-config notices an encrypted root but not encrypted swap.
  boot.initrd.luks.devices = lib.listToAttrs (map
    (d: lib.nameValuePair d.name { device = "/dev/disk/by-uuid/${d.uuid}"; })
    m.encryptedSwap);

  # The release this machine was first installed with. Never bump it: it
  # pins stateful defaults (database formats and the like), not the version.
  system.stateVersion = m.stateVersion;
}
