{ config, lib, options, ... }:

# A UPS on this machine, through NUT (Network UPS Tools): the driver talks to
# the UPS, upsd serves its status on port 3493, and upsmon shuts this machine
# down cleanly when the battery runs low. upsd is open to the network so
# Home Assistant's NUT integration can read it (host = this machine,
# port 3493, user "homeassistant", read-only).

let
  cfg = config.aviuos.ups;
in
{
  options.aviuos.ups = {
    enable = lib.mkEnableOption "a UPS attached to this machine, served over NUT";

    name = lib.mkOption {
      type = lib.types.str;
      default = "ups";
      description = "NUT name for the UPS; clients address it as <name>@<host>.";
    };

    description = lib.mkOption {
      type = lib.types.str;
      default = "UPS";
      description = "Shown by NUT clients (and Home Assistant) as the device name.";
    };

    driver = lib.mkOption {
      type = lib.types.str;
      default = "usbhid-ups";
      description = "NUT driver. usbhid-ups covers most USB UPSes (APC, CyberPower, Eaton, ...).";
    };

    port = lib.mkOption {
      type = lib.types.str;
      default = "auto";
      description = "Device the UPS is on; \"auto\" for USB.";
    };

    directives = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Extra ups.conf lines, e.g. to pick one of several USB UPSes.";
      example = [ "vendorid = 051d" ];
    };

    monitorPasswordFile = lib.mkOption {
      type = lib.types.str;
      default = "/var/lib/ups-secrets/upsmon-password";
      description = ''
        Password for the local upsmon user (only used on this machine). The
        default file is generated with a random password on first start.
      '';
    };

    homeAssistantPasswordFile = lib.mkOption {
      type = lib.types.nullOr lib.types.str;
      default = null;
      description = "Password for the read-only \"homeassistant\" user; null leaves the user out.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Generate the default upsmon password once, before upsd and upsmon load it.
    systemd.services.ups-monitor-password =
      lib.mkIf (cfg.monitorPasswordFile == options.aviuos.ups.monitorPasswordFile.default) {
        description = "Generate the local NUT upsmon password";
        before = [ "upsd.service" "upsmon.service" ];
        requiredBy = [ "upsd.service" "upsmon.service" ];
        serviceConfig = {
          Type = "oneshot";
          RemainAfterExit = true;
          StateDirectory = "ups-secrets";
          StateDirectoryMode = "0700";
          UMask = "0077";
        };
        script = ''
          [ -s ${cfg.monitorPasswordFile} ] || head -c 32 /dev/urandom | base64 > ${cfg.monitorPasswordFile}
        '';
      };

    # The driver gives up if the UPS isn't there when it starts (unplugged,
    # or not enumerated yet); keep retrying so it connects when it appears.
    #
    # Stopping: nixpkgs' unit has no ExecStop, so systemd just sends SIGTERM,
    # which usbhid-ups ignored while waiting on the USB device: every
    # shutdown sat out the full 90s default before it was killed. Stop it
    # the NUT way, and don't wait long if it still hangs; the driver holds
    # no state worth saving.
    systemd.services.upsdrv = {
      startLimitIntervalSec = 0;
      serviceConfig = {
        Restart = "on-failure";
        RestartSec = "30s";
        ExecStop = "${config.power.ups.package}/bin/upsdrvctl -u root stop";
        TimeoutStopSec = "10s";
      };
    };

    power.ups = {
      enable = true;
      mode = "netserver";
      openFirewall = true;

      ups.${cfg.name} = {
        inherit (cfg) driver port description directives;
      };

      upsd.listen = [
        { address = "0.0.0.0"; }
        { address = "::"; }
      ];

      users = {
        upsmon = {
          passwordFile = cfg.monitorPasswordFile;
          upsmon = "primary";
        };
      } // lib.optionalAttrs (cfg.homeAssistantPasswordFile != null) {
        # No actions or instcmds: Home Assistant can read, not control.
        homeassistant.passwordFile = cfg.homeAssistantPasswordFile;
      };

      upsmon.monitor.${cfg.name} = {
        system = "${cfg.name}@localhost";
        user = "upsmon";
        passwordFile = cfg.monitorPasswordFile;
        type = "primary";
      };
    };
  };
}
