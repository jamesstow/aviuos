{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.tools;
in
{
  options.aviuos.tools = {
    enable = lib.mkEnableOption "system diagnostic and network tools";
  };

  config = lib.mkIf cfg.enable {
    programs = {
      wireshark.enable = true;
      mtr.enable = true;
    };

    services.fwupd.enable = true;

    environment.systemPackages = with pkgs; [
      coreutils
      diffutils
      dmidecode
      ethtool
      extundelete
      gzip
      iftop
      hwdata
      inetutils
      kmod
      lsof
      lshw
      openssl
      pciutils
      usbutils
      pcmciautils
      sbsigntool
      samba
      socat
      sysstat
      taskwarrior2
      tcpdump
      thermald
      tree
      util-linux
      e2fsprogs
      wireshark
      bc
      binutils
      sshfs
      speedtest-cli
      caligula                     # writes disk images to USB sticks
      kdePackages.partitionmanager
      kdePackages.kconfig          # kwriteconfig6 / kreadconfig6
    ];
  };
}
