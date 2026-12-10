{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.terminal;

  # Ghostty's settings for a user who has none yet. Ghostty only reads
  # ~/.config/ghostty/config (no system-wide file), so this is copied there
  # once, at login, when it doesn't exist (aviuos-ghostty-defaults below);
  # after that the file is the user's and nothing touches it again.
  stylix = config.stylix.enable or false;
  colors = config.lib.stylix.colors.withHashtag;
  ghosttyDefaults = pkgs.writeText "ghostty-config" (''
    # Ghostty settings, from aviuos's defaults when this file didn't exist.
    # It's yours now: change anything; updates never touch it. Delete it to
    # get the current defaults again at the next login.

    cursor-style = underline
    cursor-style-blink = true
    clipboard-read = allow
    clipboard-write = allow
    # Selecting text copies it to the system clipboard as well as the
    # middle-click one.
    copy-on-select = both
    # Ghostty's zsh integration garbles the powerlevel10k prompt, which marks
    # its own prompts instead.
    shell-integration = none
    # A paste that can't happen (an out-of-date clipboard) does nothing,
    # rather than typing the key's code at the prompt.
    keybind = ctrl+shift+v=paste_from_clipboard
  '' + lib.optionalString stylix ''

    # The aviuos look (modules/system/theme).
    font-family = ${config.stylix.fonts.monospace.name}
    font-size = ${toString config.stylix.fonts.sizes.terminal}
    background-opacity = ${toString config.stylix.opacity.terminal}
    background = ${colors.base00}
    foreground = ${colors.base05}
    cursor-color = ${colors.base05}
    selection-background = ${colors.base02}
    selection-foreground = ${colors.base05}
    palette = 0=${colors.base00}
    palette = 1=${colors.base08}
    palette = 2=${colors.base0B}
    palette = 3=${colors.base0A}
    palette = 4=${colors.base0D}
    palette = 5=${colors.base0E}
    palette = 6=${colors.base0C}
    palette = 7=${colors.base05}
    palette = 8=${colors.base03}
    palette = 9=${colors.base08}
    palette = 10=${colors.base0B}
    palette = 11=${colors.base0A}
    palette = 12=${colors.base0D}
    palette = 13=${colors.base0E}
    palette = 14=${colors.base0C}
    palette = 15=${colors.base07}
  '');
in
{
  options.aviuos.terminal = {
    enable = lib.mkEnableOption "terminal tools and packages";
  };

  # Neovim comes from modules/system/editor (and plain vim when that's off),
  # tmux from modules/system/tmux, devenv and direnv from modules/system/devenv.
  config = lib.mkIf cfg.enable {
    # See ghosttyDefaults above.
    systemd.user.services.aviuos-ghostty-defaults = {
      description = "Give Ghostty the aviuos settings if the user has none";
      wantedBy    = [ "default.target" ];
      serviceConfig.Type = "oneshot";
      script = ''
        dir="$HOME/.config/ghostty"
        if [ ! -e "$dir/config" ] && [ ! -e "$dir/config.ghostty" ]; then
          mkdir -p "$dir"
          install -m644 ${ghosttyDefaults} "$dir/config"
        fi
      '';
    };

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
