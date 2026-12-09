_inputs:

# Builds a feature module: a named set of apps that can be switched on as a
# whole or one by one. Used by every features/<name>/default.nix:
#
#   { config, lib, pkgs, aviuosLib, ... }:
#   aviuosLib.mkFeature { inherit config lib; } {
#     name        = "gaming";
#     title       = "Gaming";
#     description = "Steam, Discord and OBS, for playing and streaming.";
#     apps = {
#       steam   = { title = "Steam"; description = "..."; config = { programs.steam.enable = true; }; };
#       discord = { title = "Discord"; packages = [ pkgs.discord ]; };
#       lutris  = { title = "Lutris"; packages = [ pkgs.lutris ]; default = false; };
#     };
#   }
#
# which gives the options
#
#   aviuos.features.gaming.enable          the standard set: every app whose
#                                          `default` is true (the default)
#   aviuos.features.gaming.<app>.enable    one app; defaults to on when the
#                                          feature is on and the app is in the
#                                          standard set, so extras are opt-in
#
# Turning one standard app off is done by leaving the feature off and
# switching the wanted apps on one by one, rather than enable = true plus
# <app>.enable = false: the feature flag promises "the whole standard set",
# including apps added to it later, which a machine that opted out of part
# of the set shouldn't be handed. The installer's Features page writes it
# that way.
#
# An app is { title; description ? ""; default ? true; packages ? [ ];
# config ? { }; desktopFile ? null; pin ? false; }. `config` is ordinary
# NixOS config, applied only when the app is on. An app with pin = true and
# a desktopFile (e.g. "steam.desktop") is added to aviuos.launchers when it
# is on, which pins it to the taskbar (modules/system/launchers); features
# with a lower `order` come first. Pins are kept to the everyday few.
#
# The feature's title, description and apps are also exposed read-only as
# aviuos.features.<name>._info, which the installer builds its page from.

{ config, lib }:
{ name, title, description, apps, order ? 50 }:

let
  cfg = config.aviuos.features.${name};

  appDefault = app: app.default or true;

  reserved = lib.intersectLists [ "enable" "_info" ] (lib.attrNames apps);
in
assert lib.assertMsg (reserved == [ ])
  "features/${name}: an app can't be called ${lib.concatStringsSep " or " reserved}";
{
  options.aviuos.features.${name} = {
    enable = lib.mkEnableOption "${title}: ${description}";

    _info = lib.mkOption {
      internal    = true;
      readOnly    = true;
      description = "What the installer shows for this feature.";
      default = {
        inherit title description order;
        apps = lib.mapAttrs (_: app: {
          inherit (app) title;
          description = app.description or "";
          default     = appDefault app;
        }) apps;
      };
    };
  } // lib.mapAttrs (id: app: {
    enable = lib.mkOption {
      type        = lib.types.bool;
      default     = cfg.enable && appDefault app;
      defaultText = lib.literalExpression (if appDefault app
        then "config.aviuos.features.${name}.enable"
        else "false");
      description = app.title + lib.optionalString ((app.description or "") != "")
        ": ${app.description}";
    };
  }) apps;

  config = lib.mkMerge (lib.mapAttrsToList (id: app:
    lib.mkIf cfg.${id}.enable (lib.mkMerge [
      (app.config or { })
      { environment.systemPackages = app.packages or [ ]; }
      (lib.mkIf ((app.pin or false) && (app.desktopFile or null) != null) {
        aviuos.launchers = lib.mkOrder (1000 + order) [ app.desktopFile ];
      })
    ])) apps);
}
