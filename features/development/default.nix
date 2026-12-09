{ config, lib, pkgs, aviuosLib, ... }:

# Writing software: editors, an AI assistant, and language and cloud
# toolchains as extras. Git and the shell tools are always there (see
# modules/system/terminal); containers, Kubernetes and VMs are system
# modules (podman, k3s, virtualisation).

aviuosLib.mkFeature { inherit config lib; } {
  name        = "development";
  title       = "Development";
  description = "VS Code, JetBrains Toolbox, Claude Code and Remmina, plus toolchains as extras.";
  order       = 40;

  apps = {
    vscode    = { pin = true; desktopFile = "code.desktop"; title = "Visual Studio Code"; description = "code editor"; packages = [ pkgs.vscode ]; };
    jetbrains = { pin = true; desktopFile = "jetbrains-toolbox.desktop"; title = "JetBrains Toolbox"; description = "installs, updates and launches the JetBrains IDEs"; packages = [ pkgs.jetbrains-toolbox ]; };
    claude    = { title = "Claude Code"; description = "Anthropic's coding assistant, in the terminal"; packages = [ pkgs.claude-code ]; };

    gateway  = { desktopFile = "gateway.desktop"; title = "JetBrains Gateway"; description = "JetBrains IDEs on a remote machine"; default = false; packages = [ pkgs.jetbrains-gateway ]; };
    goland   = { desktopFile = "goland.desktop"; title = "GoLand";   description = "JetBrains' Go IDE";       default = false; packages = [ pkgs.jetbrains.goland ]; };
    datagrip = { desktopFile = "datagrip.desktop"; title = "DataGrip"; description = "JetBrains' database IDE"; default = false; packages = [ pkgs.jetbrains.datagrip ]; };
    go = {
      title       = "Go toolchain";
      description = "go, gopls, goreleaser and make";
      default     = false;
      packages    = with pkgs; [ go gopls goreleaser gnumake ];
    };
    kubernetes = {
      title       = "Kubernetes tools";
      description = "kubectl, k9s and Helm";
      default     = false;
      packages    = with pkgs; [ kubectl k9s kubernetes-helm ];
    };
    cloud = {
      title       = "Cloud and infrastructure tools";
      description = "Terraform, Packer and the AWS CLI";
      default     = false;
      packages    = with pkgs; [ terraform packer awscli2 ];
    };
    tracing = {
      title       = "Kernel tracing";
      description = "bpftrace, bpftop and bpftool";
      default     = false;
      packages    = with pkgs; [ bpftrace bpftop bpftools ];
    };
    bruno      = { desktopFile = "bruno.desktop"; title = "Bruno";      description = "API client";                 default = false; packages = [ pkgs.bruno ]; };
    perforce   = { title = "Perforce";   description = "p4 and P4V";                 default = false; packages = with pkgs; [ p4 p4v ]; };
    powershell = { title = "PowerShell"; description = "Microsoft's shell";          default = false; packages = [ pkgs.powershell ]; };
    android    = { title = "Android tools"; description = "adb and fastboot";        default = false; packages = [ pkgs.android-tools ]; };
    opencode   = { title = "opencode";   description = "open-source coding assistant"; default = false; packages = [ pkgs.opencode ]; };
    aider      = { title = "aider";      description = "AI pair programming in the terminal"; default = false; packages = [ pkgs.aider-chat-full ]; };
    remmina    = { desktopFile = "org.remmina.Remmina.desktop"; title = "Remmina"; description = "remote desktop client (RDP, VNC, SSH)"; packages = [ pkgs.remmina ]; };
  };
}
