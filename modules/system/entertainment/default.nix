{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.entertainment;
in
{
  options.aviuos.entertainment = {
    enable = lib.mkEnableOption "gaming and media entertainment packages";

    steam = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable Steam with remote play and dedicated server firewall rules";
    };
  };

  config = lib.mkIf cfg.enable {
    programs.steam = lib.mkIf cfg.steam {
      enable = true;
      remotePlay.openFirewall = true;
      dedicatedServer.openFirewall = true;
    };

    hardware.graphics = {
      enable = true;
      enable32Bit = true;
    };

    programs.obs-studio = {
      enable = true;
      enableVirtualCamera = true;
      plugins = with pkgs.obs-studio-plugins; [
        wlrobs
        obs-backgroundremoval
        obs-pipewire-audio-capture
        obs-vaapi #optional AMD hardware acceleration
        obs-gstreamer
        obs-vkcapture
        # obs-face-tracker
      ];
    };

    environment.systemPackages = with pkgs; [
      spotify
      discord
      yt-dlp
      foliate
      openshot-qt
      inkscape
      kdePackages.kmines
    ];
  };
}
