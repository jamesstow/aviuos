{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.k3s;
in
{
  options.aviuos.k3s = {
    enable = lib.mkEnableOption "Local kubernetes via k3s";
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.allowedTCPPorts = [
        6443 # k3s: required so that pods can reach the API server (running on port 6443 by default)
      ];
      networking.firewall.allowedUDPPorts = [
      ];
      services.k3s.enable = true;
      services.k3s.role = "server";
      services.k3s.extraFlags = toString [
        # "--debug" # Optionally add additional args to k3s
      ];
      systemd.network.links."10-k3s-flannel" = {
        matchConfig.OriginalName = "flannel.1";
        linkConfig.Name = "local-k3s";
      };
  };
}
