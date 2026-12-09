{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.bluetooth;
in
{  
  options.aviuos.bluetooth = {
    enable = lib.mkEnableOption "Enable bluetooth";
  };

  config = lib.mkIf cfg.enable {
    hardware.bluetooth.enable = true;
    services.blueman.enable = true;

    environment.systemPackages = with pkgs; [
      blueman
    ];
  };
}