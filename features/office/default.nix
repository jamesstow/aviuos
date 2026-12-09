{ config, lib, pkgs, aviuosLib, ... }:

# Documents, mail, notes and chat.

aviuosLib.mkFeature { inherit config lib; } {
  name        = "office";
  title       = "Office and communication";
  description = "LibreOffice and Thunderbird, plus notes, ebooks, chat and CAD as extras.";
  order       = 50;

  apps = {
    libreoffice = { desktopFile = "startcenter.desktop";
      title       = "LibreOffice";
      description = "documents, spreadsheets and presentations, with spell checking";
      packages    = with pkgs; [ libreoffice hunspell hunspellDicts.en_GB-ise hunspellDicts.en_US ];
    };
    thunderbird = { desktopFile = "thunderbird.desktop"; title = "Thunderbird"; description = "email and calendar"; config.programs.thunderbird.enable = true; };

    obsidian = { desktopFile = "md.obsidian.Obsidian.desktop"; title = "Obsidian"; description = "notes in Markdown";      default = false; packages = [ pkgs.obsidian ]; };
    foliate  = { desktopFile = "com.github.johnfactotum.Foliate.desktop"; title = "Foliate";  description = "ebook reader";           default = false; packages = [ pkgs.foliate ]; };
    slack    = { desktopFile = "slack.desktop"; title = "Slack";    description = "team chat";              default = false; packages = [ pkgs.slack ]; };
    whatsapp = { desktopFile = "com.github.dagmoller.whatsapp-electron.desktop"; title = "WhatsApp"; description = "desktop client";         default = false; packages = [ pkgs.whatsapp-electron ]; };
    freecad  = { desktopFile = "org.freecad.FreeCAD.desktop"; title = "FreeCAD";  description = "3D CAD modelling";       default = false; packages = [ pkgs.freecad ]; };
  };
}
