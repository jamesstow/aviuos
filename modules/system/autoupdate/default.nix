{ config, lib, pkgs, ... }:

# Keeps the machine up to date by itself, overnight (04:00 by default); the
# previous version stays in the boot menu in case an update misbehaves. On in
# the desktop profile; a machine opts out with aviuos.autoUpdate.enable = false.
#
# Where the update comes from:
#
#   the machine's own config (default)
#                     The checkout `rebuild` uses (aviuos.rebuild.flake:
#                     /etc/nix-config on a machine installed from the ISO).
#                     Each night this is `rebuild update`: the base (the
#                     inputs in updateInputs) is refreshed from GitHub, the
#                     new flake.lock committed, and the machine rebuilt. So
#                     the machine's own settings stay put while the base moves
#                     on, and the checkout's history records every base it
#                     ran. A checkout with uncommitted changes is left alone
#                     that night rather than half-finished work deployed.
#                     If the checkout tracks a remote branch, the new lock
#                     is pushed there too (as its owner, never prompting).
#
#   a dedicated flake (`flake`)
#                     A flake somewhere else that has this machine in it, e.g.
#                     an estate's git repository. Rebuilt from as it is each
#                     night; whoever maintains it decides when its base moves.
#
# Either way it's a normal rebuild, so a result that doesn't build leaves the
# machine on its current generation, and the next night tries again.

let
  cfg = config.aviuos.autoUpdate;
  host = config.networking.hostName;

  # A dedicated flake gets this host's name added unless it names one.
  flakeRef = if lib.hasInfix "#" cfg.flake then cfg.flake else "${cfg.flake}#${host}";

  update = pkgs.writeShellScript "aviuos-update" ''
    set -euo pipefail
    ${if cfg.flake != null then ''
      echo "aviuos-update: rebuilding from ${flakeRef}"
      /run/current-system/sw/bin/nixos-rebuild switch --refresh --flake ${lib.escapeShellArg flakeRef}
    '' else ''
      # `rebuild update` also refuses a checkout with uncommitted changes.
      REBUILD_COMMIT_MESSAGE="autoupdate: refresh the base" \
        /run/current-system/sw/bin/rebuild update switch

      # Share the new flake.lock, once it has built and switched: push it
      # when the checkout is a git repository whose branch has an upstream.
      # As the checkout's owner, with their keys, never prompting; a push
      # that fails (no access, a key with a passphrase) leaves the commit
      # for them to push.
      flake=${lib.escapeShellArg config.aviuos.rebuild.flake}
      owner=$(stat -c %U "$flake")
      as_owner() {
        if [ "$owner" = root ]; then "$@"; else
          runuser -u "$owner" -- env HOME="$(getent passwd "$owner" | cut -d: -f6)" "$@"
        fi
      }
      if as_owner git -C "$flake" rev-parse --abbrev-ref '@{upstream}' >/dev/null 2>&1; then
        if GIT_TERMINAL_PROMPT=0 GIT_SSH_COMMAND="ssh -o BatchMode=yes" as_owner git -C "$flake" push -q; then
          echo "aviuos-update: pushed the new flake.lock"
        else
          echo "aviuos-update: couldn't push $flake; the commit is kept locally"
        fi
      fi
    ''}

    ${lib.optionalString cfg.reboot ''
      # Reboot when the new generation needs it to take full effect: a new
      # kernel, initrd or kernel modules (as system.autoUpgrade does).
      booted=$(readlink /run/booted-system/{initrd,kernel,kernel-modules})
      built=$(readlink /nix/var/nix/profiles/system/{initrd,kernel,kernel-modules})
      if [ "$booted" != "$built" ]; then
        echo "aviuos-update: new kernel or initrd, rebooting"
        systemctl reboot
      fi
    ''}
  '';
in
{
  imports = [
    (lib.mkRenamedOptionModule [ "aviuos" "autoUpdate" "flakeRepo" ] [ "aviuos" "autoUpdate" "flake" ])
    (lib.mkRemovedOptionModule [ "aviuos" "autoUpdate" "branch" ]
      "Put the branch in aviuos.autoUpdate.flake instead, e.g. \"git+ssh://git@github.com/me/estate?ref=dev\".")
    (lib.mkRemovedOptionModule [ "aviuos" "autoUpdate" "allowImpure" ]
      "Updates go through `rebuild`, which already passes --impure.")
  ];

  options.aviuos.autoUpdate = {
    enable = lib.mkEnableOption "automatic updates: every night, the latest base is fetched and the machine rebuilt";

    time = lib.mkOption {
      type        = lib.types.str;
      default     = "04:00";
      description = "When to update, as a systemd calendar time (local time).";
      example     = "05:30";
    };

    randomDelay = lib.mkOption {
      type        = lib.types.str;
      default     = "0";
      description = "Up to this much random delay after `time`, so a fleet doesn't all update at once.";
      example     = "30min";
    };

    reboot = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = "Reboot after an update that brings a new kernel or initrd.";
    };

    flake = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = null;
      description = ''
        A dedicated flake to rebuild from each night, as it stands, instead
        of refreshing the base in this machine's own checkout. This host's
        name is added (#host) unless the reference already names one.
      '';
      example = "git+ssh://git@github.com/me/estate?ref=main";
    };

    localFlake = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = null;
      description = ''
        The checkout this machine is built from, when it isn't
        /etc/nix-config. Sets aviuos.rebuild.flake, which both `rebuild` and
        the nightly update use.
      '';
      example = "/home/me/nix-config";
    };

    updateInputs = lib.mkOption {
      type        = lib.types.listOf lib.types.str;
      default     = [ "nix-base" ];
      description = "Flake inputs refreshed each night (and by `rebuild update`).";
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [{
      assertion = cfg.flake != null || config.aviuos.rebuild.enable;
      message   = "aviuos.autoUpdate needs aviuos.rebuild (for `rebuild update`) unless aviuos.autoUpdate.flake is set.";
    }];

    systemd.services.aviuos-update = {
      description = "Nightly aviuos update";
      # Not on a metered or missing connection's account: a failed fetch just
      # fails the run, and tomorrow's tries again.
      wants    = [ "network-online.target" ];
      after    = [ "network-online.target" ];
      restartIfChanged = false;
      unitConfig.X-StopOnRemoval = false;
      serviceConfig.Type = "oneshot";
      path = [ "/run/current-system/sw" ];
      script = "exec ${update}";
    };

    systemd.timers.aviuos-update = {
      wantedBy = [ "timers.target" ];
      timerConfig = {
        OnCalendar         = cfg.time;
        RandomizedDelaySec = cfg.randomDelay;
        # Missed while the machine was off: run once soon after it's back.
        Persistent = true;
      };
    };
  };
}
