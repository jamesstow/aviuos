{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.virtualisation;
in
{
  options.aviuos.virtualisation = {
    enable = lib.mkEnableOption "Virtualisation and management tools";
  };

  config = lib.mkIf cfg.enable {
    virtualisation = {
      libvirtd.enable = true;
    };

    systemd.services.libvirtd = {
      restartIfChanged = false;
    };

    environment.systemPackages = with pkgs; [
      #multipass
      virt-manager
      virt-viewer
      quickemu
    ];
  };
}
