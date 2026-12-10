{ config, pkgs, lib, ... }:

# The aviuos tmux: prefix C-s, mouse, vim-style panes, a Catppuccin status
# bar along the top (session, command, path, pomodoro | Tailscale, battery,
# clock), and session save/restore.
#
# It's /etc/tmux.conf, which tmux reads before a user's own
# ~/.config/tmux/tmux.conf or ~/.tmux.conf. So a user's tweaks layer on top
# and are never overwritten by an update; there's nothing in their home.
#
# The plugins are Nix packages rather than TPM clones: the ones nixpkgs has
# come from pkgs.tmuxPlugins, the rest are built in ./plugins.nix.

let
  cfg = config.aviuos.tmux;
  extra = import ./plugins.nix { inherit pkgs lib; };
in
{
  options.aviuos.tmux = {
    enable = lib.mkEnableOption "tmux with the aviuos config and plugins";
  };

  config = lib.mkIf cfg.enable {
    programs.tmux = {
      enable = true;

      # Everything before the plugins, the order TPM gave it (`run tpm` at
      # the end): several plugins fill in placeholders in the status bar as
      # they load, so it must already be set.
      extraConfigBeforePlugins = builtins.readFile ./settings.conf
        # The login shell is used otherwise; zsh when the system has it set
        # up (/usr/bin/zsh doesn't exist on NixOS).
        + lib.optionalString config.programs.zsh.enable ''
          set-option -g default-shell /run/current-system/sw/bin/zsh
        ''
        + builtins.readFile ./look.conf;

      # Catppuccin first: the others draw with its colours.
      plugins = (with pkgs.tmuxPlugins; [
        catppuccin
        online-status
        vim-tmux-navigator  # ctrl+h/j/k/l moves between tmux and Neovim panes
        battery
        resurrect
      ]) ++ (with extra; [
        tailscale
        power-zoom
        pomodoro-plus
        autoreload
        cowboy
        menus
        mighty-scroll
        named-snapshot
      ]);

      # -F expands the colours when it's set, so this one needs Catppuccin
      # loaded first.
      extraConfig = ''
        set -gF window-status-separator "#[bg=#{@thm_bg},fg=#{@thm_overlay_0}]│"
      '';
    };
  };
}
