{ lib, ... }:

# The installer's answers live in ../../machine.json rather than being pasted
# into this file, so odd characters in a name can never produce broken Nix.
# Override anything below by setting it here directly.

let
  m = builtins.fromJSON (builtins.readFile ../../machine.json);
in
{
  networking.hostName = m.hostname;

  aviuos.allowedUsers = [ m.username ];

  # Plasma desktop, audio, printing, app store, ... (modules/system/profiles).
  aviuos.profiles.desktop.enable = true;

  # The default look: dark theme, wallpaper, icons, aviuos logo on the
  # launcher (modules/system/plasmaLook). Turn off to style Plasma yourself.
  aviuos.plasmaLook.enable = true;

  aviuos.locale = {
    timezone        = m.timezone;
    defaultLocale   = m.locale;
    keyboardLayout  = m.keyboardLayout;
    keyboardVariant = m.keyboardVariant;
    consoleKeyMap   = m.consoleKeyMap;
  };

  # Nightly: pull the latest base from GitHub, then rebuild from this repo.
  aviuos.autoUpdate = {
    enable     = true;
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
