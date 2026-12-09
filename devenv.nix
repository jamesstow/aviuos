{ pkgs, ... }:

# Shell for working on this repo (loaded by direnv, see .envrc).
#
#   update            rebuild and switch this machine
#   update boot       ... or any other nixos-rebuild action (boot, test, build, dry-build)
#   update switch --show-trace
#                     extra arguments go to nixos-rebuild
#
# update refuses to run with uncommitted changes (UPDATE_ALLOW_DIRTY=1 to force)
# and names the generation after the commit it builds.
#
# The host is this machine's hostname; its flake is whichever installs/<name>
# has hosts/<hostname>. nixos-rebuild is the system's own (not one from this
# shell), so rebuild events still reach Loki/Grafana (telemetry module).
{
  scripts.update = {
    description = "Rebuild this machine from its install's flake";
    exec = ''
      set -eu
      host=$(hostname)
      install=""
      for dir in "$DEVENV_ROOT"/installs/*/; do
        if [ -d "$dir/hosts/$host" ]; then install=$(basename "$dir"); break; fi
      done
      if [ -z "$install" ]; then
        echo "update: no installs/*/hosts/$host in $DEVENV_ROOT" >&2
        exit 1
      fi

      # Rebuild only from a committed tree. The generation is named after the
      # commit it came from, which would be a lie with uncommitted changes in
      # the mix — and a generation you can't get back to by checking out a
      # commit isn't much use when a rebuild goes wrong. Untracked files count
      # as dirty too (gitignored ones don't): a new module nix can't see is
      # exactly the kind of thing worth catching here.
      dirty=$(git -C "$DEVENV_ROOT" status --porcelain)
      if [ -n "$dirty" ]; then
        if [ -z "''${UPDATE_ALLOW_DIRTY:-}" ]; then
          echo "update: uncommitted changes in $DEVENV_ROOT — commit them first," >&2
          echo "        or run with UPDATE_ALLOW_DIRTY=1 to build anyway:" >&2
          echo "$dirty" | sed 's/^/        /' >&2
          exit 1
        fi
        echo "update: tree is dirty, labelling this generation -dirty"
      fi

      # Name the generation after what it is and where it came from:
      #   <nixos version>-<build time>-<commit subject>-<short sha>
      # e.g. 26.11.20261205.abc1234-20261208T223145Z-bump-to-26-11-e05c56e.
      # It shows up in the boot menu and in the NixOS version column of
      # `nixos-rebuild list-generations`.
      #
      # Two constraints shape the format. system.nixos.label accepts only
      # [a-zA-Z0-9:_.-], hence the slugified subject. And although its type
      # allows ":", the label also becomes part of the store path name
      # nixos-system-<host>-<label>, where a colon is illegal — so the
      # timestamp is ISO 8601 basic format, not the extended one with colons.
      #
      # The version comes from a separate evaluation of the same flake. That
      # costs one extra eval, but asking nix is the only honest way to know the
      # version the *new* generation will have rather than the running one.
      if ! version=$(nix eval --raw \
        "$DEVENV_ROOT/installs/$install#nixosConfigurations.$host.config.system.nixos.version" \
        2>/dev/null)
      then
        echo "update: could not evaluate system.nixos.version for $host" >&2
        exit 1
      fi
      subject=$(git -C "$DEVENV_ROOT" log -1 --pretty=%s \
        | tr -c 'a-zA-Z0-9' '-' | tr -s '-' | cut -c1-24 | sed 's/^-//; s/-$//')
      label="$version-$(date -u +%Y%m%dT%H%M%SZ)-$subject"
      label="$label-$(git -C "$DEVENV_ROOT" rev-parse --short HEAD)"
      if [ -n "$dirty" ]; then label="$label-dirty"; fi
      export NIXOS_LABEL="$label"

      action=''${1:-switch}
      [ $# -gt 0 ] && shift
      echo "update: nixos-rebuild $action, installs/$install#$host, generation $label"
      exec /run/current-system/sw/bin/nixos-rebuild "$action" --sudo --impure \
        --flake "$DEVENV_ROOT/installs/$install#$host" "$@"
    '';
  };

  # The installer ISO (installs/iso), built from this checkout including
  # uncommitted changes to tracked files. Lands in installs/iso/result/iso/.
  scripts.build-iso = {
    description = "Build the aviuos installer ISO from this checkout";
    exec = ''
      set -eu
      cd "$DEVENV_ROOT/installs/iso"
      nix build . --out-link result --print-build-logs "$@"
      echo "build-iso: $(ls "$PWD"/result/iso/*.iso)"
    '';
  };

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
    echo "nix-config: run 'update' to rebuild $(hostname)"
    echo "  build-iso              build the installer ISO (installs/iso/result/iso)"
    echo "  rc                     Remote Control in the foreground (phone / claude.ai)"
    echo "  rc-service install     keep Remote Control running via a systemd user unit"
  '';
}
