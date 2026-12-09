{ config, pkgs, lib, globalprotect-openconnect, ... }:

let
  cfg = config.aviuos.vpn;
in
{  
  options.aviuos.vpn = {
    enable = lib.mkEnableOption "Enable vpn";
  };

  config = lib.mkIf cfg.enable {
    services.tailscale.enable = true;
    
    security.wrappers.openconnect = {
      source = "${pkgs.openconnect}/bin/openconnect";
      capabilities = "cap_net_admin,cap_net_raw+eip";
      owner = "root";
      group = "root";
    };

    environment.systemPackages = with pkgs; [
      globalprotect-openconnect.packages.${system}.default
    ];
  };
}
