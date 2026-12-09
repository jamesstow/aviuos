{ config, lib, pkgs, ... }:

# Which desktop session / window manager runs. Split out of modules/system/theme
# so "what runs my desktop" is separate from "what colour it is".
#
# Only the KDE path is implemented, because it's the only one any host runs.
# The enum exists so adding gnome/hyprland later is a localised change rather
# than a restructure — add a member and a branch in config below.

let
  cfg = config.aviuos.windowManager;
in
{
  options.aviuos.windowManager = {
    session = lib.mkOption {
      type        = lib.types.enum [ "plasma6" "none" ];
      default     = "none";
      description = ''
        Desktop session to install. "none" installs no session at all, which is
        what headless hosts (netboot images, WSL) want.

        Only "plasma6" is implemented and tested.
      '';
      example = "plasma6";
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.session == "plasma6") {
      services.desktopManager.plasma6.enable = true;

      # Ghostty instead of Konsole. Plasma opens "the terminal" (Dolphin's
      # Open Terminal, Ctrl+Alt+T, ...) from TerminalApplication/Service in
      # kdeglobals; this sets the system-wide default, which a user's own
      # choice in System Settings still overrides. Other desktops' apps go
      # through xdg-terminal-exec, pointed at Ghostty too.
      #
      # Also left out of Plasma's default apps:
      #   elisa        music player (Spotify/VLC are in features/media)
      #   khelpcenter  offline KDE manuals
      #   krdp         RDP server into the desktop session (Remmina, the
      #                client, is in features/development)
      #   qrca         webcam QR-code scanner
      # and the KDE PIM suite (KMail, Kontact, Merkuro, and Akonadi, the
      # background database behind them), which Plasma turns on by default
      # and Thunderbird covers (features/office).
      environment.plasma6.excludePackages = with pkgs.kdePackages; [
        konsole
        elisa
        khelpcenter
        krdp
        qrca
      ];
      # Stronger than Plasma's own mkDefault true, weaker than a host setting it.
      programs.kde-pim.enable = lib.mkOverride 900 false;
      environment.systemPackages = [ pkgs.ghostty ];
      # First on the taskbar, ahead of the features' apps.
      aviuos.launchers = lib.mkBefore [
        "org.kde.dolphin.desktop"
        "com.mitchellh.ghostty.desktop"
      ];
      environment.etc."xdg/kdeglobals".text = ''
        [General]
        TerminalApplication=ghostty
        TerminalService=com.mitchellh.ghostty.desktop
      '';
      xdg.terminal-exec = {
        enable   = true;
        settings.default = [ "com.mitchellh.ghostty.desktop" ];
      };
    })
  ];
}
