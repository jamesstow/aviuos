{ config, lib, pkgs, ... }:

# zsh as everyone's shell, ready to use: the powerlevel10k prompt,
# suggestions from history as you type, syntax highlighting, history search
# on the up and down arrows, editor-style keys (ctrl/alt+arrows jump words,
# ctrl+backspace and ctrl+delete delete them, home/end), and the aviuos
# aliases (./aliases.nix: git, kubectl, terraform, eza, ...).
#
# All of it lives in /etc/zshrc, which zsh reads before a user's own
# ~/.zshrc: anything a user sets there (an alias, `unalias`, bindkey, a
# different prompt) wins, and nothing is ever written into their home, so
# an update never overwrites their changes. The prompt's look comes from
# ~/.p10k.zsh when a user has one (run `p10k configure` to make one), and
# from ./p10k.zsh otherwise.

let
  cfg = config.aviuos.zsh;
in
{
  options.aviuos.zsh = {
    enable = lib.mkEnableOption "zsh as the default shell, with the powerlevel10k prompt and aviuos defaults";
  };

  config = lib.mkIf cfg.enable {
    # Above NixOS's own default (bash), below anything a host or user sets.
    users.defaultUserShell = lib.mkOverride 900 pkgs.zsh;

    environment.etc."zsh/p10k.zsh".source = ./p10k.zsh;
    environment.systemPackages = [ pkgs.zsh-powerlevel10k ];

    programs.zsh = {
      enable = true;
      histSize = lib.mkDefault 10000;
      autosuggestions.enable     = lib.mkDefault true;
      syntaxHighlighting.enable  = lib.mkDefault true;

      # Above NixOS's own defaults (ls, ll, ...), below anything a host sets.
      shellAliases = lib.mapAttrs (_: lib.mkOverride 900) (import ./aliases.nix);

      # zsh's first-run wizard appears for anyone without a ~/.zshrc; the
      # defaults here make it unnecessary.
      shellInit = ''
        zsh-newuser-install() { :; }
      '';

      interactiveShellInit = ''
        # zsh picks the vi keymap when $EDITOR mentions vi (nvim does), where
        # an escape-prefixed key like ctrl+left switches to command mode and
        # the rest of it is eaten. Say emacs instead of letting $EDITOR decide.
        bindkey -e

        # Words are runs of letters and digits, as in bash and most editors,
        # so a word jump stops at / - . rather than skipping a whole path.
        autoload -Uz select-word-style && select-word-style bash

        # Which bytes a key sends depends on the terminal and on whether its
        # cursor keys are in application mode, so both spellings are bound.
        bindkey '^[[1;5D' backward-word      # ctrl+left
        bindkey '^[[1;5C' forward-word       # ctrl+right
        bindkey '^[[1;3D' backward-word      # alt+left
        bindkey '^[[1;3C' forward-word       # alt+right
        bindkey '^[[5D'   backward-word      # ... as older xterms send it
        bindkey '^[[5C'   forward-word
        bindkey '^[Od'    backward-word
        bindkey '^[Oc'    forward-word
        bindkey '^[[H'    beginning-of-line  # home
        bindkey '^[[F'    end-of-line        # end
        bindkey '^[OH'    beginning-of-line  # ... in application cursor mode
        bindkey '^[OF'    end-of-line
        bindkey '^[[1~'   beginning-of-line  # ... on the linux console
        bindkey '^[[4~'   end-of-line
        bindkey '^[[7~'   beginning-of-line  # ... on urxvt
        bindkey '^[[8~'   end-of-line
        bindkey '^[[3~'   delete-char        # delete
        bindkey '^[[3;5~' kill-word          # ctrl+delete
        bindkey '^[^?'    backward-kill-word # alt+backspace
        # Ghostty, kitty and VS Code send ^H for ctrl+backspace.
        bindkey '^H'      backward-kill-word

        # Up and down search history for what's typed so far.
        source ${pkgs.zsh-history-substring-search}/share/zsh-history-substring-search/zsh-history-substring-search.zsh
        bindkey '^[[A' history-substring-search-up
        bindkey '^[[B' history-substring-search-down
        bindkey '^[OA' history-substring-search-up
        bindkey '^[OB' history-substring-search-down
      '';

      promptInit = ''
        source ${pkgs.zsh-powerlevel10k}/share/zsh-powerlevel10k/powerlevel10k.zsh-theme
        if [[ -f ~/.p10k.zsh ]]; then source ~/.p10k.zsh; else source /etc/zsh/p10k.zsh; fi
      '';
    };
  };
}
