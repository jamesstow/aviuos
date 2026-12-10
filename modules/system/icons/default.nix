{ config, pkgs, lib, ... }:

# Desktop application icons. Split out of modules/system/theme so the icon set
# can be driven independently of the Plasma/Stylix theming, while still
# following it by default.
#
# Shaped like themes/wallpapers: a named set of assets, all installed, with an
# option naming the one to use for the Plasma kickoff button.

let
  cfg = config.aviuos.icons;

  # Static files shipped with the flake, discovered by modules/assets.nix.
  assets = config.aviuos.assets;

  # Pinned so the SVGs can't change under us. Bump the rev and the hashes
  # together.
  artworkRev = "a1dc097cbb3407233ed731eef3d4daa3b7e2d121";

  fetchArtwork = name: sha256: pkgs.fetchurl {
    url = "https://raw.githubusercontent.com/NixOS/nixos-artwork/${artworkRev}/logo/${name}.svg";
    inherit sha256;
  };

  # name -> { src; ext; }. SVGs land in hicolor/scalable, rasters are scaled to
  # a square standard size and land in hicolor/<size>x<size>.
  icons = {
    aviuos = {
      src = assets.logo-small.path;
      ext = assets.logo-small.ext;
    };
    nix-snowflake-rainbow = {
      src = fetchArtwork "nix-snowflake-rainbow" "1dj5xjn3fs554i1b94ds70g0xph1a0v9xdymq92rh0wj4j18kiw0";
      ext = "svg";
    };
    nix-snowflake-colours = {
      src = fetchArtwork "nix-snowflake-colours" "1cifj774r4z4m856fva1mamnpnhsjl44kw3asklrc57824f5lyz3";
      ext = "svg";
    };
    nix-snowflake-white = {
      src = fetchArtwork "nix-snowflake-white" "01hhqanih2d07c8f5spjnw6b8yyfc27jbdb9yy5l0zgl3kh7vyr7";
      ext = "svg";
    };
  };

  names = lib.attrNames icons;

  # Selectable icon *themes* — the full icon set the desktop draws from, as
  # opposed to the individual `icons` above which this module installs itself.
  #
  # Presets rather than a free package+name pair, because the theme name is not
  # the package name and the casing is load-bearing ("Papirus-Dark", not
  # "papirus-dark"). Pairing them here means they can't be mismatched.
  #
  # `name` is the *directory* under share/icons/ in the package, which is what
  # Plasma looks up — not the display name from index.theme's Name= field. The
  # two differ for kora: the directory is "kora", the display name "Kora", and
  # asking for "Kora" gets "Icon theme not found" and a desktop with no icons.
  themes = {
    breeze         = { package = pkgs.kdePackages.breeze-icons; name = "breeze"; };
    breeze-dark    = { package = pkgs.kdePackages.breeze-icons; name = "breeze-dark"; };
    kora           = { package = pkgs.kora-icon-theme;          name = "kora"; };
    papirus        = { package = pkgs.papirus-icon-theme;       name = "Papirus"; };
    papirus-dark   = { package = pkgs.papirus-icon-theme;       name = "Papirus-Dark"; };
    papirus-light  = { package = pkgs.papirus-icon-theme;       name = "Papirus-Light"; };
    tela           = { package = pkgs.tela-icon-theme;          name = "Tela"; };
    tela-dark      = { package = pkgs.tela-icon-theme;          name = "Tela-dark"; };
    tela-nord-dark = { package = pkgs.tela-icon-theme;          name = "Tela-nord-dark"; };
    adwaita        = { package = pkgs.adwaita-icon-theme;       name = "Adwaita"; };
  };

  selectedTheme = if cfg.theme == null then null else themes.${cfg.theme};

  # Raster icons get this square size; the source is fitted inside it on a
  # transparent canvas, so a non-square logo isn't stretched.
  rasterSize = 512;

  iconPkg = pkgs.runCommand "aviuos-icons"
    { nativeBuildInputs = [ pkgs.imagemagick ]; }
    (''
      scalable=$out/share/icons/hicolor/scalable/apps
      raster=$out/share/icons/hicolor/${toString rasterSize}x${toString rasterSize}/apps
      mkdir -p "$scalable" "$raster"
    '' + lib.concatStrings (lib.mapAttrsToList (name: icon:
      if icon.ext == "svg" then ''
        cp ${icon.src} "$scalable/${name}.svg"
      '' else ''
        magick ${icon.src} \
          -resize ${toString rasterSize}x${toString rasterSize} \
          -background none -gravity center \
          -extent ${toString rasterSize}x${toString rasterSize} \
          "$raster/${name}.${icon.ext}"
      '') icons));

  # cfg.aliases for the selected theme: next to every file of the target
  # icon (each size and variant), a link under the alias name, in the same
  # directory of the same theme. The system profile merges it into the
  # theme's own directories.
  aliasPkg = let theme = "${selectedTheme.package}/share/icons/${selectedTheme.name}"; in
    pkgs.runCommand "aviuos-icon-aliases" { } (''
      mkdir -p $out
    '' + lib.concatStrings (lib.mapAttrsToList (alias: target: ''
      if [ -z "$(find -L ${theme} -name ${lib.escapeShellArg alias}'.*' -print -quit)" ]; then
        find -L ${theme} -name ${lib.escapeShellArg target}'.*' | while read -r f; do
          rel=''${f#${theme}/}
          dir=$out/share/icons/${selectedTheme.name}/$(dirname "$rel")
          mkdir -p "$dir"
          ln -s "$f" "$dir/"${lib.escapeShellArg alias}".''${f##*.}"
        done
      fi
    '') cfg.aliases));
in
{
  options.aviuos.icons = {
    # Follows the desktop by default — there's nothing to put icons on without
    # it — but can be enabled or disabled on its own.
    enable = lib.mkEnableOption "desktop application icons" // {
      default     = config.aviuos.windowManager.session != "none";
      defaultText = lib.literalExpression ''config.aviuos.windowManager.session != "none"'';
    };

    theme = lib.mkOption {
      type        = lib.types.nullOr (lib.types.enum (lib.attrNames themes));
      default     = "kora";
      description = ''
        Icon theme for the desktop. Installs the package and hands the theme
        name to home-manager, where plasma-manager applies it.

        null leaves the icon theme unmanaged, so whatever Plasma defaults to
        (or whatever you picked in System Settings) is left alone.
      '';
      example = "papirus-dark";
    };

    themeName = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = if selectedTheme == null then null else selectedTheme.name;
      defaultText = lib.literalExpression "the selected theme's real name, e.g. \"Papirus-Dark\"";
      readOnly    = true;
      description = ''
        The icon theme's actual name as the desktop knows it, resolved from
        `theme`. Read-only; this is what gets applied.
      '';
    };

    kickoff = lib.mkOption {
      # Kept a str rather than an enum, because the valid set has to include
      # names from other packages (see extraNames) and deriving an option's
      # *type* from config risks infinite recursion. The assertion in config
      # below does the checking instead — these are *icon* names, which are not
      # the assets/ filenames they come from (assets.logo-small is installed as
      # the icon "aviuos"), and a bad name makes Plasma draw nothing at all.
      type        = lib.types.str;
      default     = "nix-snowflake-rainbow";
      description = ''
        Icon name for the Plasma kickoff (application launcher) button, exposed
        to home-manager as aviuos.icons.kickoff.

        One of: ${lib.concatStringsSep ", " names} (installed by this module),
        or nix-snowflake / nix-snowflake-white from pkgs.nixos-icons.
      '';
      example = "aviuos";
    };

    extraNames = lib.mkOption {
      type        = lib.types.listOf lib.types.str;
      # Provided by pkgs.nixos-icons, which this module installs alongside its
      # own set, so they're always valid choices.
      default     = [ "nix-snowflake" "nix-snowflake-white" ];
      description = ''
        Additional icon names accepted by kickoff, for icons installed by
        packages other than this module. Nothing verifies these exist — adding
        a name here only widens what kickoff will accept.
      '';
      example = [ "start-here-kde" ];
    };

    names = lib.mkOption {
      type        = lib.types.listOf lib.types.str;
      default     = names;
      readOnly    = true;
      description = "Icon names this module installs. Read-only, for reference.";
    };

    aliases = lib.mkOption {
      type        = lib.types.attrsOf lib.types.str;
      default     = {
        # Brave Origin's launcher asks for "brave-origin", which icon themes
        # don't have yet, so it fell back to Brave's own orange logo.
        brave-origin = "brave-browser";
      };
      description = ''
        Icon names the selected theme lacks, drawn with one it has: name ->
        the theme's icon to use. Only applied where the theme has the target
        and not the name already, so a theme that adds the icon itself wins.
      '';
      example = { "com.example.App" = "example"; };
    };
  };

  config = lib.mkIf cfg.enable {
    # Catches the mistake this option invites: reaching for the assets/
    # filename (logo-small) instead of the icon name (aviuos). Without this,
    # a wrong name is accepted and Plasma just renders a blank button.
    assertions = [{
      assertion = lib.elem cfg.kickoff (lib.unique (cfg.names ++ cfg.extraNames));
      message = ''
        aviuos.icons.kickoff is "${cfg.kickoff}", which is not an installed icon.

        Valid names: ${lib.concatStringsSep ", " (lib.unique (cfg.names ++ cfg.extraNames))}

        Note these are icon names, not the filenames in assets/ — the asset
        "logo-small" is installed as the icon "aviuos". If the icon comes from
        another package, add its name to aviuos.icons.extraNames.
      '';
    }];

    # The theme package has to be installed system-wide for the desktop to
    # find it; plasma-manager only writes the *name*.
    environment.systemPackages = [ pkgs.nixos-icons iconPkg ]
      ++ lib.optional (selectedTheme != null) selectedTheme.package
      ++ lib.optional (selectedTheme != null && cfg.aliases != { }) aliasPkg;
  };
}
