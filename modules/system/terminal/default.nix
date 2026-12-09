{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.terminal;
in
{
  options.aviuos.terminal = {
    enable = lib.mkEnableOption "terminal tools and packages";
  };

  config = lib.mkIf cfg.enable {
    programs.direnv = {
      enable = true;
      settings = {
        strict_env = true;
        hide_env_diff = true;
      };
    };

    environment.systemPackages = with pkgs; [
      atuin
      bat
      btop
      curl
      devenv
      direnv
      eza
      file
      ghostty
      htop
      imv
      jq
      kitty
      fastfetch
      neovim
      vim
      wget
      yazi
      yq-go
      zip
      zoxide
      zsh
      tree
      unzip
      playerctl
      ripgrep
      pass
      bzip2
      git
      stow
      tmux
      meslo-lgs-nf                 # the Nerd Font the powerlevel10k prompt draws with
    ];
  };
}
