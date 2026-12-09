{ config, lib, pkgs, ... }:

# Imperative app installs, outside Nix: Flatpak, AppImage, Snap and Homebrew.
#
# Everything else in this repo is declarative and pinned; this module is the
# deliberate exception. It installs the *machinery* for each source, and what
# gets installed through it is up to the user at runtime, not recorded here and
# not rolled back with a generation. Reach for it for apps nixpkgs lacks or
# lags on, not as the default way to get software.
#
# One switch turns on every backend; each can then be turned off on its own:
#
#   aviuos.appstore.enable      = true;
#   aviuos.appstore.snap.enable = false;
#
# How each one surfaces in the desktop's app store (Discover, under Plasma):
#   flatpak   browsable and installable in Discover (its flatpak backend).
#   appimage  not in Discover. Run any .AppImage directly (binfmt).
#   snap      not in Discover. nixpkgs' Discover is built without the snap
#             backend; use the `snap` CLI.
#   homebrew  not in Discover. Run `brew-bootstrap` once, then `brew`.
#
# `frontend` below is the export the desktop side reads to find "the app store"
# without hard-coding Discover, so a move off Plasma is a change in one place.

let
  cfg = config.aviuos.appstore;

  # Keyed by aviuos.windowManager.session. A new session adds a line here;
  # sessions without an entry get frontend = null.
  frontends = {
    plasma6 = {
      name        = "Discover";
      package     = pkgs.kdePackages.discover;
      desktopFile = "org.kde.discover.desktop";
    };
  };

  flathubRepo = pkgs.fetchurl {
    url    = "https://dl.flathub.org/repo/flathub.flatpakrepo";
    sha256 = "0fm0zvlf4fipqfhazx3jdx1d8g0mvbpky1rh6riy3nb11qjxsw9k";
  };

  brewPrefix = "/home/linuxbrew/.linuxbrew";

  # The official installer, wrapped so it's one command and non-interactive.
  # Not reproducible by design: it fetches whatever Homebrew's HEAD is today.
  brewBootstrap = pkgs.writeShellApplication {
    name = "brew-bootstrap";
    runtimeInputs = with pkgs; [ bash curl git coreutils gnugrep gawk which procps ];
    text = ''
      if [ -x ${brewPrefix}/bin/brew ]; then
        echo "Homebrew is already installed at ${brewPrefix}."
        exit 0
      fi
      export NONINTERACTIVE=1
      bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
      echo "Done. Open a new shell to get brew on PATH."
    '';
  };

  backend = name: lib.mkEnableOption "${name} as an app source" // {
    default     = cfg.enable;
    defaultText = lib.literalExpression "config.aviuos.appstore.enable";
  };
in
{
  options.aviuos.appstore = {
    enable = lib.mkEnableOption "imperative app sources (Flatpak, AppImage, Snap, Homebrew)";

    flatpak.enable  = backend "Flatpak (with Flathub)";
    appimage.enable = backend "AppImage";
    snap.enable     = backend "Snap";
    homebrew.enable = backend "Homebrew";

    frontend = lib.mkOption {
      type        = lib.types.nullOr (lib.types.attrsOf lib.types.anything);
      default     = if cfg.enable then frontends.${config.aviuos.windowManager.session} or null else null;
      defaultText = lib.literalExpression "the session's app store, e.g. Discover under plasma6";
      readOnly    = true;
      description = ''
        The desktop's graphical app store as { name, package, desktopFile }, or
        null when there is none (appstore disabled, or no session / an
        unsupported one). Read-only; this is the export desktop config uses to
        pin or launch "the app store" without naming Discover itself. Reaches
        home-manager as aviuos.appstore.frontend.
      '';
    };
  };

  config = lib.mkMerge [
    (lib.mkIf (cfg.frontend != null) {
      environment.systemPackages = [ cfg.frontend.package ];
    })

    (lib.mkIf cfg.flatpak.enable {
      services.flatpak.enable = true;

      # services.flatpak ships no remotes. Add Flathub system-wide once; if it's
      # already there (or the network is down at boot) this is a no-op / retry
      # next boot, never a failed activation.
      # Added from a copy of Flathub's .flatpakrepo shipped with the system
      # rather than its URL: the file carries the signing key, so this works
      # at first boot before the network is up (or with none at all, e.g.
      # installed offline from the ISO). Discover lists Flathub once this
      # has run. Pinned by hash; nothing in it changes in practice.
      systemd.services.flatpak-flathub = {
        description = "Add the Flathub remote to Flatpak";
        wantedBy    = [ "multi-user.target" ];
        path        = [ config.services.flatpak.package ];
        serviceConfig = {
          Type       = "oneshot";
          Restart    = "on-failure";
          RestartSec = 30;
        };
        script = ''
          flatpak remote-add --system --if-not-exists flathub ${flathubRepo}
        '';
      };
    })

    (lib.mkIf cfg.appimage.enable {
      # binfmt makes ./Some.AppImage run directly, through appimage-run's FHS
      # environment, instead of failing on NixOS's missing /lib64 loader.
      programs.appimage = {
        enable = true;
        binfmt = true;
      };
    })

    (lib.mkIf cfg.snap.enable {
      # Provided by nix-snapd (a flake input, imported in lib/mkOutputs.nix):
      # NixOS itself has no snapd module.
      services.snap.enable = true;
    })

    (lib.mkIf cfg.homebrew.enable {
      environment.systemPackages = [ brewBootstrap ];

      # Homebrew on Linux insists on this prefix to use its prebuilt bottles.
      # Group wheel can write it, so the installer needn't sudo-create it.
      systemd.tmpfiles.rules = [ "d /home/linuxbrew 0775 root wheel -" ];

      # Brew's portable Ruby and its bottles are ordinary dynamically linked
      # binaries expecting /lib64/ld-linux*.so; nix-ld provides that loader.
      programs.nix-ld.enable = true;

      # Brew on PATH once installed. *Appended*, unlike `brew shellenv` which
      # prepends, so a brew formula never shadows the Nix-managed tool of the
      # same name.
      environment.extraInit = ''
        if [ -x ${brewPrefix}/bin/brew ]; then
          export HOMEBREW_PREFIX=${brewPrefix}
          export HOMEBREW_CELLAR=${brewPrefix}/Cellar
          export HOMEBREW_REPOSITORY=${brewPrefix}/Homebrew
          export PATH="$PATH:${brewPrefix}/bin:${brewPrefix}/sbin"
        fi
      '';
    })
  ];
}
