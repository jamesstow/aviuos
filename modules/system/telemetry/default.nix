{ config, lib, pkgs, ... }:

# Host metrics pushed over OTLP/HTTP to the homelab's OpenTelemetry relay
# (then Mimir, Grafana and Home Assistant): an OpenTelemetry Collector with
# the hostmetrics receiver (CPU, memory, disk, filesystem, network, load),
# sent with host.name set to this machine's hostname. A file-backed queue
# keeps metrics through short outages of the relay or the tailnet.

let
  cfg = config.aviuos.telemetry;
in
{
  imports = [ ./rebuild-events.nix ];

  options.aviuos.telemetry = {
    enable = lib.mkEnableOption "host metrics pushed to an OTLP endpoint";

    endpoint = lib.mkOption {
      type = lib.types.str;
      description = "OTLP/HTTP base URL; /v1/metrics is appended.";
      example = "https://otel.example.ts.net";
    };

    interval = lib.mkOption {
      type = lib.types.str;
      default = "30s";
      description = "How often metrics are collected.";
    };

    interfaces = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ ];
      description = "Network interfaces to report; empty reports all of them (including container veths).";
      example = [ "eno1" "wlp13s0" ];
    };

    mountPoints = lib.mkOption {
      type = lib.types.listOf lib.types.str;
      default = [ "/" ];
      description = "Filesystems to report usage for.";
    };
  };

  config = lib.mkIf cfg.enable {
    services.opentelemetry-collector = {
      enable = true;
      package = pkgs.opentelemetry-collector-contrib;
      settings = {
        receivers = {
          host_metrics = {
            collection_interval = cfg.interval;
            scrapers = {
              cpu.metrics."system.cpu.utilization".enabled = true;
              memory.metrics."system.memory.utilization".enabled = true;
              load = { };
              paging = { };
              processes = { };
              system = { };
              disk.include = {
                devices = [ "^nvme[0-9]+n[0-9]+$" "^sd[a-z]+$" ];
                match_type = "regexp";
              };
              filesystem = {
                include_mount_points = {
                  mount_points = cfg.mountPoints;
                  match_type = "strict";
                };
                metrics."system.filesystem.utilization".enabled = true;
              };
              network = lib.optionalAttrs (cfg.interfaces != [ ]) {
                include = {
                  interfaces = cfg.interfaces;
                  match_type = "strict";
                };
              };
            };
          };
        };

        processors = {
          "resource/host".attributes = [
            { key = "host.name"; value = config.networking.hostName; action = "upsert"; }
          ];
          batch = { };
        };

        exporters.otlp_http = {
          endpoint = cfg.endpoint;
          retry_on_failure.max_elapsed_time = "1h";
          sending_queue.storage = "file_storage";
        };

        extensions.file_storage = {
          directory = "/var/lib/opentelemetry-collector/queue";
          create_directory = true;
        };

        service = {
          extensions = [ "file_storage" ];
          # The collector's own metrics aren't needed (and would listen on :8888).
          telemetry.metrics.level = "none";
          pipelines.metrics = {
            receivers = [ "host_metrics" ];
            processors = [ "resource/host" "batch" ];
            exporters = [ "otlp_http" ];
          };
        };
      };
    };
  };
}
