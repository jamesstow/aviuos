{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.pi5;
in
{
  options.aviuos.pi5 = {
    enable = lib.mkEnableOption "Raspberry Pi 5 hardware support";
  };

  config = lib.mkIf cfg.enable {
    # Attach the Pi's on-board Bluetooth controller, which hangs off a UART
    # rather than USB, so bluetooth.service has something to talk to.
    systemd.services.btattach = {
      before   = [ "bluetooth.service" ];
      after    = [ "dev-ttyAMA0.device" ];
      wantedBy = [ "multi-user.target" ];
      serviceConfig = {
        ExecStart = "${pkgs.bluez}/bin/btattach -B /dev/ttyAMA0 -P bcm -S 3000000";
      };
    };

    # TODO: audio. The old stub set sound.enable and hardware.pulseaudio.enable,
    # both removed from nixpkgs — the replacement is services.pipewire plus
    # boot.loader.raspberryPi.firmwareConfig = "dtparam=audio=on".
    # This is the LEARNING.md Week 3 exercise.
  };
}
