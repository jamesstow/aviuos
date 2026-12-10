{ config, lib, pkgs, aviuosLib, ... }:

# Documents, mail, notes and chat.

aviuosLib.mkFeature { inherit config lib; } {
  name        = "office";
  title       = "Office";
  description = "LibreOffice and Thunderbird, plus notes, ebooks and CAD as extras.";
  order       = 60;

  apps = {
    libreoffice = { desktopFile = "startcenter.desktop";
      title       = "LibreOffice";
      description = "documents, spreadsheets and presentations, with spell checking";
      packages    = with pkgs; [ libreoffice hunspell hunspellDicts.en_GB-ise hunspellDicts.en_US ];
    };
    thunderbird = { desktopFile = "thunderbird.desktop"; title = "Thunderbird"; description = "email and calendar"; config.programs.thunderbird.enable = true; };
    obsidian = { desktopFile = "md.obsidian.Obsidian.desktop"; title = "Obsidian"; description = "notes in Markdown";      default = false; packages = [ pkgs.obsidian ]; };
    foliate  = { desktopFile = "com.github.johnfactotum.Foliate.desktop"; title = "Foliate";  description = "ebook reader";           default = false; packages = [ pkgs.foliate ]; };
    freecad  = { desktopFile = "org.freecad.FreeCAD.desktop"; title = "FreeCAD";  description = "3D CAD modelling";       default = false; packages = [ pkgs.freecad ]; };
  };
}
