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

  # The "aviuos" icon theme: the selected theme (`theme`, Kora by default)
  # with the aviuos launcher logo, and icons it lacks filled in (`aliases`).
  # It inherits everything else from that theme, so it's a thin layer, and
  # it shows in System Settings > Colours & Themes > Icons, so after trying
  # another theme, picking "aviuos" brings the whole setup back.
  #
  # The launcher logo is the standard start-here icon, which every icon
  # theme draws its own way: switching theme changes the logo along with
  # the other icons, and nothing else on the panel.
  launcherNames = [ "start-here-kde" "start-here-kde-plasma" "start-here" ];

  ownTheme = cfg.ownTheme && selectedTheme != null;

  themePkg = let
    base = "${selectedTheme.package}/share/icons/${selectedTheme.name}";
    # Where the chosen kickoff logo lives: this module's icons or nixos-icons.
    logoDirs = "${iconPkg}/share/icons/hicolor ${pkgs.nixos-icons}/share/icons/hicolor";
  in pkgs.runCommand "aviuos-icon-theme" { } (''
    dir=$out/share/icons/aviuos
    mkdir -p "$dir/places/scalable" "$dir/apps/scalable"

    # The launcher logo: the SVG if there is one, else the largest raster.
    logo=$(find -L ${logoDirs} -name ${lib.escapeShellArg cfg.kickoff}'.svg' -print -quit)
    [ -n "$logo" ] || logo=$(find -L ${logoDirs} -name ${lib.escapeShellArg cfg.kickoff}'.*' \
      | sort -V | tail -n1)
    [ -n "$logo" ] || { echo "no icon named ${cfg.kickoff}" >&2; exit 1; }
    for name in ${lib.escapeShellArgs launcherNames}; do
      ln -s "$logo" "$dir/places/scalable/$name.''${logo##*.}"
    done
  '' + lib.concatStrings (lib.mapAttrsToList (alias: target: ''
    # ${alias}: the base theme's own if it has one, else its ${target}.
    if [ -z "$(find -L ${base} -name ${lib.escapeShellArg alias}'.*' -print -quit)" ]; then
      icon=$(find -L ${base} -name ${lib.escapeShellArg target}'.svg' -path '*scalable*' -print -quit)
      [ -n "$icon" ] || icon=$(find -L ${base} -name ${lib.escapeShellArg target}'.*' -print -quit)
      [ -z "$icon" ] || ln -s "$icon" "$dir/apps/scalable/"${lib.escapeShellArg alias}".''${icon##*.}"
    fi
  '') cfg.aliases) + ''
    cat > "$dir/index.theme" <<EOF
    [Icon Theme]
    Name=aviuos
    Comment=${selectedTheme.name} with the aviuos launcher logo
    Inherits=${selectedTheme.name},breeze,hicolor
    Example=start-here-kde
    Directories=places/scalable,apps/scalable

    [places/scalable]
    Context=Places
    Size=64
    MinSize=8
    MaxSize=512
    Type=Scalable

    [apps/scalable]
    Context=Applications
    Size=64
    MinSize=8
    MaxSize=512
    Type=Scalable
    EOF
  '');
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
        name to home-manager, where plasma-manager applies it. With
        `ownTheme` (the default) this is the base of the "aviuos" theme,
        which is what gets applied.

        null leaves the icon theme unmanaged, so whatever Plasma defaults to
        (or whatever you picked in System Settings) is left alone.
      '';
      example = "papirus-dark";
    };

    ownTheme = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = ''
        Install the "aviuos" icon theme and use it: `theme` plus the aviuos
        launcher logo (`kickoff`) and the icons in `aliases`, selectable in
        System Settings to get back to the aviuos look. Off applies `theme`
        directly, with the launcher logo fixed to `kickoff` whatever the
        icon theme.
      '';
    };

    themeName = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = if ownTheme then "aviuos"
                    else if selectedTheme == null then null else selectedTheme.name;
      defaultText = lib.literalMD "\"aviuos\" with `ownTheme`, else the selected theme's real name, e.g. \"Papirus-Dark\"";
      readOnly    = true;
      description = ''
        The icon theme's actual name as the desktop knows it. Read-only;
        this is what gets applied.
      '';
    };

    launcherIcon = lib.mkOption {
      type        = lib.types.str;
      default     = if ownTheme then lib.head launcherNames else cfg.kickoff;
      defaultText = lib.literalMD "start-here-kde with `ownTheme`, else `kickoff`";
      readOnly    = true;
      description = ''
        The icon name the launcher button uses. With `ownTheme` it's the
        standard start-here icon, which the aviuos theme draws as `kickoff`
        and other icon themes draw their own way. Read-only.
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
        Icons the aviuos theme (`ownTheme`) adds where `theme` lacks them:
        name -> the icon of `theme` to draw it with. Skipped where `theme`
        has the name already, so a theme that adds the icon itself wins.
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
      ++ lib.optional ownTheme themePkg;
  };
}
