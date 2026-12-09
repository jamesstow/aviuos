{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.printing;
in
{  
  options.aviuos.printing = {
    enable = lib.mkEnableOption "Enable printing";
  };

  config = lib.mkIf cfg.enable {
    services.avahi = {
      enable = true;
      nssmdns4 = true;
      openFirewall = true;
    };

    services.printing = {
      enable = true;
      drivers = with pkgs; [
        cups-filters
        cups-browsed
        samsung-unified-linux-driver
      ];
    };
  };
}