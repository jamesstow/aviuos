{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.devops;
in
{
  options.aviuos.devops = {
    enable = lib.mkEnableOption "DevOps and Kubernetes tools";
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = with pkgs; [
      k9s
      kubectl
      kubernetes-helm
      terraform
      packer
    ];
  };
}
