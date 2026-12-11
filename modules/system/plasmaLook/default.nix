{ config, lib, pkgs, ... }:

# A dark theme with the aviuos wallpaper and icons, and a taskbar on every
# screen with your everyday apps pinned.
#
# Applied to every home-manager user on the host: Stylix's colours and
# wallpaper (dark by default, see modules/system/theme), the icon theme from
# modules/system/icons, and a bottom panel on every screen with the aviuos
# logo on the launcher and the everyday apps pinned (aviuos.launchers, see
# modules/system/launchers).
#
# For every user, home-manager or not, the same look is also installed
# system-wide as a Plasma global theme (./global-theme.nix): the system's
# defaults, and what a new account's desktop starts as.
#
# Also applies the idle settings from modules/system/theme (screenLock,
# suspendOnIdle). A user who wants their own panel turns this off: panels
# are a list in plasma-manager, so two definitions make two panels.

let
  cfg = config.aviuos.plasmaLook;

  plasma = config.aviuos.windowManager.session == "plasma6";
  globalTheme = import ./global-theme.nix { inherit config lib pkgs; };

  idleSettings = {
    kscreenlockerrc = ''
      [Daemon]
      Autolock=${lib.boolToString config.aviuos.theme.screenLock}
      LockGrace=0
      Timeout=0
    '';
    powermanagementprofilesrc = ''
      [AC][Display]
      DimDisplayWhenIdle=false
      TurnOffDisplayIdleTimeoutSec=-1

      [AC][SuspendAndPowerButton]
      AutoSuspendAction=${if config.aviuos.theme.suspendOnIdle then "1" else "0"}
      AutoSuspendIdleTimeoutSec=0
    '';
  };
in
{
  options.aviuos.plasmaLook = {
    enable = lib.mkEnableOption "aviuos look for Plasma: dark theme, wallpaper, icons and logo";

    themeName = lib.mkOption {
      type        = lib.types.str;
      default     = "aviuos";
      description = "The global theme's name in System Settings.";
    };
  };

  config = lib.mkIf cfg.enable {
    aviuos.theme.enable  = lib.mkDefault true;
    aviuos.icons.kickoff = lib.mkDefault "aviuos";
    # assets/logo.png at full size fills a third of a 1440p screen.
    aviuos.plymouth.logoScale = lib.mkDefault 25;

    # The system-wide look, for every user (./global-theme.nix).
    environment.systemPackages = lib.mkIf plasma [ globalTheme.package ];
    environment.etc = lib.mkIf plasma ({
      "xdg/kdeglobals".text            = globalTheme.kdeglobals;
      "xdg/kscreenlockerrc".text       = idleSettings.kscreenlockerrc;
      "xdg/powermanagementprofilesrc".text = idleSettings.powermanagementprofilesrc;
    } // lib.optionalAttrs (globalTheme.kcminputrc != "") {
      "xdg/kcminputrc".text = globalTheme.kcminputrc;
    });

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
            # One copy of the panel per monitor, so every screen has a clock.
            screen   = "all";
            widgets = [
              { kickoff.icon = aviuos.icons.launcherIcon; }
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
