{ config, pkgs, lib, ... }:

# Bluetooth: the BlueZ stack, plus a manager to pair devices with.
#
# Plasma has its own (BlueDevil: the tray icon and System Settings page),
# so Blueman is only added for desktops without one. Running both gives
# two Bluetooth icons in the tray.

let
  cfg = config.aviuos.bluetooth;
  plasma = config.services.desktopManager.plasma6.enable;
in
{
  options.aviuos.bluetooth = {
    enable = lib.mkEnableOption "Bluetooth";

    blueman = lib.mkOption {
      type        = lib.types.bool;
      default     = !plasma;
      defaultText = lib.literalExpression "!config.services.desktopManager.plasma6.enable";
      description = "Blueman's manager and tray applet, for desktops without their own Bluetooth UI.";
    };
  };

  config = lib.mkIf cfg.enable {
    hardware.bluetooth.enable = true;

    services.blueman.enable = cfg.blueman;
    environment.systemPackages = lib.optional cfg.blueman pkgs.blueman;
  };
}
