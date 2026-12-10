{ config, pkgs, lib, ... }:

# Per-project development environments: devenv (devenv.sh) describes a
# project's tools and services in its devenv.nix, and direnv loads them
# when you cd into the project (and into Neovim, see modules/system/editor).
#
#   devenv init      in a project: writes devenv.nix, devenv.yaml and .envrc
#   direnv allow     once, to trust that .envrc

let
  cfg = config.aviuos.devenv;
in
{
  options.aviuos.devenv = {
    enable = lib.mkEnableOption "devenv and direnv, for per-project environments";
  };

  config = lib.mkIf cfg.enable {
    # Hooks into bash, zsh and fish, with nix-direnv caching the shells so
    # entering a project is instant after the first time.
    programs.direnv = {
      enable = true;
      settings.global = {
        strict_env    = true;
        hide_env_diff = true;
      };
    };

    environment.systemPackages = [ pkgs.devenv ];

    # devenv's binary cache, so its own tools aren't built from source.
    nix.settings = {
      extra-substituters        = [ "https://devenv.cachix.org" ];
      extra-trusted-public-keys = [ "devenv.cachix.org-1:w1cLUi8dv3hnoSPGAuibQv+f9TZLr6cv/Hm9XgU50cw=" ];
    };
  };
}
