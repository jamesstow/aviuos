{ config, lib, pkgs, aviuosLib, ... }:

# Documents, mail, notes and chat.

aviuosLib.mkFeature { inherit config lib; } {
  name        = "communication";
  title       = "Communication";
  description = "Chat apps";
  order       = 50;

  apps = {
    slack    = { desktopFile = "slack.desktop"; title = "Slack";    description = "team chat";              default = false; packages = [ pkgs.slack ]; };
    whatsapp = { desktopFile = "com.github.dagmoller.whatsapp-electron.desktop"; title = "WhatsApp"; description = "desktop client";         default = false; packages = [ pkgs.whatsapp-electron ]; };
  };
}
