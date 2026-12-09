{ pkgs, ... }:
{
  nixpkgs.config.allowUnfree = true;
  # podman-desktop is pinned to pnpm_10_29_2 due to an electron-builder breaking change in 10.29.3.
  # Tracked: https://github.com/pnpm/pnpm/issues/10601
  # Remove once podman-desktop is updated to use pnpm >= 10.29.3 with a compatible electron-builder.
  # podman-desktop 1.28.2 is built on electron 42, which nixpkgs marks insecure
  # (EOL). Remove once podman-desktop moves to a supported electron.
  # This list isn't merged across modules (a second definition replaces it),
  # so keep every exception here.
  nixpkgs.config.permittedInsecurePackages = [ "pnpm-10.29.2" "electron-42.11.18" ];

  home-manager.backupCommand = "mv \"$1\" \"$1.$(date +%Y%m%d%H%M%S).bak\"";

  programs.zsh.enable    = true;
  programs.nix-ld.enable = true;
}
