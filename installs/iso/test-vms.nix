# Disk images of a freshly installed machine, to test against without
# going through the installer: the install template (./template, or a
# downstream flake's), as the installer would set it up, as a qcow2 that
# boots with UEFI. `rebuild vm` builds one and copies it somewhere writable
# for virt-manager.
#
#   vm          the template with its defaults (the first role's, if any)
#   vm-<role>   the template for each role (aviuos.installer.roles)
#
# The account `user` (if any) gets the password `password`, to log in with.
{ lib, template, roles ? { }, user ? null, password ? "test" }:

let
  vmFor = role: (template.extendModules {
    modules = [ ({ lib, ... }: {
      networking.hostName = lib.mkForce (if role == null then "test-vm" else "test-vm-${role}");
      aviuos.role = lib.mkIf (role != null) role;
      users.users = lib.optionalAttrs (user != null) {
        ${user}.initialPassword = password;
      };
      # Set in the image's own module (only the image builders have these).
      image.modules.qemu-efi = {
        image.baseName = lib.mkForce (if role == null then "test-vm" else "test-vm-${role}");
        # Room to rebuild and install things inside the VM.
        virtualisation.diskSize = lib.mkForce (64 * 1024);
        # The image's partitions, in place of the template's stand-ins.
        fileSystems = lib.mkImageMediaOverride {
          "/" = {
            device     = "/dev/disk/by-label/nixos";
            fsType     = "ext4";
            autoResize = true;
          };
          "/boot" = {
            device  = "/dev/disk/by-label/ESP";
            fsType  = "vfat";
            options = [ "fmask=0077" "dmask=0077" ];
          };
        };
        swapDevices = lib.mkImageMediaOverride [ ];
        boot.growPartition = true;
      };
    }) ];
  }).config.system.build.images.qemu-efi;

  ordered = lib.sort (a: b: a.order < b.order || (a.order == b.order && a.id < b.id))
    (lib.mapAttrsToList (id: r: { inherit id; order = r.order or 50; }) roles);
in
if ordered == [ ] then { vm = vmFor null; }
else { vm = vmFor (lib.head ordered).id; }
  // lib.listToAttrs (map (r: lib.nameValuePair "vm-${r.id}" (vmFor r.id)) ordered)
