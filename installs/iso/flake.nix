{
  description = "aviuos installer ISO";

  # Build the ISO with:
  #   nix build ./installs/iso
  # Try it in a VM with:
  #   qemu-system-x86_64 -enable-kvm -m 8G -smp 4 -cdrom result/iso/*.iso \
  #     -drive file=disk.qcow2,if=virtio  (qemu-img create -f qcow2 disk.qcow2 64G)
  #
  # Two systems come out of this flake:
  #   template   a stand-in for a freshly installed machine, built from
  #              ./template (what the installer copies to /etc/nix-config);
  #   installer  the live ISO, which ships template's closure for offline use.
  outputs = { nix-base, ... }:
    let
      lib = nix-base.inputs.nixpkgs.lib;

      template = nix-base.lib.mkOutputs {
        hostsDir = ./template/hosts;
        usersDir = ./template/users;
      };

      # Source of every flake input, recursively, so a new machine's flake
      # evaluates offline. nix-base's own source is left out: it is this
      # whole repo, including the other estates; the ISO carries a filtered
      # copy instead.
      inputSources = flake:
        lib.concatMap (input: [ input.outPath ] ++ inputSources input)
          (lib.attrValues (flake.inputs or { }));

      installer = nix-base.lib.mkOutputs {
        hostsDir = ./hosts;
        extraModules = [{
          _module.args = {
            installTemplate = template.nixosConfigurations.machine;
            flakeSources    = lib.unique (inputSources nix-base);
            # The public base repo installed machines follow, unless the user
            # picks another on the installer's "Base configuration" page.
            # Keep in step with inputs.nix-base.url in ./template/flake.nix.
            defaultBaseRepo = "github:jamesstow/aviuos";
          };
        }];
      };
    in {
      nixosConfigurations = {
        template  = template.nixosConfigurations.machine;
        installer = installer.nixosConfigurations.installer;
      };

      packages.x86_64-linux.default =
        installer.nixosConfigurations.installer.config.system.build.isoImage;
    };

  # Relative to this flake, not an absolute path: needs Nix >= 2.26.
  inputs.nix-base.url = "path:../..";
}
