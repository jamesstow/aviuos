{ config, lib, ... }:

# The display manager: the service that owns the graphical login and starts a
# session. Separate from modules/system/greeter, which is the *appearance* of
# that login screen, and from modules/system/windowManager, which is what gets
# started once you're through it.
#
# Only the SDDM path is implemented, because it's the only one any host runs.
# The enum exists so adding gdm/greetd later is a localised change.

let
  cfg = config.aviuos.displayManager;
in
{
  options.aviuos.displayManager = {
    backend = lib.mkOption {
      type        = lib.types.enum [ "sddm" "none" ];
      default     = "none";
      description = ''
        Display manager to run. "none" leaves the host without a graphical
        login, which is what headless hosts want.

        Only "sddm" is implemented and tested.
      '';
      example = "sddm";
    };

    wayland = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = "Run the display manager itself as a Wayland session.";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.backend == "sddm") {
      services.displayManager.sddm = {
        enable         = true;
        wayland.enable = cfg.wayland;
      };
    })
  ];
}
