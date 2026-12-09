{ config, lib, ... }:

# The default aviuos look for Plasma, applied to every home-manager user on
# the host: Stylix's colours and wallpaper (dark by default, see
# modules/system/theme), the icon theme from modules/system/icons, and a
# bottom panel on every screen with the aviuos logo on the launcher.
#
# Used by the live ISO and by freshly installed machines (installs/iso). An
# estate with its own hand-made Plasma config leaves this off: plasma-manager
# panels are a list, so two modules each defining one get two panels.

let
  cfg = config.aviuos.plasmaLook;
in
{
  options.aviuos.plasmaLook = {
    enable = lib.mkEnableOption "the default aviuos Plasma look for every home-manager user";

    launchers = lib.mkOption {
      type        = lib.types.listOf lib.types.str;
      default     = [ "org.kde.dolphin.desktop" "org.kde.konsole.desktop" ];
      description = ''
        .desktop files pinned to the panel's task manager. The desktop's app
        store (modules/system/appstore) is added after these when it is on.
      '';
      example = [ "org.kde.dolphin.desktop" "firefox.desktop" ];
    };
  };

  config = lib.mkIf cfg.enable {
    aviuos.theme.enable  = lib.mkDefault true;
    aviuos.icons.kickoff = lib.mkDefault "aviuos";

    home-manager.sharedModules = [
      ({ aviuos, ... }: lib.mkIf aviuos.windowManager.plasma {
        # Stylix's KDE target writes the colour scheme and the wallpaper. Its
        # Qt target would set a QT_STYLE_OVERRIDE that fights Plasma's own.
        stylix.targets = {
          kde.enable   = true;
          gnome.enable = false;
          qt.enable    = false;
        };

        programs.plasma = {
          enable = true;
          workspace.iconTheme = lib.mkIf (aviuos.icons.themeName != null)
            aviuos.icons.themeName;
          panels = [{
            location = "bottom";
            floating = true;
            screen   = "all";
            widgets = [
              { kickoff.icon = aviuos.icons.kickoff; }
              {
                iconTasks.launchers = map (d: "applications:${d}") (cfg.launchers
                  ++ lib.optional (aviuos.appstore.frontend != null)
                       aviuos.appstore.frontend.desktopFile);
              }
              { name = "org.kde.plasma.marginsseparator"; }
              { name = "org.kde.plasma.systemtray"; }
              { name = "org.kde.plasma.digitalclock"; }
              { name = "org.kde.plasma.showdesktop"; }
            ];
          }];
        };
      })
    ];
  };
}
