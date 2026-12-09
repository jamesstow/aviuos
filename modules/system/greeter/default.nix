{ config, pkgs, lib, ... }:

# The login screen in the aviuos look, with the desktop's wallpaper.
#
# This is how the login screen *looks*, as opposed to
# modules/system/displayManager which is the service that runs it. Split out
# of modules/system/theme.
#
# "breeze-custom" is a copy of Plasma's stock breeze SDDM theme with the
# background swapped for aviuos.greeter.wallpaper — SDDM themes take a
# background path in theme.conf, so repointing it needs a patched copy of the
# theme rather than a config option.

let
  cfg = config.aviuos.greeter;

  # Only SDDM has a themeable greeter here; see modules/system/displayManager.
  sddmActive = config.aviuos.displayManager.backend == "sddm";

  breezeCustom = pkgs.runCommand "sddm-breeze-custom" {} ''
    mkdir -p $out/share/sddm/themes/breeze-custom
    cp -r ${pkgs.kdePackages.plasma-desktop}/share/sddm/themes/breeze/. \
      $out/share/sddm/themes/breeze-custom/
    chmod +w $out/share/sddm/themes/breeze-custom/theme.conf
    sed -i 's|^background=.*|background=${cfg.wallpaper}|' \
      $out/share/sddm/themes/breeze-custom/theme.conf
  '';
in
{
  options.aviuos.greeter = {
    enable = lib.mkEnableOption "login screen theming" // {
      default     = sddmActive;
      defaultText = lib.literalExpression ''config.aviuos.displayManager.backend == "sddm"'';
    };

    theme = lib.mkOption {
      type        = lib.types.str;
      default     = "breeze-custom";
      description = ''
        SDDM theme name. "breeze-custom" is built by this module from Plasma's
        breeze theme with the wallpaper below.

        Any other name must be provided by a package in
        aviuos.greeter.themePackages, or SDDM falls back to its built-in
        default without failing the build.
      '';
      example = "breeze";
    };

    themePackages = lib.mkOption {
      type        = lib.types.listOf lib.types.package;
      default     = [];
      description = ''
        Extra packages providing SDDM themes, for when `theme` names something
        other than breeze-custom.
      '';
      example = lib.literalExpression "[ pkgs.catppuccin-sddm ]";
    };

    wallpaper = lib.mkOption {
      type    = lib.types.package;
      default = pkgs.fetchurl {
        url    = "https://w.wallhaven.cc/full/og/wallhaven-oglrv9.jpg";
        sha256 = "1m4pnpz3m0jfay0j1pr6vr2s0y0x2542l5brggznj9giy5y82z0r";
      };
      description = ''
        Background for the login screen. Only used by the breeze-custom theme
        this module builds; other themes carry their own background.
      '';
    };
  };

  config = lib.mkIf (cfg.enable && sddmActive) {
    environment.systemPackages =
      cfg.themePackages
      ++ lib.optional (cfg.theme == "breeze-custom") breezeCustom;

    services.displayManager.sddm.theme = cfg.theme;
  };
}
