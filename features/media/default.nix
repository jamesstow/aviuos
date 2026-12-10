{ config, lib, pkgs, aviuosLib, ... }:

# Listening, watching, and making audio, video and images. On in the
# desktop profile; the editors are extras.

aviuosLib.mkFeature { inherit config lib; } {
  name        = "media";
  title       = "Media";
  description = "Spotify, VLC and Audacity, plus editors for video and images.";
  order       = 30;

  apps = {
    spotify  = { pin = true; desktopFile = "spotify.desktop"; title = "Spotify";  description = "music streaming";              packages = [ pkgs.spotify ]; };
    vlc      = { desktopFile = "vlc.desktop"; title = "VLC";      description = "plays almost any video or audio file"; packages = [ pkgs.vlc ]; };
    audacity = { desktopFile = "org.audacityteam.Audacity.desktop"; title = "Audacity"; description = "audio recording and editing"; packages = [ pkgs.audacity ]; };

    kdenlive = { desktopFile = "org.kde.kdenlive.desktop"; title = "Kdenlive"; description = "video editing";               default = false; packages = [ pkgs.kdePackages.kdenlive ]; };
    openshot = { desktopFile = "org.openshot.OpenShot.desktop"; title = "OpenShot"; description = "simple video editing";        default = false; packages = [ pkgs.openshot-qt ]; };
    handbrake = { desktopFile = "fr.handbrake.ghb.desktop"; title = "HandBrake"; description = "video conversion";          default = false; packages = [ pkgs.handbrake ]; };
    gimp     = { desktopFile = "gimp.desktop"; title = "GIMP";     description = "photo editing";               default = false; packages = [ pkgs.gimp ]; };
    krita    = { desktopFile = "org.kde.krita.desktop"; title = "Krita";    description = "digital painting";            default = false; packages = [ pkgs.krita ]; };
    pinta    = { desktopFile = "com.github.PintaProject.Pinta.desktop"; title = "Pinta";    description = "simple image editing";        default = false; packages = [ pkgs.pinta ]; };
    inkscape = { desktopFile = "org.inkscape.Inkscape.desktop"; title = "Inkscape"; description = "vector graphics";             default = false; packages = [ pkgs.inkscape ]; };
    mediaTools = {
      title       = "Command-line media tools";
      description = "ffmpeg, ImageMagick and yt-dlp";
      default     = false;
      packages    = with pkgs; [ ffmpeg imagemagick yt-dlp ];
    };
  };
}
