{ config, lib, pkgs, ... }:

# Keeps the machine up to date by itself, overnight; the previous version
# stays in the boot menu in case an update misbehaves.
#
# Unattended rebuilds, in one of two shapes:
#
#   remote (default)  rebuild straight from flakeRepo, a flake that has this
#                     host in it. How the existing estates are set up.
#
#   local             rebuild from a flake checked out on the machine
#                     (localFlake), after updating the inputs named in
#                     updateInputs from wherever its flake.nix points (GitHub).
#                     The machine's own config stays local while the shared
#                     base moves on. How machines installed from the ISO
#                     (installs/iso) are set up.

let
  cfg = config.aviuos.autoUpdate;

  flags = []
   ++ lib.optionals cfg.allowImpure [ "--impure" ]
  ;
in
{
  options.aviuos.autoUpdate = {
    # Off by default until the repo settles — an unattended rebuild from a
    # branch that doesn't evaluate takes the machine with it. Opt in per host
    # with aviuos.autoUpdate.enable = true.
    enable = lib.mkEnableOption "automatic updates: every night, the latest base configuration is fetched and applied";

    time = lib.mkOption {
      type = lib.types.str;
      default = "04:00";
      description = "local time to update packages";
      example = "05:30";
    };

    reboot = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "allow reboots after auto upgrades";
    };

    branch = lib.mkOption {
      type = lib.types.str;
      default = "main";
      description = "Which branch to follow. Canary machines receive updates ~1 day before main.";
    };

    flakeRepo = lib.mkOption {
      type = lib.types.str;
      default =
        if cfg.localFlake != null
        then "${cfg.localFlake}#${config.networking.hostName}"
        else "git+ssh://git@github.com/jamesstow/nixos?ref=${cfg.branch}#${config.networking.hostName}";
      defaultText = lib.literalExpression ''
        "''${localFlake}#''${hostName}" when localFlake is set, else this repo on GitHub
      '';
    };

    localFlake = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = null;
      description = ''
        Path of a flake checked out on this machine to rebuild from (local
        mode). Before each rebuild the inputs in updateInputs are updated and
        the new lock file committed, so the checkout's git history records
        every base version the machine ran.
      '';
      example = "/etc/nix-config";
    };

    updateInputs = lib.mkOption {
      type        = lib.types.listOf lib.types.str;
      default     = [ "nix-base" ];
      description = "Flake inputs to update before each rebuild, in local mode.";
    };

    allowImpure = lib.mkOption {
      type = lib.types.bool;
      default = false;
    };

    randomDelaySkew = lib.mkOption {
      type = lib.types.int;
      default = 1;
      description = "the ramdon delay on doing the system update";
    };
  };

  config = lib.mkIf cfg.enable (lib.mkMerge [
    {
      system.autoUpgrade = {
        enable = true;
        flake = cfg.flakeRepo;
        dates = cfg.time;
        randomizedDelaySec = toString cfg.randomDelaySkew;
        allowReboot  = cfg.reboot;
        flags = flags;
      };
    }

    (lib.mkIf (cfg.localFlake != null) {
      systemd.services.nixos-upgrade = {
        path = [ pkgs.git config.nix.package ];
        # Pull the new base before nixos-rebuild runs. If the result doesn't
        # build, the rebuild fails and the machine stays on its current
        # generation; the next run tries again with whatever GitHub has then.
        preStart = ''
          cd ${lib.escapeShellArg cfg.localFlake}
          nix flake update ${lib.escapeShellArgs cfg.updateInputs} --flake .
          if ! git diff --quiet -- flake.lock; then
            git add flake.lock
            git -c user.name="aviuos autoupdate" -c user.email="root@${config.networking.hostName}" \
              commit -q -m "autoupdate: update ${lib.concatStringsSep ", " cfg.updateInputs}"
          fi
        '';
      };
    })
  ]);
}
