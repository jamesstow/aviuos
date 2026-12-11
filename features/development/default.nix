{ config, lib, pkgs, aviuosLib, ... }:

# Writing software: editors, an AI assistant, toolchains for Go, Rust,
# .NET, Python, Node and C/C++, and the AWS, Azure, Google Cloud and Hetzner
# CLIs with Terraform/OpenTofu. Neovim with language servers, tmux, git and
# devenv are always there in the desktop profile (modules/system/editor,
# tmux, devenv, terminal); containers, Kubernetes and VMs are system modules
# (podman, k3s, virtualisation).

aviuosLib.mkFeature { inherit config lib; } {
  name        = "development";
  title       = "Development";
  description = "VS Code, JetBrains Toolbox, Claude Code, language toolchains and the AWS, Azure, Google Cloud and Hetzner CLIs.";
  order       = 40;

  apps = {
    vscode    = { pin = true; desktopFile = "code.desktop"; title = "Visual Studio Code"; description = "code editor"; packages = [ pkgs.vscode ]; };
    jetbrains = { pin = true; desktopFile = "jetbrains-toolbox.desktop"; title = "JetBrains Toolbox"; description = "installs, updates and launches the JetBrains IDEs"; packages = [ pkgs.jetbrains-toolbox ]; };
    claude    = { title = "Claude Code"; description = "Anthropic's coding assistant, in the terminal"; packages = [ pkgs.claude-code ]; };

    gateway  = { desktopFile = "gateway.desktop"; title = "JetBrains Gateway"; description = "JetBrains IDEs on a remote machine"; default = false; packages = [ pkgs.jetbrains-gateway ]; };
    goland   = { desktopFile = "goland.desktop"; title = "GoLand";   description = "JetBrains' Go IDE";       default = false; packages = [ pkgs.jetbrains.goland ]; };
    datagrip = { desktopFile = "datagrip.desktop"; title = "DataGrip"; description = "JetBrains' database IDE"; default = false; packages = [ pkgs.jetbrains.datagrip ]; };
    # Language toolchains, for the languages Neovim is set up for
    # (modules/system/editor, which has the language servers). A project's
    # devenv.nix can pin its own versions; these are for everything else.
    go = {
      title       = "Go toolchain";
      description = "go, goreleaser and make";
      packages    = with pkgs; [ go goreleaser gnumake ];
    };
    rust = {
      title       = "Rust toolchain";
      description = "cargo, rustc, clippy and rustfmt";
      packages    = with pkgs; [ cargo rustc clippy rustfmt ];
    };
    dotnet = {
      title       = ".NET SDK";
      description = "dotnet 10, with the C# and F# language servers and formatters for Neovim";
      packages    = with pkgs; [ dotnet-sdk_10 omnisharp-roslyn csharpier netcoredbg fsautocomplete fantomas ];
    };
    python = {
      title       = "Python";
      description = "python3 and uv";
      packages    = with pkgs; [ python3 uv ];
    };
    node = {
      title       = "Node.js";
      description = "node, npm and pnpm";
      packages    = with pkgs; [ nodejs pnpm ];
    };
    cpp = {
      title       = "C and C++ tools";
      description = "CMake, Ninja, gdb, and clangd (the language server) and clang-format";
      packages    = with pkgs; [ cmake ninja gdb clang-tools ];
    };

    kubernetes = {
      title       = "Kubernetes tools";
      description = "kubectl, k9s and Helm";
      default     = false;
      packages    = with pkgs; [ kubectl k9s kubernetes-helm ];
    };

    plastic = {
      title       = "Plastic SCM";
      description = "CLI and GUI apps for unity version control (aka plastic)";
      default     = false;
      packages    = with pkgs; [ plasticscm-client-complete ];
    };

    # Cloud providers' CLIs, and infrastructure as code.
    aws     = { title = "AWS CLI";          description = "aws, and the Session Manager plugin"; default = true;  packages = with pkgs; [ awscli2 ssm-session-manager-plugin ]; };
    azure   = { title = "Azure CLI";        description = "az";                                  default = false; packages = [ pkgs.azure-cli ]; };
    gcp     = { title = "Google Cloud CLI"; description = "gcloud, gsutil and bq";               default = false; packages = [ pkgs.google-cloud-sdk ]; };
    hetzner = { title = "Hetzner Cloud CLI"; description = "hcloud";                             default = false; packages = [ pkgs.hcloud ]; };
    iac = {
      title       = "Infrastructure as code";
      description = "Terraform, OpenTofu and Packer";
      packages    = with pkgs; [ terraform opentofu packer ];
    };
    digitalocean = { title = "DigitalOcean CLI"; description = "doctl";                    default = false; packages = [ pkgs.doctl ]; };
    oracle       = { title = "Oracle Cloud CLI"; description = "oci";                      default = false; packages = [ pkgs.oci-cli ]; };
    fly          = { title = "Fly.io CLI";       description = "flyctl";                   default = false; packages = [ pkgs.flyctl ]; };
    cloudflare   = { title = "Cloudflare tools"; description = "cloudflared and wrangler"; default = false; packages = with pkgs; [ cloudflared wrangler ]; };
    tracing = {
      title       = "Kernel tracing";
      description = "bpftrace, bpftop and bpftool";
      default     = false;
      packages    = with pkgs; [ bpftrace bpftop bpftools ];
    };
    gh         = { title = "GitHub CLI"; description = "gh: pull requests, issues and Actions from the terminal"; default = false; packages = [ pkgs.gh ]; };
    bruno      = { desktopFile = "bruno.desktop"; title = "Bruno"; description = "API client";                    default = false; packages = [ pkgs.bruno ]; };
    perforce   = { title = "Perforce";   description = "p4 and P4V";                                              default = false; packages = with pkgs; [ p4 p4v ]; };
    powershell = { title = "PowerShell"; description = "Microsoft's shell";                                       default = false; packages = [ pkgs.powershell ]; };
    android    = { title = "Android tools"; description = "adb and fastboot";                                     default = false; packages = [ pkgs.android-tools ]; };
    opencode   = { title = "opencode";   description = "open-source coding assistant";                            default = false; packages = [ pkgs.opencode ]; };
    aider      = { title = "aider";      description = "AI pair programming in the terminal";                     default = false; packages = [ pkgs.aider-chat-full ]; };
    remmina    = { 
      title = "Remmina"; 
      desktopFile = "org.remmina.Remmina.desktop"; 
      description = "remote desktop client (RDP, VNC, SSH)"; 
      packages = [ pkgs.remmina ]; 
    };
  };
}
