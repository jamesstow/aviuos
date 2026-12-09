{ config, pkgs, lib, ... }:

let
in
{
  config = {
    environment.systemPackages = with pkgs; [
      meslo-lgs-nf
      git
      obsidian
      sshfs
      gimp
      inkscape
      speedtest-cli
      foliate
      kdePackages.kdenlive
      ffmpeg
      audacity
      android-tools
    ];
  };
}
