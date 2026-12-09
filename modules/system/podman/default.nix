{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.podman;
in
{
  options.aviuos.podman = {
    enable = lib.mkEnableOption "Podman container runtime and management tools";

    dockerCompat = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable Docker compatibility shim (docker CLI alias)";
    };
  };

  config = lib.mkIf cfg.enable {
    virtualisation = {
      containers.enable = true;
      oci-containers.backend = "podman";
      podman = {
        enable = true;
        autoPrune.enable = true;
        autoPrune.dates = "daily";
        dockerSocket.enable = true;
        dockerCompat = cfg.dockerCompat;
        defaultNetwork.settings.dns_enabled = true;
      };
    };

    systemd.user.sockets.podman.socketConfig.Symlinks = [ "%t/docker.sock" ];    

    environment.systemPackages = with pkgs; [
      podman
      podman-tui
      podman-desktop
      podman-compose
      devcontainer
    ];
  };
}
