{ config, pkgs, lib, ... }:

# Pure theming: colours and polarity, via Stylix.
#
# What *runs* the desktop lives elsewhere, so this module can be enabled on a
# host with no desktop at all (it still themes the console and any GTK/Qt apps):
#   modules/system/windowManager  — which session runs
#   modules/system/displayManager — which login service runs
#   modules/system/greeter        — what the login screen looks like
#   modules/system/icons          — the icon set and icon theme

let
  cfg = config.aviuos.theme;
in
{
  imports = [ ../../../themes/wallpapers ];

  options.aviuos.theme = {
    enable = lib.mkEnableOption "Stylix colour theming";

    colorScheme = lib.mkOption {
      type        = lib.types.str;
      default     = "catppuccin-mocha";
      description = "base16 colour scheme name from the base16-schemes package";
      example     = "dracula";
    };

    polarity = lib.mkOption {
      type        = lib.types.enum [ "dark" "light" "either" ];
      default     = "dark";
      description = "Stylix colour polarity";
    };

    # Not theming, strictly — but they're Plasma session settings applied by the
    # same home-manager module as the rest of the look, so they stay here until
    # there's a power/session module to own them.
    screenLock = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = "Enable KDE screen lock on idle";
    };

    suspendOnIdle = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = "Allow the system to suspend when idle on AC power";
    };
  };

  # These settings reach home-manager via modules/hm-args.nix, which owns the
  # whole `aviuos` specialArg in one definition.
  config = lib.mkIf cfg.enable {
    stylix = {
      enable       = true;
      base16Scheme = "${pkgs.base16-schemes}/share/themes/${cfg.colorScheme}.yaml";
      polarity     = cfg.polarity;

      # Stylix themes fonts and terminal opacity as well as colours, and feeds
      # all of it to every target it enables (ghostty, kitty, GTK, Qt...). Its
      # own defaults are DejaVu Sans Mono at full opacity, so the pieces that
      # need to differ are set once here rather than per program:
      #
      # monospace is a Nerd Font because powerlevel10k's prompt draws glyphs
      # from one; the package is also in modules/system/terminal, and naming it
      # here is what puts the family in front of each themed program.
      fonts = {
        monospace = {
          package = pkgs.meslo-lgs-nf;
          name    = "MesloLGS NF";
        };
        sizes.terminal = 13;
      };

      opacity.terminal = 0.9;
    };
  };
}
