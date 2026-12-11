{ config, pkgs, lib, ... }:

# Local Kubernetes: a single-node k3s cluster on this machine.
#
# Every user gets it in their ~/.kube/config as the context `k3s-local`,
# added once at login (a user service): a new ~/.kube/config is created with
# it as the current context, an existing one gains it without anything else
# changing. It's never added again after that, so a user who removes or
# edits it keeps their change. For that, k3s writes its kubeconfig
# (/etc/rancher/k3s/k3s.yaml, the cluster's admin credentials) readable by
# every local user: anyone who can log in here can administer this local
# cluster, much as they can run containers.

let
  cfg = config.aviuos.k3s;

  seedKubeconfig = pkgs.writeShellApplication {
    name = "aviuos-k3s-kubeconfig";
    runtimeInputs = with pkgs; [ coreutils gnused kubectl ];
    text = ''
      src=/etc/rancher/k3s/k3s.yaml
      state="''${XDG_STATE_HOME:-$HOME/.local/state}/aviuos"
      marker="$state/k3s-kubeconfig-added"
      [ -e "$marker" ] && exit 0

      # k3s writes the file once it's up; give it a couple of minutes on
      # the first boot.
      for _ in $(seq 60); do [ -r "$src" ] && break; sleep 2; done
      [ -r "$src" ] || { echo "no readable $src; trying again next login"; exit 0; }

      tmp=$(mktemp -d)
      trap 'rm -rf "$tmp"' EXIT

      # k3s names its cluster, user and context all "default"; rename them
      # so they can't clash with entries the user already has.
      sed -E 's/^(\s*-?\s*(name|cluster|user|current-context): )default$/\1k3s-local/' \
        "$src" > "$tmp/k3s.yaml"

      mkdir -p "$HOME/.kube"
      config="$HOME/.kube/config"
      if [ ! -s "$config" ]; then
        install -m600 "$tmp/k3s.yaml" "$config"
      elif ! kubectl --kubeconfig "$config" config get-contexts -o name | grep -qx k3s-local; then
        # The user's file first, so its current context stays current.
        KUBECONFIG="$config:$tmp/k3s.yaml" kubectl config view --flatten > "$tmp/merged"
        install -m600 "$tmp/merged" "$config"
      fi

      mkdir -p "$state"
      touch "$marker"
    '';
  };
in
{
  options.aviuos.k3s = {
    enable = lib.mkEnableOption "Local kubernetes via k3s";
  };

  config = lib.mkIf cfg.enable {
    networking.firewall.allowedTCPPorts = [
      6443 # k3s: required so that pods can reach the API server (running on port 6443 by default)
    ];
    services.k3s.enable = true;
    services.k3s.role = "server";
    services.k3s.extraFlags = toString [
      "--write-kubeconfig-mode=0644"
    ];
    systemd.network.links."10-k3s-flannel" = {
      matchConfig.OriginalName = "flannel.1";
      linkConfig.Name = "local-k3s";
    };

    environment.systemPackages = [ pkgs.kubectl ];

    systemd.user.services.aviuos-k3s-kubeconfig = {
      description = "Add the local k3s cluster to ~/.kube/config (once)";
      wantedBy    = [ "default.target" ];
      serviceConfig = {
        Type      = "oneshot";
        ExecStart = lib.getExe seedKubeconfig;
      };
    };
  };
}
