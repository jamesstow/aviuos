{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.laptop;
in
{
  options.aviuos.laptop = {
    enable = lib.mkEnableOption "generic laptop power management";

    powerProfiles = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable power-profiles-daemon for CPU power management";
    };
  };

  # Vendor-specific hardware lives under modules/hardware — e.g. a Framework
  # machine wants both `laptop.enable` and `framework.enable`.
  config = lib.mkIf cfg.enable {
    services.power-profiles-daemon.enable = cfg.powerProfiles;
  };
}
