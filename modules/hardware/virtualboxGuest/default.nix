{ config, lib, ... }:

# Running as a VirtualBox virtual machine: the Guest Additions, for a shared
# clipboard, drag and drop, and the screen resizing with the window. The
# installer ticks it when it detects VirtualBox.

let
  cfg = config.aviuos.virtualboxGuest;
in
{
  options.aviuos.virtualboxGuest = {
    enable = lib.mkEnableOption "VirtualBox virtual machine (Guest Additions)";
  };

  config = lib.mkIf cfg.enable {
    virtualisation.virtualbox.guest = {
      enable      = true;
      clipboard   = true;
      dragAndDrop = true;
    };
  };
}
