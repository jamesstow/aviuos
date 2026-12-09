{ config, lib, pkgs, aviuosLib, tsui, ... }:

# Private networking, passwords, and keeping an eye on the machine. The
# standard set is Tailscale and Bitwarden; the rest are extras, since an SSH
# server or a virus scanner is a choice to make per machine.

let
  tsuiPkg = tsui.packages.${pkgs.stdenv.hostPlatform.system}.tsui;
  # tsui (a TUI for Tailscale) needs libX11 for the clipboard.
  tsuiWrapped = pkgs.symlinkJoin {
    name  = "tsui";
    paths = [ tsuiPkg ];
    nativeBuildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/tsui \
        --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ pkgs.libx11 ]}
    '';
  };

  # Generates an SBOM of a path (the running system by default) and checks
  # it for known vulnerabilities.
  nixSecurityScan = pkgs.writeShellScriptBin "nix-security-scan" ''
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
aviuosLib.mkFeature { inherit config lib; } {
  name        = "security";
  title       = "Security and privacy";
  description = "Tailscale and Bitwarden, plus an SSH server and scanners as extras.";
  order       = 60;

  apps = {
    tailscale = {
      title       = "Tailscale";
      description = "private network between your devices (with the tsui terminal UI)";
      config = {
        services.tailscale = {
          enable             = true;
          useRoutingFeatures = "both";
        };
        environment.systemPackages = [ tsuiWrapped ];
      };
    };

    bitwarden = { desktopFile = "bitwarden.desktop";
      title       = "Bitwarden";
      description = "password manager, app and CLI";
      packages    = with pkgs; [ bitwarden-desktop bitwarden-cli ];
    };

    # Parked: GlobalProtect is moving to the work estate's own module.
    # globalprotect = {
    #   title       = "GlobalProtect VPN";
    #   description = "client for Palo Alto corporate VPNs (openconnect)";
    #   default     = false;
    #   config = {
    #     security.wrappers.openconnect = {
    #       source       = "${pkgs.openconnect}/bin/openconnect";
    #       capabilities = "cap_net_admin,cap_net_raw+eip";
    #       owner        = "root";
    #       group        = "root";
    #     };
    #     networking.networkmanager.plugins = [ pkgs.networkmanager-openconnect ];
    #     environment.systemPackages = [
    #       globalprotect-openconnect.packages.${pkgs.stdenv.hostPlatform.system}.default
    #     ];
    #   };
    # };

    ssh = {
      title       = "SSH server";
      description = "log in to this machine remotely, with a key or password";
      default     = false;
      config.services.openssh = {
        enable = true;
        settings.PubkeyAuthentication   = true;
        settings.PasswordAuthentication = true;
      };
    };

    antivirus = {
      title       = "ClamAV";
      description = "virus scanner, with its daemon and signature updates";
      default     = false;
      config.services.clamav = {
        daemon.enable  = true;
        scanner.enable = true;
        updater.enable = true;
      };
    };

    securityTools = {
      title       = "Security tools";
      description = "age, sops, GnuPG, syft, grype and nix-security-scan";
      default     = false;
      packages    = with pkgs; [ age sops gnupg boring syft grype nixSecurityScan ];
    };
  };
}
