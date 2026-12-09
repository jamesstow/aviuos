{ lib, ... }:

# Placeholder only. The installer overwrites this with the real output of
# nixos-generate-config for the machine being installed.
#
# It exists so installs/iso can build this template as a whole system and ship
# it on the ISO for offline installs, so it mimics what nixos-generate-config
# typically emits: the closer it is, the less the real install has to build.
{
  boot.initrd.availableKernelModules = [
    "xhci_pci" "ahci" "nvme" "usb_storage" "usbhid" "sd_mod" "sr_mod"
    "virtio_pci" "virtio_blk" "virtio_scsi"
  ];
  boot.kernelModules = [ "kvm-intel" "kvm-amd" ];

  fileSystems."/" = {
    device = "/dev/disk/by-label/nixos";
    fsType = "ext4";
  };
  fileSystems."/boot" = {
    device  = "/dev/disk/by-label/BOOT";
    fsType  = "vfat";
    options = [ "fmask=0077" "dmask=0077" ];
  };

  networking.useDHCP        = lib.mkDefault true;
  nixpkgs.hostPlatform      = lib.mkDefault "x86_64-linux";
  hardware.cpu.intel.updateMicrocode = lib.mkDefault true;
  hardware.cpu.amd.updateMicrocode   = lib.mkDefault true;
}
