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

    passwordFromKeyVault = lib.mkOption {
      type = lib.types.nullOr (lib.types.submodule {
        options = {
          organisation = lib.mkOption { type = lib.types.str; description = "Shown on the sign-in button (\"Sign in to <organisation>\")."; };
          tenantId     = lib.mkOption { type = lib.types.str; description = "Entra ID tenant (directory) ID."; };
          clientId     = lib.mkOption { type = lib.types.str; description = "The installer's app registration: a public client with Azure Key Vault user_impersonation."; };
          vaultName    = lib.mkOption { type = lib.types.str; description = "The Key Vault's name (<name>.vault.azure.net)."; };
          secretName   = lib.mkOption { type = lib.types.str; default = "admin-password-hash"; description = "The secret holding the password hash (mkpasswd -m yescrypt)."; };
        };
      });
      default     = null;
      description = ''
        Instead of asking for the user's password, the Users page signs the
        person installing in to Entra ID (a device code, so their own MFA)
        and reads a password hash from Azure Key Vault, which becomes the
        account's password. For a fixed shared account (fixedUser), so no
        one types or sees it, and the ISO holds no key. Needs internet.
      '';
    };

    signIn = lib.mkOption {
      type = lib.types.nullOr (lib.types.submodule {
        options = {
          label       = lib.mkOption { type = lib.types.str; description = "The question, on the Users page."; };
          placeholder = lib.mkOption { type = lib.types.str; default = ""; description = "Example answer, shown greyed in the empty field."; };
          domains     = lib.mkOption { type = lib.types.listOf lib.types.str; default = [ ]; description = "Email domains accepted; any when empty."; };
        };
      });
      default     = null;
      description = ''
        Ask on the Users page for the email account of the person the
        machine is for (e.g. their Entra ID sign-in), recorded in the
        machine's machine.json as signIn ("" when left empty). What it's
        for is up to the flake: wizardOs puts it on the login screen.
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
