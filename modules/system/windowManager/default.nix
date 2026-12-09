{ config, lib, ... }:

# Which desktop session / window manager runs. Split out of modules/system/theme
# so "what runs my desktop" is separate from "what colour it is".
#
# Only the KDE path is implemented, because it's the only one any host runs.
# The enum exists so adding gnome/hyprland later is a localised change rather
# than a restructure — add a member and a branch in config below.

let
  cfg = config.aviuos.windowManager;
in
{
  options.aviuos.windowManager = {
    session = lib.mkOption {
      type        = lib.types.enum [ "plasma6" "none" ];
      default     = "none";
      description = ''
        Desktop session to install. "none" installs no session at all, which is
        what headless hosts (netboot images, WSL) want.

        Only "plasma6" is implemented and tested.
      '';
      example = "plasma6";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.session == "plasma6") {
      services.desktopManager.plasma6.enable = true;
    })
  ];
}
