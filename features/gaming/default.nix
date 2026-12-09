{ config, lib, pkgs, aviuosLib, ... }:

# Playing, chatting and streaming. On in the desktop profile.

aviuosLib.mkFeature { inherit config lib; } {
  name        = "gaming";
  title       = "Gaming";
  description = "Steam, Discord and OBS, for playing, talking and streaming.";
  order       = 20;

  apps = {
    steam = { pin = true; desktopFile = "steam.desktop";
      title       = "Steam";
      description = "with Remote Play, and the firewall open for game servers";
      config = {
        programs.steam = {
          enable                       = true;
          remotePlay.openFirewall      = true;
          dedicatedServer.openFirewall = true;
        };
        # 32-bit drivers: most of the Steam catalogue, and Proton, needs them.
        hardware.graphics = {
          enable      = true;
          enable32Bit = true;
        };
      };
    };

    discord = { pin = true; desktopFile = "discord.desktop";
      title       = "Discord";
      description = "voice, video and text chat";
      packages    = [ pkgs.discord ];
    };

    obs = { pin = true; desktopFile = "com.obsproject.Studio.desktop";
      title       = "OBS Studio";
      description = "recording and streaming, with a virtual camera";
      config.programs.obs-studio = {
        enable              = true;
        enableVirtualCamera = true;
        plugins = with pkgs.obs-studio-plugins; [
          wlrobs
          obs-backgroundremoval
          obs-pipewire-audio-capture
          obs-vaapi # AMD/Intel hardware encoding
          obs-gstreamer
          obs-vkcapture
        ];
      };
    };

    xclicker = { desktopFile = "xclicker.desktop";
      title       = "XClicker";
      description = "an auto-clicker";
      default     = false;
      packages    = [ pkgs.xclicker ];
    };

    kmines = { desktopFile = "org.kde.kmines.desktop";
      title       = "KMines";
      description = "Minesweeper, from KDE";
      default     = false;
      packages    = [ pkgs.kdePackages.kmines ];
    };
  };
}
