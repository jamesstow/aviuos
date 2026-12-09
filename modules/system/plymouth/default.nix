{ config, lib, pkgs, ... }:

let
  cfg = config.aviuos.plymouth;

  # Stylix's Plymouth theme blits the logo at its native pixel size, centred —
  # its theme script only ever reads logo.image.GetWidth() — so the only way to
  # change how big it looks on screen is to scale the file itself.
  logo =
    if cfg.logo == null || cfg.logoScale == 100 then
      cfg.logo
    else
      pkgs.runCommand "plymouth-logo-${toString cfg.logoScale}pct.png"
        { nativeBuildInputs = [ pkgs.imagemagick ]; }
        ''
          magick ${cfg.logo} -resize ${toString cfg.logoScale}% $out
        '';
in
{
  options.aviuos.plymouth = {
    enable = lib.mkEnableOption "themed Plymouth boot splash";

    theme = lib.mkOption {
      type        = lib.types.str;
      default     = "bgrt";
      description = "Plymouth theme name. Must match a theme provided by themePackage. Ignored where Stylix's Plymouth target is enabled.";
    };

    themePackage = lib.mkOption {
      type        = lib.types.nullOr lib.types.package;
      default     = null;
      description = "Package that provides the theme. Null uses Plymouth's built-in themes.";
      example     = "pkgs.catppuccin-plymouth";
    };

    logo = lib.mkOption {
      type        = lib.types.nullOr lib.types.path;
      default     = null;
      description = "Optional PNG logo to overlay on the splash. Useful for corporate branding.";
    };

    logoScale = lib.mkOption {
      type        = lib.types.ints.between 1 100;
      default     = 100;
      description = ''
        Logo size as a percentage of the source image. Plymouth draws the logo
        at its native pixel size, so this is the knob for how big it appears:
        assets/logo.png is 1678x937, which fills a third of a 2560-wide screen
        untouched.
      '';
      example     = 25;
    };
  };

  config = lib.mkIf cfg.enable {
    # Stylix's Plymouth target (on wherever Stylix is) sets its own theme, which
    # wins over this default; hand it our logo so the logo still shows.
    stylix.targets.plymouth = lib.mkIf (cfg.logo != null) {
      logo         = logo;
      logoAnimated = lib.mkDefault false;
    };

    boot.plymouth = {
      enable        = true;
      theme         = lib.mkDefault cfg.theme;
      themePackages = lib.optional (cfg.themePackage != null) cfg.themePackage;
    } // lib.optionalAttrs (cfg.logo != null) {
      logo = logo;
    };

    # Plymouth renders before the root filesystem is mounted, which needs the
    # systemd initrd. There's nothing to enable for it as of 26.11: the
    # scripted initrd was removed, taking boot.initrd.systemd.enable and
    # boot.initrd.verbose with it, so the systemd initrd is the only one left.

    # Keep kernel and systemd messages off the console so they don't draw over
    # (or replace) the splash.
    boot.consoleLogLevel = lib.mkDefault 3;
    boot.kernelParams    = [ "quiet" "udev.log_level=3" "systemd.show_status=auto" ];
  };
}
