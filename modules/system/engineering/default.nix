{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.engineering;
in
{
  options.aviuos.engineering = {
    enable = lib.mkEnableOption "software engineering and development tools";
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = with pkgs; [
      slack
      bruno
      awscli2
      git
      go
      gopls
      goreleaser
      gnumake
      p4
      p4v
      rpmextract
      grype
      vscode
      datagrip
      jetbrains-gateway
      bc
      binutils
      bpftools
      bpftop
      bpftrace
      powershell
      ranger
      remmina
      redis
    ];
  };
}
