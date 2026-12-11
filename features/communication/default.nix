{ config, lib, pkgs, aviuosLib, ... }:

# Chat: WhatsApp as standard, Slack as an extra.

aviuosLib.mkFeature { inherit config lib; } {
  name        = "communication";
  title       = "Communication";
  description = "Chat apps";
  order       = 50;

  apps = {
    slack    = { desktopFile = "slack.desktop"; title = "Slack";    description = "team chat";              default = false; packages = [ pkgs.slack ]; };
    teams    = { desktopFile = "teams-for-linux.desktop"; title = "Microsoft Teams"; description = "Teams, in an unofficial desktop client"; default = false; packages = [ pkgs.teams-for-linux ]; };
    whatsapp = { desktopFile = "com.github.dagmoller.whatsapp-electron.desktop"; title = "WhatsApp"; description = "desktop client";         default = true; packages = [ pkgs.whatsapp-electron ]; };
  };
}
