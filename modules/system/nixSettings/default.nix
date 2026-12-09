{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.nixSettings;
in
{
  options.aviuos.nixSettings = {
    enable = lib.mkEnableOption "nix daemon configuration and store maintenance";

    minFreeMiB = lib.mkOption {
      type = lib.types.int;
      default = 5120;
      description = "Trigger garbage collection when free store space drops below this many MiB";
    };

    maxFreeMiB = lib.mkOption {
      type = lib.types.int;
      default = 20480;
      description = "Stop garbage collection once free store space reaches this many MiB";
    };

    keepGenerations = lib.mkOption {
      type = lib.types.int;
      default = 5;
      description = "Number of generations to keep during weekly cleanup";
    };

    keepSinceDays = lib.mkOption {
      type = lib.types.int;
      default = 14;
      description = "Keep generations newer than this many days";
    };
  };

  config = lib.mkIf cfg.enable {
    nix.settings.auto-optimise-store = true;
    nix.settings.experimental-features = [ "nix-command" "flakes" ];
    nix.extraOptions = ''
      min-free = ${toString (cfg.minFreeMiB * 1024 * 1024)}
      max-free = ${toString (cfg.maxFreeMiB * 1024 * 1024)}
    '';

    programs.nh = {
      enable = true;
      clean = {
        enable = true;
        dates = "weekly";
        extraArgs = "--keep ${toString cfg.keepGenerations} --keep-since ${toString cfg.keepSinceDays}d";
      };
    };

    services.angrr = {
      enable = true;
    };

    # fastmcp (a dependency of mcp-nixos) has three stateful-proxy tests that
    # fail in the build sandbox with an anyio cancel-scope error. Drop this
    # once nixpkgs ships a fastmcp that builds.
    nixpkgs.overlays = [
      (final: prev: {
        pythonPackagesExtensions = prev.pythonPackagesExtensions ++ [
          (pyfinal: pyprev: {
            fastmcp = pyprev.fastmcp.overridePythonAttrs (old: {
              disabledTests = (old.disabledTests or [ ]) ++ [
                "test_concurrent_log_requests_no_mixing"
                "test_stateful_proxy"
                "test_multi_proxies_no_mixing"
              ];
            });
          })
        ];
      })
    ];

    environment.systemPackages = with pkgs; [
      mcp-nixos
      nix-diff
      nixos-icons
      vulnix
      nvd
      nixd
    ];
  };
}
