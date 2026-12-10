{ config, lib, pkgs, ... }:

# Marks each nixos-rebuild switch/boot/test (by hand, or the nightly update
# from autoUpdate, aviuos-update.service) in the homelab's observability stack:
#
# - "rebuild started" / "rebuild complete" (or "rebuild failed") log lines,
#   through the same OTLP relay as the host metrics, so they land in Loki as
#   service_name="nixos-rebuild" with the host, action and versions attached.
# - Optionally, a Grafana annotation spanning the whole rebuild (created when
#   it starts, its end set when it finishes). Needs a Grafana service account
#   token that can write annotations (Editor).
#
# Both are done by wrapping config.system.build.nixos-rebuild: the
# nixos-rebuild on PATH, which `rebuild` and the nightly update run. Sending is
# best-effort with short timeouts: a missing tailnet or relay never fails or
# slows down a rebuild.

let
  cfg = config.aviuos.telemetry.rebuildEvents;

  # As in nixos/modules/installer/tools/tools.nix.
  nixos-rebuild = pkgs.nixos-rebuild-ng.override { nix = config.nix.package; };

  wrapper = pkgs.writeShellApplication {
    name = "nixos-rebuild";
    runtimeInputs = with pkgs; [ coreutils curl jq ];
    bashOptions = [ "nounset" "pipefail" ];
    # The $ in jq programs is jq's, not the shell's.
    excludeShellChecks = [ "SC2016" ];
    text = ''
      real=${lib.getExe nixos-rebuild}

      action=""
      for arg in "$@"; do
        case "$arg" in
          switch|boot|test) action=$arg; break ;;
          build|dry-build|dry-activate|build-vm|build-vm-with-bootloader|build-image|edit|repl|list-generations) break ;;
        esac
      done
      [ -n "$action" ] || exec "$real" "$@"

      host=${lib.escapeShellArg config.networking.hostName}
      otlp=${lib.escapeShellArg "${config.aviuos.telemetry.endpoint}/v1/logs"}
      grafana=${lib.escapeShellArg (toString cfg.grafana.url)}
      tokenFile=${lib.escapeShellArg (toString cfg.grafana.tokenFile)}

      version()    { cat "$1/nixos-version" 2>/dev/null || echo unknown; }
      generation() { local l; l=$(readlink /nix/var/nix/profiles/system 2>/dev/null) || l=system-unknown-link; l=''${l#system-}; echo "''${l%-link}"; }

      # send_log SEVERITY MESSAGE KEY=VALUE...
      send_log() {
        local severity=$1 msg=$2; shift 2
        local attrs
        attrs=$(for kv in "$@"; do jq -nc --arg k "''${kv%%=*}" --arg v "''${kv#*=}" '{key: $k, value: {stringValue: $v}}'; done | jq -sc .)
        jq -nc --arg host "$host" --arg sev "$severity" --arg msg "$msg" --arg t "$(date +%s%N)" --argjson attrs "$attrs" '
          { resourceLogs: [{
              resource: { attributes: [
                { key: "service.name", value: { stringValue: "nixos-rebuild" } },
                { key: "host.name",    value: { stringValue: $host } } ] },
              scopeLogs: [{ scope: { name: "nixos-rebuild" }, logRecords: [{
                timeUnixNano: $t, severityText: $sev,
                body: { stringValue: $msg }, attributes: $attrs }] }] }] }' \
          | curl -fsS --max-time 5 -o /dev/null -H 'Content-Type: application/json' --data-binary @- "$otlp" \
          || true
      }

      token=""
      if [ -n "$grafana" ] && [ -r "$tokenFile" ]; then token=$(<"$tokenFile"); fi
      grafana_api() {
        [ -n "$token" ] || return 1
        curl -fsS --max-time 5 -H "Authorization: Bearer $token" -H 'Content-Type: application/json' "$@"
      }

      fromVersion=$(version /run/current-system)
      fromGen=$(generation)
      start=$(date +%s)

      send_log INFO "rebuild started" action="$action" version.from="$fromVersion" generation.from="$fromGen" user="$(id -un)"

      # Only with a token: without one grafana_api returns before reading its
      # input, and jq complained of a broken pipe on every rebuild.
      annotation=""
      if [ -n "$token" ]; then
        annotation=$(jq -nc --argjson t "$(( start * 1000 ))" --arg host "$host" --arg action "$action" \
            --arg text "$host: nixos-rebuild $action started (generation $fromGen, $fromVersion)" \
            '{ time: $t, tags: ["nixos-rebuild", $host, $action], text: $text }' \
          | grafana_api -X POST --data-binary @- "$grafana/api/annotations" | jq -r '.id // empty') || annotation=""
      fi

      # Ctrl-C reaches nixos-rebuild too; note it and still report the end.
      interrupted=""
      trap 'interrupted=1' INT TERM
      "$real" "$@"
      status=$?
      trap - INT TERM

      end=$(date +%s)
      took=$(( end - start ))
      duration="$(( took / 60 ))m$(( took % 60 ))s"
      if [ "$action" = boot ]; then toVersion=$(version /nix/var/nix/profiles/system); else toVersion=$(version /run/current-system); fi
      toGen=$(generation)

      if [ "$status" -eq 0 ]; then result=succeeded; severity=INFO;  msg="rebuild complete"
      elif [ -n "$interrupted" ]; then result=interrupted; severity=WARN; msg="rebuild interrupted"
      else result=failed; severity=ERROR; msg="rebuild failed"; fi

      send_log "$severity" "$msg" action="$action" result="$result" exit.code="$status" duration.seconds="$took" \
        version.from="$fromVersion" version.to="$toVersion" generation.from="$fromGen" generation.to="$toGen" user="$(id -un)"

      if [ -n "$annotation" ]; then
        jq -nc --argjson t "$(( end * 1000 ))" --arg host "$host" --arg action "$action" --arg result "$result" \
            --arg text "$host: nixos-rebuild $action $result in $duration (generation $fromGen → $toGen, $fromVersion → $toVersion)" \
            '{ timeEnd: $t, tags: ["nixos-rebuild", $host, $action, $result], text: $text }' \
          | grafana_api -X PATCH --data-binary @- "$grafana/api/annotations/$annotation" -o /dev/null || true
      fi

      exit "$status"
    '';
  };
in
{
  options.aviuos.telemetry.rebuildEvents = {
    enable = lib.mkEnableOption "rebuild start/end events in Loki (and Grafana annotations)" // {
      default = config.aviuos.telemetry.enable;
      defaultText = lib.literalExpression "config.aviuos.telemetry.enable";
    };

    grafana = {
      url = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = "Grafana base URL for rebuild annotations; null sends only the Loki logs.";
        example = "https://grafana.example.ts.net";
      };

      tokenFile = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        description = ''
          File holding a Grafana service account token (Editor) for the
          annotations. Must be readable by whoever runs nixos-rebuild: root,
          and wheel for `nixos-rebuild --sudo`.
        '';
      };
    };
  };

  config = lib.mkIf cfg.enable {
    system.build.nixos-rebuild = lib.mkForce (pkgs.symlinkJoin {
      name = "nixos-rebuild-with-events";
      paths = [ nixos-rebuild ];
      postBuild = ''
        rm $out/bin/nixos-rebuild
        ln -s ${lib.getExe wrapper} $out/bin/nixos-rebuild
      '';
      meta.mainProgram = "nixos-rebuild";
    });
  };
}
