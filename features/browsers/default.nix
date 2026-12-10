{ config, lib, pkgs, aviuosLib, ... }:

# Web browsers. Any number can be installed; Brave Origin is the standard one, on in
# the desktop profile.
#
# One of the installed ones is *the* browser, exported read-only as
# aviuos.browser so the rest of the system can follow it without naming a
# browser: it's the system's default for web links and pages, and the one
# pinned to the taskbar. It's features.browsers.selected, which defaults to
# the first installed in `preference` order; set it to choose another.

let
  cfg = config.aviuos.features.browsers;

  apps = {
    braveOrigin = { desktopFile = "brave-origin.desktop";  title = "Brave Origin";  description = "Brave without the extras (rewards, wallet, AI), blocks ads and trackers"; packages = [ pkgs.brave-origin ]; };
    firefox     = { desktopFile = "firefox.desktop";       title = "Firefox";       description = "Mozilla's browser"; default = false; config.programs.firefox.enable = true; };
    brave       = { desktopFile = "brave-browser.desktop"; title = "Brave";         description = "Brave with Rewards, Wallet and Leo"; default = false; packages = [ pkgs.brave ]; };
    chrome      = { desktopFile = "google-chrome.desktop"; title = "Google Chrome"; description = "Google's browser";  default = false; packages = [ pkgs.google-chrome ]; };
  };

  # Which installed browser wins when none is chosen.
  preference = [ "braveOrigin" "firefox" "brave" "chrome" ];
  installed  = lib.filter (name: cfg.${name}.enable) preference;

  selected = if cfg.selected == null then null else {
    name = cfg.selected;
    inherit (apps.${cfg.selected}) title desktopFile;
  };

  # What a browser is the default for.
  webTypes = [
    "text/html"
    "application/xhtml+xml"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "x-scheme-handler/about"
    "x-scheme-handler/unknown"
  ];
in
{
  imports = [
    (aviuosLib.mkFeature { inherit config lib; } {
      name        = "browsers";
      title       = "Web browsers";
      description = "Brave Origin as standard; Firefox, Brave and Chrome as well if wanted.";
      order       = 10;
      inherit apps;
    })
  ];

  options = {
    aviuos.features.browsers.selected = lib.mkOption {
      type        = lib.types.nullOr (lib.types.enum (lib.attrNames apps));
      default     = if installed == [ ] then null else lib.head installed;
      defaultText = lib.literalMD "the first installed of ${lib.concatStringsSep ", " preference}";
      description = "The browser the system uses (aviuos.browser). Must be one that is installed.";
      example     = "firefox";
    };

    aviuos.browser = lib.mkOption {
      type        = lib.types.nullOr (lib.types.attrsOf lib.types.str);
      default     = selected;
      readOnly    = true;
      description = ''
        The selected browser as { name, title, desktopFile }, or null when
        none is installed. Read-only; set features.browsers.selected.
      '';
    };
  };

  config = lib.mkIf (selected != null) {
    assertions = [{
      assertion = cfg.${cfg.selected}.enable;
      message   = "aviuos.features.browsers.selected is ${cfg.selected}, which isn't installed (features.browsers.${cfg.selected}.enable).";
    }];

    # The default for web pages and links, system-wide; a user's own choice
    # in System Settings still wins.
    xdg.mime.defaultApplications =
      lib.genAttrs webTypes (_: lib.mkDefault selected.desktopFile);

    # Pinned with the browsers' feature order, ahead of the other features.
    aviuos.launchers = lib.mkOrder 1010 [ selected.desktopFile ];
  };
}
