{ config, lib, ... }:

# Running as a QEMU/KVM virtual machine (virt-manager, GNOME Boxes, Proxmox):
# the guest agent, so the host can shut it down cleanly and see its address,
# and the SPICE agent, for a shared clipboard and the screen resizing with
# the window. The installer ticks it when it detects KVM or QEMU.

let
  cfg = config.aviuos.qemuGuest;
in
{
  options.aviuos.qemuGuest = {
    enable = lib.mkEnableOption "QEMU/KVM virtual machine (guest agent and SPICE agent)";
  };

  config = lib.mkIf cfg.enable {
    services.qemuGuest.enable      = true;
    services.spice-vdagentd.enable = true;
  };
}
