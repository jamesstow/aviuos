{ config, pkgs, lib, tsui, ... }:

let
  cfg = config.aviuos.securityTools;

  nix-security-scan = pkgs.writeShellScriptBin "nix-security-scan" ''
    set -euo pipefail
    TARGET="''${1:-/}"
    SBOM=$(mktemp /tmp/sbom-XXXXXX.spdx.json)
    trap "rm -f $SBOM" EXIT
    echo "Generating SBOM for $TARGET..."
    ${pkgs.syft}/bin/syft "$TARGET" -o spdx-json > "$SBOM"
    echo "Scanning SBOM with grype..."
    ${pkgs.grype}/bin/grype "sbom:$SBOM"
  '';
in
{
  options.aviuos.securityTools = {
    enable = lib.mkEnableOption "security tools, SSH, antivirus, and firmware updates";

    ssh = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable OpenSSH server";
    };

    antivirus = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable ClamAV daemon, scanner, and updater";
    };

    vulnixScan = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Enable daily vulnix scan of the system closure";
    };
  };

  config = lib.mkIf cfg.enable {
    hardware.enableRedistributableFirmware = true;
    hardware.cpu.intel.updateMicrocode = true;
    hardware.cpu.amd.updateMicrocode = true;

    services.openssh = lib.mkIf cfg.ssh {
      enable = true;
      settings.PubkeyAuthentication = true;
      settings.PasswordAuthentication = true;
    };

    security.sudo.wheelNeedsPassword = false;

    services.clamav = lib.mkIf cfg.antivirus {
      daemon.enable = true;
      scanner.enable = true;
      updater.enable = true;
    };

    systemd.services.vulnix-scan = lib.mkIf cfg.vulnixScan {
      description = "vulnix NixOS vulnerability scan";
      after = [ "network-online.target" ];
      wants = [ "network-online.target" ];
      script = "${pkgs.vulnix}/bin/vulnix --system";
      serviceConfig = {
        Type = "oneshot";
        User = "root";
      };
    };

    systemd.timers.vulnix-scan = lib.mkIf cfg.vulnixScan {
      description = "Daily vulnix system scan";
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar = "daily";
        Persistent = true;
      };
    };

    environment.systemPackages = with pkgs; [
      age
      sops
      gnupg
      openssh
      boring
      syft
      vulnix
      nix-security-scan
      clamav
    ];
  };
}
