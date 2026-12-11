{ config, lib, pkgs, ... }:

# `rebuild`: one command, on every aviuos machine, for applying its config.
#
#   rebuild                 rebuild from this machine's config and switch to it
#   rebuild boot|test|build|dry-build ...
#                           any other nixos-rebuild action; extra arguments go
#                           to nixos-rebuild
#   rebuild update [action] refresh the base to its latest commit (like
#                           apt update && apt upgrade), commit the new
#                           flake.lock, then rebuild
#   rebuild dirty [action]  the same as rebuild, but allows uncommitted changes
#                           (the generation is labelled -dirty)
#   update [action]         short for rebuild update
#   rebuild iso [checkout] [args]
#                           build the installer ISO (keeping only the newest;
#                           older builds are removed); extra arguments go to
#                           nix build. With a checkout of another flake built
#                           like aviuos (one with installs/iso, e.g. wizardOs),
#                           its ISO instead.
#   rebuild vm [checkout] [role] [args]
#                           a disk image of a freshly installed machine (the
#                           install template; for a role, if the flake has
#                           roles), copied to ~/<flake>-vm/<name>.qcow2 to boot
#                           in virt-manager (UEFI). Log in as the template's
#                           user with password "test".
#
# The config is the flake in `flake` (/etc/nix-config on a machine installed
# from the ISO), at nixosConfigurations.<hostname>. A checkout that isn't
# yours (root's /etc/nix-config) is handled as root, via sudo.
#
# After a successful switch or boot it keeps the newest keepGenerations
# system generations (5 by default) and collects the garbage.
#
# It only rebuilds from a committed tree (`rebuild dirty`, or REBUILD_ALLOW_DIRTY=1, to override)
# and names the generation after what it is and where it came from:
#   <nixos version>-<build time>-<commit subject>-<short sha>
# which shows in the boot menu and in `nixos-rebuild list-generations`.
#
# AVIUOS_BASE=<checkout> builds against a local checkout of the base instead
# of the locked commit, to try base changes before pushing them; the
# generation is labelled -localbase. `rebuild iso` builds from AVIUOS_BASE,
# else baseCheckout, else the base this system was built from.

let
  cfg = config.aviuos.rebuild;

  # This system's own copy of the base, for `rebuild iso` without a checkout.
  baseSource = ../../..;

  rebuild = pkgs.writeShellApplication {
    name = "rebuild";
    runtimeInputs = [ pkgs.coreutils pkgs.gnused pkgs.git pkgs.util-linux pkgs.getent config.nix.package ];
    text = ''
      flake=''${REBUILD_FLAKE:-${cfg.flake}}
      host=${config.networking.hostName}

      usage() {
        cat <<'EOF'
      usage: rebuild [ACTION] [nixos-rebuild args...]   rebuild from this machine's config
             rebuild dirty [ACTION] [args...]           rebuild with uncommitted changes
             rebuild update [ACTION] [args...]          refresh the base, then rebuild
             rebuild iso [checkout] [nix build args...] build the installer ISO
             rebuild vm [checkout] [role] [args...]     build a test VM disk image
      ACTION is a nixos-rebuild action: switch (the default), boot, test, build, ...
      EOF
      }

      # A checkout owned by someone else (root's /etc/nix-config) is read
      # and written as its owner: git and nix both refuse repositories owned
      # by another user.
      if [ "$(id -u)" -ne 0 ] && [ -d "$flake" ] && [ ! -w "$flake" ]; then
        # The setuid sudo, not one from the store (which has no setuid bit).
        exec /run/wrappers/bin/sudo --preserve-env=AVIUOS_BASE,REBUILD_ALLOW_DIRTY,REBUILD_FLAKE \
          "$0" "$@"
      fi

      # Run as root (the nightly update, modules/system/autoupdate) on a
      # checkout someone else owns, git and the lock file update run as that
      # owner: git refuses another user's repository, and anything root
      # wrote into it would be root-owned. Only nixos-rebuild needs root.
      owner=$(stat -c %U "$flake" 2>/dev/null || echo root)
      as_owner() {
        if [ "$(id -u)" -eq 0 ] && [ "$owner" != root ]; then
          runuser -u "$owner" -- env HOME="$(getent passwd "$owner" | cut -d: -f6)" "$@"
        else
          "$@"
        fi
      }
      g() { as_owner git -C "$flake" "$@"; }

      in_git() { g rev-parse --is-inside-work-tree >/dev/null 2>&1; }

      base_args=()
      if [ -n "''${AVIUOS_BASE:-}" ]; then
        base_args=(--override-input nix-base "path:$(realpath "$AVIUOS_BASE")")
        echo "rebuild: using the base from $AVIUOS_BASE, not flake.lock"
      fi

      check_clean() {
        in_git || return 0
        local dirty
        dirty=$(g status --porcelain -- .)
        [ -z "$dirty" ] && return 0
        if [ -z "''${REBUILD_ALLOW_DIRTY:-}" ]; then
          echo "rebuild: uncommitted changes in $flake — commit them first," >&2
          echo "         or use 'rebuild dirty' to build anyway:" >&2
          while IFS= read -r line; do echo "         $line" >&2; done <<< "$dirty"
          exit 1
        fi
        echo "rebuild: tree is dirty, labelling this generation -dirty"
        dirty_label=-dirty
      }

      apply() {
        local action=''${1:-switch}
        [ $# -gt 0 ] && shift
        dirty_label=""
        check_clean

        # The version comes from evaluating the new config: the only honest
        # way to know the version the *new* generation will have. The label
        # becomes part of a store path name, so no colons: ISO 8601 basic.
        local version label
        if ! version=$(nix eval --raw "''${base_args[@]}" \
            "$flake#nixosConfigurations.$host.config.system.nixos.version" 2>/dev/null); then
          echo "rebuild: could not evaluate $flake#nixosConfigurations.$host" >&2
          exit 1
        fi
        label="$version-$(date -u +%Y%m%dT%H%M%SZ)"
        if in_git; then
          label="$label-$(g log -1 --pretty=%s \
            | tr -c 'a-zA-Z0-9' '-' | tr -s '-' | cut -c1-24 | sed 's/^-//; s/-$//')"
          label="$label-$(g rev-parse --short HEAD)"
        fi
        label="$label$dirty_label"
        if [ -n "''${AVIUOS_BASE:-}" ]; then label="$label-localbase"; fi
        export NIXOS_LABEL="$label"

        # --impure: system.nixos.label is read from NIXOS_LABEL. The system's
        # own nixos-rebuild, so rebuild events still reach anything hooked
        # into it (modules/system/telemetry).
        local sudo_flag=()
        if [ "$(id -u)" -ne 0 ]; then sudo_flag=(--sudo); fi
        echo "rebuild: nixos-rebuild $action, $flake#$host, generation $label"
        /run/current-system/sw/bin/nixos-rebuild "$action" "''${sudo_flag[@]}" --impure \
          "''${base_args[@]}" --flake "$flake#$host" "$@"

        case "$action" in switch|boot) clean_up ;; esac
      }

      # After a successful switch or boot: keep the newest ${toString cfg.keepGenerations}
      # system generations, rewrite the boot menu so it only lists those, and
      # collect the garbage they leave. keepGenerations = 0 turns this off.
      clean_up() {
        local keep=${toString cfg.keepGenerations}
        [ "$keep" -gt 0 ] || return 0
        local as_root=()
        if [ "$(id -u)" -ne 0 ]; then as_root=(/run/wrappers/bin/sudo); fi
        local profile=/nix/var/nix/profiles/system
        # Counted from the generation links: listing them through nix-env
        # takes the profile's lock, which only root may.
        generations() { local n=0 link; for link in "$profile"-*-link; do [ -e "$link" ] && n=$((n + 1)); done; echo "$n"; }
        local before after
        before=$(generations)
        "''${as_root[@]}" nix-env --profile "$profile" --delete-generations "+$keep" >/dev/null
        after=$(generations)
        if [ "$after" -lt "$before" ]; then
          echo "rebuild: removed $((before - after)) old generation(s), keeping the newest $keep"
          # The boot menu still lists the removed ones until it's rewritten.
          "''${as_root[@]}" "$profile/bin/switch-to-configuration" boot >/dev/null
        fi
        echo "rebuild: collecting garbage"
        "''${as_root[@]}" nix-collect-garbage 2>&1 | tail -n1
      }

      update() {
        check_clean
        echo "rebuild: refreshing ${lib.concatStringsSep ", " cfg.updateInputs}"
        as_owner nix flake update ${lib.escapeShellArgs cfg.updateInputs} --flake "$flake"
        if in_git && ! g diff --quiet -- flake.lock; then
          local ident=()
          if [ -z "$(g config user.email || true)" ]; then
            ident=(-c user.name="aviuos rebuild" -c "user.email=root@$host")
          fi
          g "''${ident[@]}" commit -q -m "''${REBUILD_COMMIT_MESSAGE:-rebuild update: refresh the base}" -- flake.lock
          echo "rebuild: committed the new flake.lock"
        else
          echo "rebuild: the base is already up to date"
        fi
        apply "$@"
      }

      # The flake `rebuild iso` and `rebuild vm` build from: a checkout
      # given as the first argument (one with installs/iso), else AVIUOS_BASE,
      # else baseCheckout, else this system's own copy of the base. Sets
      # src, ref (its installs/iso flake), name (for output paths) and
      # shifted (how many arguments it took).
      pick_source() {
        shifted=0
        src=""
        if [ -n "''${1:-}" ] && [ -f "$1/installs/iso/flake.nix" ]; then
          src=$1
          shifted=1
        else
          src=''${AVIUOS_BASE:-${if cfg.baseCheckout == null then "" else cfg.baseCheckout}}
        fi
        if [ -n "$src" ]; then
          # A checkout: as a git flake, so it sees exactly the tracked files.
          ref="$(realpath "$src")/installs/iso"
          name=$(basename "$(realpath "$src")" | tr '[:upper:]' '[:lower:]')
        else
          src=${baseSource}
          ref="path:$src/installs/iso"
          name=aviuos
        fi
      }

      vm() {
        local src ref name shifted
        pick_source "$@"
        shift "$shifted"
        local attr=vm
        if [ -n "''${1:-}" ] && [[ $1 != -* ]]; then attr="vm-$1"; shift; fi

        local dir=''${REBUILD_VM_OUT:-$HOME/$name-vm}
        local link
        link=$(mktemp -u "''${TMPDIR:-/tmp}/rebuild-vm.XXXXXX")
        echo "rebuild: building the $attr disk image from $src"
        nix build "$ref#$attr" --no-write-lock-file --out-link "$link" --print-build-logs "$@"

        mkdir -p "$dir"
        local image="$dir/$attr.qcow2"
        [ -e "$image" ] && echo "rebuild: replacing $image"
        install -m644 "$link"/*.qcow2 "$image"
        rm -f "$link"
        echo "rebuild: $image"
        echo "rebuild: in virt-manager: New VM > Import existing disk image > this file;"
        echo "rebuild: before finishing, tick Customize and set Firmware to UEFI."
      }

      iso() {
        local src ref name shifted
        pick_source "$@"
        shift "$shifted"
        local out=''${REBUILD_ISO_OUT:-$PWD/$name-iso}
        echo "rebuild: building the installer ISO from $src"
        nix build "$ref" --no-write-lock-file --out-link "$out" --print-build-logs "$@"
        echo "rebuild: $(ls "$out"/iso/*.iso)"

        # Only the newest ISO is kept: stray `nix build` result links (in the
        # checkout, or here) keep older ISOs alive, and are easy to boot by
        # mistake; remove them, then collect what they held.
        local link
        for link in "$src"/result* "$src"/installs/iso/result* "$PWD"/result*; do
          if [ -L "$link" ] && [ "$(realpath -s "$link")" != "$(realpath -s "$out")" ] \
             && [[ $(readlink "$link") == /nix/store/* ]]; then
            echo "rebuild: removing the old build link $link"
            rm "$link"
          fi
        done
        echo "rebuild: collecting garbage (older ISOs)"
        local as_root=()
        if [ "$(id -u)" -ne 0 ]; then as_root=(/run/wrappers/bin/sudo); fi
        "''${as_root[@]}" nix-collect-garbage 2>&1 | tail -n1
      }

      case "''${1:-}" in
        update)        shift; update "$@" ;;
        dirty)         shift; REBUILD_ALLOW_DIRTY=1; apply "$@" ;;
        iso)           shift; iso "$@" ;;
        vm)            shift; vm "$@" ;;
        -h|--help|help) usage ;;
        *)             apply "$@" ;;
      esac
    '';
  };
in
{
  options.aviuos.rebuild = {
    enable = lib.mkEnableOption "the rebuild command (rebuild, rebuild update, rebuild iso)" // {
      default = true;
    };

    flake = lib.mkOption {
      type        = lib.types.str;
      default     = if config.aviuos.autoUpdate.localFlake != null
                    then config.aviuos.autoUpdate.localFlake
                    else "/etc/nix-config";
      defaultText = lib.literalExpression ''config.aviuos.autoUpdate.localFlake, else "/etc/nix-config"'';
      description = "The flake this machine is built from (its nixosConfigurations.<hostname>).";
      example     = "/home/me/nix-config";
    };

    updateInputs = lib.mkOption {
      type        = lib.types.listOf lib.types.str;
      default     = config.aviuos.autoUpdate.updateInputs;
      defaultText = lib.literalExpression "config.aviuos.autoUpdate.updateInputs";
      description = "Flake inputs `rebuild update` refreshes.";
    };

    keepGenerations = lib.mkOption {
      type        = lib.types.ints.unsigned;
      default     = config.aviuos.nixSettings.keepGenerations;
      defaultText = lib.literalExpression "config.aviuos.nixSettings.keepGenerations (5)";
      description = ''
        After each successful `rebuild` or `update` (switch or boot), keep
        only this many system generations, newest first, and collect the
        garbage. 0 keeps everything.
      '';
      example = 10;
    };

    baseCheckout = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = null;
      description = ''
        A local checkout of the base, which `rebuild iso` builds from. Null
        builds from the base this system was built from.
      '';
      example = "/home/me/aviuos";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [
      rebuild
      # `update` is short for `rebuild update`: refresh the base and rebuild.
      (pkgs.writeShellScriptBin "update" ''exec ${rebuild}/bin/rebuild update "$@"'')
      # Tab completion for both in zsh, picked up from share/zsh/site-functions.
      (pkgs.writeTextDir "share/zsh/site-functions/_rebuild" (builtins.readFile ./_rebuild))
    ];
  };
}
