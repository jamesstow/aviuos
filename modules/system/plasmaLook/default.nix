{ config, lib, ... }:

# A dark theme with the aviuos wallpaper and icons, and a taskbar on every
# screen with your everyday apps pinned.
#
# Applied to every home-manager user on the host: Stylix's colours and
# wallpaper (dark by default, see modules/system/theme), the icon theme from
# modules/system/icons, and a bottom panel on every screen with the aviuos
# logo on the launcher and the everyday apps pinned (aviuos.launchers, see
# modules/system/launchers).
#
# Also applies the idle settings from modules/system/theme (screenLock,
# suspendOnIdle). A user who wants their own panel turns this off: panels
# are a list in plasma-manager, so two definitions make two panels.

let
  cfg = config.aviuos.plasmaLook;
in
{
  options.aviuos.plasmaLook = {
    enable = lib.mkEnableOption "aviuos look for Plasma: dark theme, wallpaper, icons and logo";

    restorePanel = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = ''
        Put the aviuos panel back at every login: the launcher logo and the
        pinned apps (aviuos.launchers). Picking a Global Theme in System
        Settings can swap in that theme's own panel, with its pinned apps
        and launcher logo; this undoes it at the next login. The catch: a
        change made to the panel by hand also lasts only until the next
        login, so pin apps with aviuos.launchers, or turn this off.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    aviuos.theme.enable  = lib.mkDefault true;
    aviuos.icons.kickoff = lib.mkDefault "aviuos";
    # assets/logo.png at full size fills a third of a 1440p screen.
    aviuos.plymouth.logoScale = lib.mkDefault 25;

    home-manager.sharedModules = [
      ({ aviuos, ... }: lib.mkIf aviuos.windowManager.plasma {
        # plasma-manager writes the panel only when its config changes;
        # runAlways writes it at every login (see restorePanel).
        programs.plasma.startup.desktopScript."panels".runAlways = cfg.restorePanel;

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
            # One copy of the panel per monitor, so every screen has a clock.
            screen   = "all";
            widgets = [
              { kickoff.icon = aviuos.icons.kickoff; }
              {
                iconTasks = {
                  launchers = map (d: "applications:${d}") aviuos.launchers;
                  # One button per window, not one per app.
                  behavior.grouping.method = "none";
                };
              }
              { name = "org.kde.plasma.marginsseparator"; }
              { name = "org.kde.plasma.systemtray"; }
              { name = "org.kde.plasma.digitalclock"; }
              { name = "org.kde.plasma.showdesktop"; }
            ];
          }];
        };

        xdg.configFile = {
          "kscreenlockerrc".text = ''
            [Daemon]
            Autolock=${lib.boolToString aviuos.theme.screenLock}
            LockGrace=0
            Timeout=0
          '';
          "powermanagementprofilesrc".text = ''
            [AC][Display]
            DimDisplayWhenIdle=false
            TurnOffDisplayIdleTimeoutSec=-1

            [AC][SuspendAndPowerButton]
            AutoSuspendAction=${if aviuos.theme.suspendOnIdle then "1" else "0"}
            AutoSuspendIdleTimeoutSec=0
          '';
        };
      })
    ];
  };
}
