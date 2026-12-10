{ config, pkgs, lib, ... }:

# KVM virtual machines through libvirt, managed with virt-manager.
#
# Ready to use with no setup: virt-manager opens already connected to the
# system libvirt (qemu:///system), and libvirt's "default" NAT network is up,
# so a new VM gets networking without a trip to the connection details. Users
# still need to be in the libvirtd group to manage VMs without a password
# prompt (extraGroups = [ "libvirtd" ]).
#
# UEFI guests work out of the box: QEMU ships the edk2/OVMF firmware itself.
# swtpm adds an emulated TPM, which Windows 11 needs.

let
  cfg = config.aviuos.virtualisation;
in
{
  options.aviuos.virtualisation = {
    enable = lib.mkEnableOption "KVM virtual machines (libvirt + virt-manager)";
  };

  config = lib.mkIf cfg.enable {
    virtualisation = {
      libvirtd = {
        enable = true;
        qemu.swtpm.enable = true;
      };
      # Pass USB devices from the host into a VM from virt-manager's menu.
      spiceUSBRedirection.enable = true;
    };

    # Restarting libvirtd on a rebuild would cut running VMs off from it.
    systemd.services.libvirtd.restartIfChanged = false;

    # Installs virt-manager, and (via a system dconf default, which a user's
    # own choice still overrides) points it at qemu:///system and connects on
    # start. That link to libvirt is the NixOS module's doing, not ours.
    programs.virt-manager.enable = true;

    # New VMs: UEFI, the host's CPU passed through, a SPICE display
    # (clipboard sharing, resizing with the window) and qcow2 disks. System
    # dconf defaults, so virt-manager's Preferences still change them.
    programs.dconf.profiles.user.databases = [{
      settings."org/virt-manager/virt-manager/new-vm" = {
        firmware       = "uefi";
        cpu-default    = "host-passthrough";
        graphics-type  = "spice";
        storage-format = "qcow2";
      };
    }];

    # aviuos in libosinfo's OS database, so a VM made from the aviuos ISO is
    # recognised and offered 4 CPUs, 8 GB of RAM and a 64 GB disk (see
    # aviuos.osinfo.xml). This libosinfo looks for local entries in its own
    # store path, so it's pointed at /etc/osinfo. The file's path within
    # that is libosinfo's, derived from the entry's id.
    environment.etc."osinfo/os/github.com/jamesstow-aviuos.xml".source = ./aviuos.osinfo.xml;
    environment.sessionVariables.OSINFO_LOCAL_DIR = "/etc/osinfo";

    # libvirt defines a "default" NAT network but leaves it stopped. Mark it
    # to autostart and start it now; both are no-ops once done.
    systemd.services.libvirt-default-network = {
      description = "Start libvirt's default NAT network";
      wantedBy    = [ "multi-user.target" ];
      requires    = [ "libvirtd.service" ];
      after       = [ "libvirtd.service" ];
      path        = [ config.virtualisation.libvirtd.package ];
      serviceConfig = {
        Type            = "oneshot";
        RemainAfterExit = true;
      };
      script = ''
        virsh --connect qemu:///system net-autostart default
        virsh --connect qemu:///system net-info default | grep -q '^Active: *yes' \
          || virsh --connect qemu:///system net-start default
      '';
    };

    environment.systemPackages = with pkgs; [
      virt-viewer
      quickemu
    ];
  };
}
