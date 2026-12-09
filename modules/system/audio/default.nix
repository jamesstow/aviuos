{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.audio;
in
{
  options.aviuos.audio = {
    enable = lib.mkEnableOption "audio via PipeWire";
  };

  config = lib.mkIf cfg.enable {
    security.rtkit.enable = true;
    services.pulseaudio.enable = false;
    services.pipewire = {
      enable = true;
      alsa.enable = true;
      alsa.support32Bit = true;
      pulse.enable = true;
    };
  };
}
