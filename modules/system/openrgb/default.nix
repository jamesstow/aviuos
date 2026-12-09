{ config, lib, pkgs, ... }:

# OpenRGB: controls this machine's RGB lighting (motherboard, RAM, fans,
# Corsair/ASUS controllers, ...). Runs the OpenRGB server as a system service
# (port 6742) and installs the OpenRGB app, which uses it. Home Assistant's
# OpenRGB integration can use the server too, when openFirewall is set.

let
  cfg = config.aviuos.openrgb;
in
{
  options.aviuos.openrgb = {
    enable = lib.mkEnableOption "OpenRGB server for this machine's RGB lighting";

    motherboard = lib.mkOption {
      type = lib.types.nullOr (lib.types.enum [ "amd" "intel" ]);
      default =
        if config.hardware.cpu.amd.updateMicrocode then "amd"
        else if config.hardware.cpu.intel.updateMicrocode then "intel"
        else null;
      defaultText = lib.literalMD "from `hardware.cpu.{amd,intel}.updateMicrocode`";
      description = "CPU vendor, for the motherboard's SMBus (RAM and motherboard lighting over i2c).";
    };

    startupProfile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Profile in /var/lib/OpenRGB to apply when the server starts.";
      example = "default";
    };

    openFirewall = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "Open the server's port, for Home Assistant (or OpenRGB on another machine).";
    };
  };

  config = lib.mkIf cfg.enable {
    services.hardware.openrgb = {
      enable = true;
      inherit (cfg) motherboard startupProfile;
    };

    networking.firewall.allowedTCPPorts =
      lib.optional cfg.openFirewall config.services.hardware.openrgb.server.port;
  };
}
