{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.terminal;
in
{
  options.aviuos.terminal = {
    enable = lib.mkEnableOption "terminal tools and packages";
  };

  # Neovim comes from modules/system/editor (and plain vim when that's off),
  # tmux from modules/system/tmux, devenv and direnv from modules/system/devenv.
  config = lib.mkIf cfg.enable {
    environment.systemPackages = lib.optional (!config.aviuos.editor.enable) pkgs.vim ++ (with pkgs; [
      atuin
      bat
      btop
      curl
      eza
      file
      ghostty
      htop
      imv
      jq
      kitty
      fastfetch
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
      meslo-lgs-nf                 # the Nerd Font the powerlevel10k prompt draws with
    ]);
  };
}
