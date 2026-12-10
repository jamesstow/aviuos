{ config, pkgs, lib, ... }:

# The aviuos tmux: prefix C-s, mouse, vim-style panes, a Catppuccin status
# bar along the top (session, command, path, pomodoro | Tailscale, battery,
# clock), and session save/restore. The power section shows the UPS when
# the machine has one (aviuos.ups), else the battery, else nothing.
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
  tmux = "${config.programs.tmux.package}/bin/tmux";

  # The UPS's charge and runtime left, from NUT (modules/system/ups), e.g.
  # "󰚥 UPS 100% 31m": green on mains, yellow charging, red on battery.
  upsStatus = pkgs.writeShellScript "tmux-ups-status" ''
    vars=$(${config.power.ups.package}/bin/upsc ${config.aviuos.ups.name}@localhost 2>/dev/null) || exit 0
    get() { printf '%s\n' "$vars" | ${pkgs.gnused}/bin/sed -n "s/^$1: //p"; }
    charge=$(get battery.charge)
    runtime=$(get battery.runtime)
    status=$(get ups.status)
    [ -n "$charge" ] || exit 0

    colour() { ${tmux} show -gqv "@thm_$1"; }
    case " $status " in
      *" OB "*)   fg=$(colour red);    icon=󰂃 ;;  # on battery
      *" CHRG "*) fg=$(colour yellow); icon=󰂄 ;;  # charging
      *)          fg=$(colour green);  icon=󰚥 ;;  # on mains
    esac

    left=""
    runtime=''${runtime%%.*}
    if [ -n "$runtime" ]; then
      m=$((runtime / 60))
      if [ "$m" -ge 60 ]; then left=" $((m / 60))h$((m % 60))m"; else left=" ''${m}m"; fi
    fi
    printf '#[fg=%s] %s UPS %s%%%s ' "$fg" "$icon" "''${charge%%.*}" "$left"
  '';

  separator = ''set -ga status-right "#[bg=#{@thm_bg},fg=#{@thm_overlay_0}, none]│"'';

  # The power section of the status bar: the UPS when this machine has one,
  # otherwise the battery on machines that have one (checked when tmux
  # starts), otherwise nothing.
  power =
    if config.aviuos.ups.enable then ''
      ${separator}
      set -ga status-right "#(${upsStatus})"
    '' else ''
      if-shell 'ls /sys/class/power_supply/BAT* >/dev/null 2>&1' {
        ${separator}
        set -ga status-right '#{battery_status_bg} #{battery_icon} #{battery_percentage} #{battery_remain} '
      }
    '';

  look = builtins.replaceStrings
    [ "# @power@ (replaced by default.nix: the UPS, else a battery, else nothing)\n" ]
    [ power ]
    (builtins.readFile ./look.conf);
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
        + look;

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
