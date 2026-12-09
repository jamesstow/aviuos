{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.framework;
in
{
  options.aviuos.framework = {
    enable = lib.mkEnableOption "Framework laptop hardware support";

    inputModules = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Support for Framework input modules (the Framework 16 LED matrix and
        other swappable input decks).
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    hardware.inputmodule.enable = cfg.inputModules;

    # Reads and writes embedded-controller state: charge limits, fan curves,
    # keyboard backlight, expansion-bay info.
    environment.systemPackages = [ pkgs.framework-tool ];
  };
}
