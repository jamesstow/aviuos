{ config, lib, ... }:

let
  cfg = config.aviuos.locale;

  presetDir = ./presets;

  # Every presets/<name>.nix becomes a selectable preset. Same auto-discovery
  # idea as lib/loadModules.nix, but over files rather than directories.
  presets = lib.mapAttrs'
    (file: _: lib.nameValuePair
      (lib.removeSuffix ".nix" file)
      (import (presetDir + "/${file}")))
    (lib.filterAttrs
      (name: type: type == "regular" && lib.hasSuffix ".nix" name)
      (builtins.readDir presetDir));

  # Not circular: aviuos.locale.preset's own default is a plain string, so
  # resolving it doesn't read any of the options that depend on it.
  preset = presets.${cfg.preset};
in
{
  options.aviuos.locale = {
    enable = lib.mkEnableOption "locale and timezone settings";

    preset = lib.mkOption {
      type        = lib.types.enum (lib.attrNames presets);
      default     = "en-gb";
      description = ''
        Named preset from modules/system/locale/presets, used as the default
        for every option below. Set any of them explicitly to override just
        that field.
      '';
    };

    timezone = lib.mkOption {
      type = lib.types.str;
      default = preset.timezone;
      defaultText = lib.literalExpression "the selected preset's timezone";
      description = "System timezone";
      example = "America/New_York";
    };

    defaultLocale = lib.mkOption {
      type = lib.types.str;
      default = preset.defaultLocale;
      defaultText = lib.literalExpression "the selected preset's defaultLocale";
      description = "Default system locale";
    };

    keyboardLayout = lib.mkOption {
      type = lib.types.str;
      default = preset.keyboardLayout;
      defaultText = lib.literalExpression "the selected preset's keyboardLayout";
      description = "X11 keyboard layout";
      example = "us";
    };

    keyboardVariant = lib.mkOption {
      type = lib.types.str;
      default = preset.keyboardVariant;
      defaultText = lib.literalExpression "the selected preset's keyboardVariant";
      description = "X11 keyboard variant; empty for the layout's default.";
      example = "dvorak";
    };

    consoleKeyMap = lib.mkOption {
      type = lib.types.str;
      default = preset.consoleKeyMap;
      defaultText = lib.literalExpression "the selected preset's consoleKeyMap";
      description = "Console keymap";
      example = "us";
    };
  };

  config = lib.mkIf cfg.enable {
    time.timeZone = cfg.timezone;

    i18n.defaultLocale = cfg.defaultLocale;
    i18n.extraLocaleSettings = {
      LC_ADDRESS        = cfg.defaultLocale;
      LC_IDENTIFICATION = cfg.defaultLocale;
      LC_MEASUREMENT    = cfg.defaultLocale;
      LC_MONETARY       = cfg.defaultLocale;
      LC_NAME           = cfg.defaultLocale;
      LC_NUMERIC        = cfg.defaultLocale;
      LC_PAPER          = cfg.defaultLocale;
      LC_TELEPHONE      = cfg.defaultLocale;
      LC_TIME           = cfg.defaultLocale;
    };

    services.xserver.xkb = {
      layout  = cfg.keyboardLayout;
      variant = cfg.keyboardVariant;
    };

    console.keyMap = cfg.consoleKeyMap;
  };
}
