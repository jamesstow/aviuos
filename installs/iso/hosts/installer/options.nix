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

    fixedUser = lib.mkOption {
      type = lib.types.nullOr (lib.types.submodule {
        options = {
          login    = lib.mkOption { type = lib.types.str; description = "Its login name."; };
          fullName = lib.mkOption { type = lib.types.str; description = "Its full name."; };
        };
      });
      default     = null;
      description = ''
        Create just this one account: the Users page shows its name and
        login, fixed, and asks only for its password (and the computer's
        name); no GitHub account is asked for. Null asks who the user is.
      '';
      example = { login = "admin"; fullName = "Administrator"; };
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

    roles = lib.mkOption {
      type = lib.types.attrsOf (lib.types.submodule {
        options = {
          title       = lib.mkOption { type = lib.types.str; description = "As shown in the installer."; };
          description = lib.mkOption { type = lib.types.str; default = ""; description = "A line about it."; };
          order       = lib.mkOption { type = lib.types.int; default = 50; description = "Position in the list."; };
        };
      });
      default     = { };
      description = ''
        Roles to offer, by the value they set aviuos.role to. When there are
        any, the installer asks which one before the Features page, which
        then starts from that role's defaults (the template evaluated with
        it); the choice is recorded in the machine's features.nix.
      '';
      example = { developer = { title = "Developer"; description = "Writes software"; }; };
    };

    usersPage = {
      askPassword = lib.mkOption {
        type        = lib.types.bool;
        default     = true;
        description = ''
          Whether the Users page asks for the user's password. A flake that
          sets it another way (with usersPage.qml and an extraJobs job)
          turns this off; its QML must then give Calamares a password
          (config.setUserPassword / setUserPasswordSecondary) for the page
          to be complete.
        '';
      };
      qml = {
        page = lib.mkOption {
          type        = lib.types.lines;
          default     = "";
          description = "QML added to the Users page itself (id: page): properties, functions, timers.";
        };
        form = lib.mkOption {
          type        = lib.types.lines;
          default     = "";
          description = "QML items added at the top of the Users page's form.";
        };
      };
    };

    extraJobs = lib.mkOption {
      type = lib.types.listOf (lib.types.submodule {
        options = {
          name = lib.mkOption { type = lib.types.str; description = "The Calamares module name (as in its module.desc)."; };
          src  = lib.mkOption { type = lib.types.path; description = "A directory with the job's module.desc and script."; };
        };
      });
      default     = [ ];
      description = ''
        Calamares job modules of a flake built on aviuos, run in order after
        the users job (the account exists by then) and before unmounting
        the new system.
      '';
    };

    templateUser = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = "user";
      description = ''
        The user directory in the template (users/<templateUser>), renamed
        to the installed user; null when the template has none (the
        account comes from the flake's own modules, and gets no
        home-manager config).
      '';
    };
  };
}
