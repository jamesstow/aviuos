{ config, lib, pkgs }:

# The aviuos look as a Plasma global theme, installed system-wide, for every
# user whether or not home-manager knows them (on wizardOs, nobody's
# account is in the config: they sign in with Entra ID).
#
# - /etc/xdg holds the system's defaults (colours, icons, fonts, cursor,
#   screen locking): a user's own setting wins over every one of them, and
#   none is ever written into their files.
# - The global theme (System Settings > Colors & Themes > Global Theme) is
#   the default for new users, and anyone can apply it again to get the
#   standard look back. Its layout, the taskbar on every screen and the
#   wallpaper, is what Plasma sets up for an account that has no desktop
#   yet: the first login. After that it's only applied when the user
#   chooses to, with "Use desktop layout from theme" ticked.

let
  inherit (config.lib.stylix) colors;
  theme = config.aviuos.theme;
  icons = config.aviuos.icons;
  fonts = config.stylix.fonts;
  cursor = config.stylix.cursor;

  id   = "org.aviuos.desktop";
  name = config.aviuos.plasmaLook.themeName;

  # The colour scheme, as Stylix's KDE target makes it for home-manager users.
  slug = lib.concatStrings (lib.filter lib.isString (builtins.split "[^a-zA-Z]" colors.scheme));
  rgb = n: lib.concatMapStringsSep "," (c: colors."${n}-rgb-${c}") [ "r" "g" "b" ];
  base = lib.genAttrs (map (n: "base0${lib.toHexString n}") (lib.range 0 15)) rgb;
  kdecolors = with base; {
    BackgroundNormal = base00; BackgroundAlternate = base01;
    DecorationFocus = base0D;  DecorationHover = base0D;
    ForegroundNormal = base05; ForegroundActive = base05; ForegroundInactive = base05;
    ForegroundLink = base05;   ForegroundVisited = base05;
    ForegroundNegative = base08; ForegroundNeutral = base0D; ForegroundPositive = base0B;
  };
  colorEffect = {
    ColorEffect = 0; ColorAmount = 0; ContrastEffect = 1; ContrastAmount = 0.5;
    IntensityEffect = 0; IntensityAmount = 0;
  };
  colorScheme = lib.generators.toINI { } {
    General = { ColorScheme = slug; Name = colors.scheme; };
    "ColorEffects:Disabled" = colorEffect;
    "ColorEffects:Inactive" = colorEffect;
    "Colors:Window" = kdecolors;
    "Colors:View" = kdecolors;
    "Colors:Button" = kdecolors;
    "Colors:Tooltip" = kdecolors;
    "Colors:Complementary" = kdecolors;
    "Colors:Selection" = kdecolors // (with base; {
      BackgroundNormal = base0D; BackgroundAlternate = base0D;
      ForegroundNormal = base00; ForegroundActive = base00; ForegroundInactive = base00;
      ForegroundLink = base00;   ForegroundVisited = base00;
    });
    WM = with base; {
      activeBlend = base0A; activeBackground = base00; activeForeground = base05;
      inactiveBlend = base03; inactiveBackground = base00; inactiveForeground = base05;
    };
  };

  font = f: size: "${f.name},${toString size},-1,5,50,0,0,0,0,0";
  desktopFont = font fonts.sansSerif fonts.sizes.desktop;

  # The system's defaults, in /etc/xdg.
  kdeglobals = lib.generators.toINI { } {
    KDE = { LookAndFeelPackage = id; widgetStyle = "Breeze"; };
    General = {
      ColorScheme = slug;
      font  = font fonts.sansSerif fonts.sizes.applications;
      fixed = font fonts.monospace fonts.sizes.terminal;
      inherit desktopFont;
      menuFont = desktopFont; taskbarFont = desktopFont; toolBarFont = desktopFont;
      smallestReadableFont = desktopFont;
    };
    UiSettings.ColorScheme = slug;
    WM.activeFont = desktopFont;
  } + lib.optionalString (icons.themeName != null) ''

    [Icons]
    Theme=${icons.themeName}
  '';

  # A wallpaper that stays put when the system changes: the active one, from
  # the system's own share/wallpapers (modules/../themes/wallpapers).
  wallpaper = let w = config.aviuos.wallpapers; in
    "file:///run/current-system/sw/share/wallpapers/${w.active}.${w.available.${w.active}.ext}";

  # The taskbar, as plasma-manager draws it for home-manager users
  # (./default.nix): bottom, floating, on every screen.
  layout = ''
    // ${name}: the taskbar on every screen, and the wallpaper. Plasma runs
    // this for an account with no desktop yet, or when the global theme is
    // applied with its desktop layout.
    desktops().forEach(function (d) {
      d.wallpaperPlugin = "org.kde.image";
      d.currentConfigGroup = ["Wallpaper", "org.kde.image", "General"];
      d.writeConfig("Image", ${builtins.toJSON wallpaper});
    });

    for (var screen = 0; screen < screenCount; screen++) {
      var panel = new Panel();
      panel.height = 44;
      panel.floating = true;
      panel.alignment = "center";
      panel.location = "bottom";
      panel.writeConfig("lastScreen[$i]", screen);

      var kickoff = panel.addWidget("org.kde.plasma.kickoff");
      kickoff.currentConfigGroup = ["General"];
      kickoff.writeConfig("icon", ${builtins.toJSON icons.launcherIcon});

      var tasks = panel.addWidget("org.kde.plasma.icontasks");
      tasks.currentConfigGroup = ["General"];
      tasks.writeConfig("groupingStrategy", 0);
      tasks.writeConfig("launchers", ${builtins.toJSON (map (d: "applications:${d}") config.aviuos.launchers)});

      panel.addWidget("org.kde.plasma.marginsseparator");
      panel.addWidget("org.kde.plasma.systemtray");
      panel.addWidget("org.kde.plasma.digitalclock");
      panel.addWidget("org.kde.plasma.showdesktop");
    }
  '';

  defaults = ''
    [kdeglobals][KDE]
    widgetStyle=Breeze

    [kdeglobals][General]
    ColorScheme=${slug}
  '' + lib.optionalString (icons.themeName != null) ''

    [kdeglobals][Icons]
    Theme=${icons.themeName}
  '' + ''

    [plasmarc][Theme]
    name=default

    [kwinrc][org.kde.kdecoration2]
    library=org.kde.breeze

    [Wallpaper]
    Image=${wallpaper}
  '';

  metadata = builtins.toJSON {
    KPackageStructure = "Plasma/LookAndFeel";
    KPlugin = {
      Id = id;
      Name = name;
      Description = "The ${name} look: dark theme, wallpaper, icons and the taskbar.";
      Authors = [{ Name = name; }];
      License = "MIT";
    };
  };

  package = pkgs.runCommandLocal "aviuos-global-theme" {
    inherit colorScheme defaults metadata layout;
    passAsFile = [ "colorScheme" "defaults" "metadata" "layout" ];
  } ''
    lnf=$out/share/plasma/look-and-feel/${id}
    mkdir -p $lnf/contents/layouts $out/share/color-schemes
    cp $metadataPath $lnf/metadata.json
    cp $defaultsPath $lnf/contents/defaults
    cp $layoutPath   $lnf/contents/layouts/org.kde.plasma.desktop-layout.js
    cp $colorSchemePath $out/share/color-schemes/${slug}.colors
  '';
in
{
  inherit package kdeglobals;

  kcminputrc = lib.optionalString (cursor != null) (lib.generators.toINI { } {
    Mouse = { cursorTheme = cursor.name; cursorSize = toString cursor.size; };
  });
}
