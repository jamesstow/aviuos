{ lib, ... }:

# The apps pinned to the desktop's taskbar, as .desktop file names. Filled in
# by the Plasma session (Dolphin, Ghostty) and the features (each app that
# is on and marked pin, see lib/mkFeature.nix), and read by the desktop through
# home-manager (modules/hm-args.nix, modules/system/plasmaLook). A host can
# add its own with aviuos.launchers = [ "foo.desktop" ];

{
  options.aviuos.launchers = lib.mkOption {
    type        = lib.types.listOf lib.types.str;
    default     = [ ];
    example     = [ "org.kde.dolphin.desktop" "steam.desktop" ];
    description = ".desktop files to pin to the taskbar, in order.";
  };
}
