# NixOS Base — Installation & Operations Guide

## Overview

This repository is a **base library** that downstream install flakes build on. It provides shared NixOS modules, configuration defaults, and the helper functions under `lib`. It does not define any machines of its own.

Every option this repo declares lives under the `aviuos.*` namespace, so it can never collide with an upstream nixpkgs option and you can always tell at a glance which options are ours.

```
nix-config/                 ← this repo (base library)
  flake.nix                 ← exposes lib.*, all shared inputs
  lib/mkOutputs.nix         ← the core composition function
  lib/loadModules.nix       ← directory → imports list
  lib/mkHome.nix            ← standalone home-manager configs
  modules/                  ← shared NixOS modules (Plymouth, SSSD, etc.)
  modules/assets.nix        ← assets/ exposed as aviuos.assets.<name>
  assets/                   ← static files, auto-discovered
  vendor/                   ← third-party blobs (debs etc.), tracked in git
  configuration.nix         ← base defaults applied to every host
  installs/
    personal/               ← Jim's machines (standalone flake)
    friends/                ← Friends' machines (standalone flake)
```

Each `installs/<name>/` directory is a self-contained flake. They can also live in separate private repos — the only dependency is this base repo.

---

## Layered Flake Architecture

The whole helper set is public, not just the entry point — a calling flake can
use `lib.mkOutputs`, `lib.loadModules` (every `<dir>/*/default.nix` as an
imports list) and `lib.mkHome` (a standalone home-manager configuration).

Downstream flakes use the base by calling `lib.mkOutputs`:

```nix
# installs/bumplug/flake.nix
{
  description = "Bumplug's NixOS configuration";
  outputs = { nix-base, ... }:
    nix-base.lib.mkOutputs {
      hostsDir = ./hosts;
      usersDir = ./users;
    };
  inputs.nix-base.url = "path:/home/jim/nix-config";
  # For a separate git repo:
  # inputs.nix-base.url = "github:jamesstow/nix-config";
}
```

`mkOutputs` automatically:
- Discovers all `hosts/<name>/` directories and produces `nixosConfigurations`
- Discovers all `users/<name>/` directories and wires them into home-manager
- Applies shared modules (Plymouth wrapper, auto-update, sops, stylix, etc.)
- Threads all base flake inputs (nixpkgs, home-manager, sops-nix, disko, …) through to every host — **no `follows` declarations needed in downstream flakes**

### Propagating base updates to downstreams

Base *code* changes propagate automatically — `mkOutputs` is re-evaluated on each build.

Base *input version* changes (e.g. nixpkgs bump) require running in each downstream:

```sh
nix flake update nix-base
```

Or automate with the DeterminateSystems `update-flake-lock` GitHub Action.

---

## Adding a Host

1. Create `hosts/<hostname>/configuration.nix` and `hosts/<hostname>/hardware-configuration.nix`.
2. Generate hardware config on the target machine:
   ```sh
   nixos-generate-config --show-hardware-config > hardware-configuration.nix
   ```
3. Minimal `configuration.nix`:
   ```nix
   { config, lib, pkgs, ... }:
   {
     networking.hostName = "myhostname";
     aviuos.allowedUsers = [ "alice" ];   # users from users/ to configure via home-manager
     aviuos.autoUpdate.branch = "main";   # or omit to disable
   }
   ```
4. Build: `nixos-rebuild switch --flake .#myhostname`

---

## Adding a User

1. Create `users/<username>/default.nix` — this is the home-manager module for the user:
   ```nix
   { config, pkgs, ... }:
   {
     home.stateVersion = "25.11";
     programs.home-manager.enable = true;
     home.packages = with pkgs; [ htop ];
   }
   ```
2. Optionally create `users/<username>/system.nix` for system-level config (groups, ssh keys, etc.):
   ```nix
   { config, ... }:
   {
     users.users.alice = {
       isNormalUser  = true;
       extraGroups   = [ "wheel" "networkmanager" ];
       openssh.authorizedKeys.keys = [ "ssh-ed25519 AAAA..." ];
     };
   }
   ```
3. Add the username to `aviuos.allowedUsers` in the relevant host's `configuration.nix`.

---

## Auto-Update

Hosts with `aviuos.autoUpdate.branch` set pull from the git remote and switch automatically via `system.autoUpgrade`. The branch name controls which channel of the downstream flake is tracked.

```nix
aviuos.autoUpdate = {
  enable = true;     # true by default when branch is set
  branch = "main";
};
```

---

## Sops Secrets

The sops-nix module is always loaded by the base (it's harmless with no secrets defined). Secrets are configured per host in the install flake, not in the base.

```nix
# hosts/<name>/configuration.nix
{
  sops.age.sshKeyPaths = [ "/etc/ssh/ssh_host_ed25519_key" ];
  sops.defaultSopsFile = ../../users/alice/secrets.yaml;
  sops.secrets."my_secret" = { owner = "alice"; };
}
```

Encrypt secrets with `sops`:
```sh
sops users/alice/secrets.yaml
```

The host's SSH ed25519 key is used as the age recipient. Add it to `.sops.yaml` in the install flake.

---

## Plymouth Boot Splash

The `aviuos.plymouth` option wraps Plymouth with sensible defaults. It requires `boot.initrd.systemd.enable` (set automatically).

```nix
# hosts/<name>/configuration.nix
{ pkgs, ... }:
{
  aviuos.plymouth = {
    enable       = true;
    theme        = "catppuccin-mocha";
    themePackage = pkgs.catppuccin-plymouth;
    # logo = ./logo.png;   # optional PNG overlay
  };
}
```

| Install   | Recommended theme       | Package                         |
|-----------|-------------------------|---------------------------------|
| Personal  | `catppuccin-mocha`      | `pkgs.catppuccin-plymouth`      |
| Work      | `breeze`                | `pkgs.kdePackages.breeze-plymouth` |
| Friends   | any                     | `pkgs.plymouth-blahaj-theme`    |

Plymouth is not applicable to WSL or netboot hosts (no framebuffer).

---

## Personal Install

Located at `installs/personal/`. Hosts: `alara`, `cw-hq-js`, `nixos`. User: `jim`.

```sh
cd installs/personal
nixos-rebuild switch --flake .#alara --use-remote-sudo
```

---

## Work Install — WSL

Located at `installs/work/`. Host: `wsl-work`.

### Build distributable tarball

```sh
cd installs/work
./build-wsl.sh
# Output: dist/nixos-work-YYYYMMDD.tar.gz
```

### Import on Windows

```powershell
wsl --import NixOS "$env:USERPROFILE\NixOS" .\nixos-work-20251201.tar.gz --version 2
wsl -d NixOS
```

The instance auto-updates from the work flake on a schedule (`aviuos.autoUpdate.branch = "main"`).

---

## Work Install — PXE Netboot

Located at `installs/work/`. Host: `netboot-work`.

The netboot image runs entirely in RAM. After booting, SSH in as root and run `nixos-install` to provision the machine.

### Build netboot artifacts

```sh
cd installs/work
./build-netboot.sh
# Output: dist/netboot/{bzImage,initrd,netboot.ipxe}
```

### TFTP/DHCP server setup

1. Copy `dist/netboot/*` to your TFTP root, e.g. `/srv/tftp/nixos-work/`.
2. Configure your DHCP server:
   ```
   next-server  <TFTP server IP>;
   filename     "nixos-work/netboot.ipxe";
   ```
3. The iPXE script fetches the kernel and initrd over HTTP. Edit `netboot.ipxe` to set the HTTP base URL if TFTP and HTTP are on different addresses.

### Boot flow

```
BIOS/UEFI → DHCP → TFTP (iPXE) → HTTP (kernel + initrd) → boot in RAM → SSH root@<ip>
```

### Add authorised SSH keys before building

```nix
# installs/work/hosts/netboot-work/configuration.nix
{
  users.users.root.openssh.authorizedKeys.keys = [
    "ssh-ed25519 AAAA..."
  ];
}
```

### Install from the netboot environment

```sh
ssh root@<target-ip>
# Partition the disk (parted/gdisk/cryptsetup are included)
parted /dev/sda -- mklabel gpt ...
nixos-install --flake github:your-org/nix-work#myhostname
```

---

## Work Install — Entra ID Users

Defined in `installs/work/entra-users.nix`. Import it from a host configuration and enable the option.

```nix
# hosts/<name>/configuration.nix
{ ... }:
{
  imports = [ ../../entra-users.nix ];

  work.entraUsers = {
    enable        = true;
    domain        = "corp.example.com";
    # realm defaults to uppercased domain
    allowedGroups = [ "linux-users" ];  # empty = all domain users
  };
}
```

### What it does

- Configures `sssd` with an AD provider for user/group resolution and PAM authentication
- Enables `systemd-homed` and creates a per-user **LUKS-encrypted home directory** on first login (using the login password as the LUKS key)
- On first login, a systemd user service bootstraps `~/nix-config/{flake.nix,home.nix}` and runs `home-manager switch` so each user is immediately in a managed environment

### Prerequisites

The machine must be joined to the domain before first user login:

```sh
# Using realmd (recommended)
realm join --user=admin@CORP corp.example.com

# Or manually
adcli join --domain=corp.example.com -U admin
```

Both `adcli` and `realmd` are included in `environment.systemPackages` when `work.entraUsers.enable = true`.

---

## Friends Install

Located at `installs/friends/`. Currently a placeholder — add hosts and users following the same pattern as the personal install.

---

## Adding a New Input to the Base

When a new flake input is needed by all installs (e.g. a new tool):

1. Add it to `flake.nix` inputs.
2. Add it to the pattern match at the top of `lib/mkOutputs.nix`.
3. Pass it via `specialArgs` in `mkHost` if host configs need to reference it.

Individual install flakes require **no changes** — they inherit all base inputs automatically through `lib.mkOutputs`.
