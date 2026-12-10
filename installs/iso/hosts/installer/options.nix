{ config, lib, ... }:

# What a downstream flake (one built on aviuos, with its own ISO) changes to
# make the installer its own; ./configuration.nix uses these. The defaults
# are aviuos's.

let
  cfg = config.aviuos.installer;

  # The repo root, as copied into the store along with this flake.
  repoRoot = ../../../..;
in
{
  options.aviuos.installer = {
    name = lib.mkOption {
      type        = lib.types.str;
      default     = "aviuos";
      description = "The system's name in the boot menus (\"<name> <version> Installer\") and the live session.";
    };

    fileName = lib.mkOption {
      type        = lib.types.str;
      default     = lib.toLower cfg.name;
      defaultText = lib.literalExpression "lib.toLower name";
      description = "Start of the ISO's file name: <fileName>-<version>-<platform>.iso.";
    };

    defaultBaseRepo = lib.mkOption {
      type        = lib.types.str;
      description = "Flake reference of the base installed machines follow (their nix-base input).";
      example     = "github:jamesstow/aviuos";
    };

    baseSource = lib.mkOption {
      type        = lib.types.path;
      # This repository, without installs/ (so no estate's config ends up on
      # the disc).
      default = builtins.path {
        name   = "aviuos-base";
        path   = repoRoot;
        filter = path: _type:
          let rel = lib.removePrefix (toString repoRoot + "/") (toString path); in
          !(lib.elem rel [ "installs" ".git" ".direnv" ])
          && !(lib.hasPrefix "result" rel)
          && !(lib.hasPrefix ".devenv" rel);
      };
      defaultText = lib.literalMD "this repository, without installs/";
      description = ''
        The base as carried on the ISO: used when defaultBaseRepo can't be
        reached during an install, and kept as /etc/aviuos-base.
      '';
    };

    template = lib.mkOption {
      type        = lib.types.path;
      default     = ../../template;
      defaultText = lib.literalExpression "./installs/iso/template";
      description = ''
        The machine flake copied to /etc/nix-config (its hosts/machine and
        users/user are renamed for the machine).
      '';
    };
  };
}
