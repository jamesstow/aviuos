{ pkgs, ... }:

# Shell for working on this repo (loaded by direnv, see .envrc).
#
# Rebuilding and building the ISO are system-wide commands now, from
# modules/system/rebuild: `rebuild`, `rebuild update` (or `update`) and
# `rebuild iso`. To try changes to this checkout on a machine before pushing
# them, run `AVIUOS_BASE=<this checkout> rebuild` from that machine.
{
  # Claude Code Remote Control: a small server that lets sessions in this
  # directory be driven from the Claude app or claude.ai/code. It needs a
  # claude.ai login (`claude auth login`), not an API key, and permission
  # prompts go to the phone. Run `rc` for a one-off in the foreground, or
  # `rc-service install` to have systemd keep it running.
  scripts.rc = {
    description = "Claude Code Remote Control for this repo, in the foreground";
    exec = ''
      cd "$DEVENV_ROOT"
      exec claude remote-control --name "$(basename "$DEVENV_ROOT")" "$@"
    '';
  };

  # The unit is written to ~/.config/systemd/user rather than declared in
  # home-manager, because it belongs to this checkout (its WorkingDirectory is
  # $DEVENV_ROOT) rather than to the machine. It is a *user* unit, so systemd
  # starts it when you log in and stops it when your last session ends; run
  # `loginctl enable-linger $USER` if you want it up while logged out too.
  scripts.rc-service = {
    description = "Manage the user service that keeps Remote Control running (install|uninstall|status|logs|restart)";
    exec = ''
      set -euo pipefail
      name=$(basename "$DEVENV_ROOT")
      unit="claude-rc-$name.service"
      unitdir="$HOME/.config/systemd/user"

      case "''${1:-install}" in
        install)
          mkdir -p "$unitdir"
          # PATH is spelled out: inheriting this shell's PATH would bake
          # /nix/store paths for the devenv into the unit, which then break
          # the next time the store is garbage-collected.
          cat > "$unitdir/$unit" <<EOF
      [Unit]
      Description=Claude Code Remote Control for $DEVENV_ROOT

      [Service]
      Type=simple
      WorkingDirectory=$DEVENV_ROOT
      ExecStart=/run/current-system/sw/bin/claude remote-control --name $name
      Environment=PATH=/run/wrappers/bin:$HOME/.nix-profile/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin
      # The server repaints a status screen every few seconds, so stdout would
      # fill the journal with redraws; keep only real errors.
      StandardOutput=null
      StandardError=journal
      Restart=always
      RestartSec=30

      [Install]
      WantedBy=default.target
      EOF
          systemctl --user daemon-reload
          systemctl --user enable --now "$unit"
          echo "rc-service: $unit installed and started ($DEVENV_ROOT)"
          echo "rc-service: open the Claude app, or claude.ai/code, to pick it up"
          ;;
        uninstall)
          systemctl --user disable --now "$unit" 2>/dev/null || true
          rm -f "$unitdir/$unit"
          systemctl --user daemon-reload
          echo "rc-service: $unit removed"
          ;;
        status)  exec systemctl --user --no-pager status "$unit" ;;
        logs)    exec journalctl --user -u "$unit" -n 50 --no-pager ;;
        restart) exec systemctl --user restart "$unit" ;;
        *)
          echo "usage: rc-service [install|uninstall|status|logs|restart]" >&2
          exit 1
          ;;
      esac
    '';
  };

  # sops for secrets; the rest is the Nix language toolchain the editors use.
  # nil is the language server (completion, go-to-definition, flake-aware
  # diagnostics), nixfmt formats, statix lints. Neovim picks them up from PATH
  # (so start it inside this shell, i.e. via direnv); VS Code is pointed at
  # .devenv/profile/bin instead, see .vscode/settings.json.
  packages = with pkgs; [
    sops
    nil
    nixfmt
    statix
  ];

  enterShell = ''
    echo "aviuos: rebuild / update / rebuild iso are system commands (modules/system/rebuild)"
    echo "  rc                     Remote Control in the foreground (phone / claude.ai)"
    echo "  rc-service install     keep Remote Control running via a systemd user unit"
  '';
}
