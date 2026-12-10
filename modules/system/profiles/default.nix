{ config, lib, options, ... }:

# Curated bundles of aviuos modules and features, so any install can opt in
# with one line. The installer ISO's machines use profiles.desktop, and so
# can an estate's own hosts: a host then only adds what is particular to it.
#
# Everything is mkDefault, so a host can switch any single piece off without
# mkForce.

let
  cfg = config.aviuos.profiles;
in
{
  options.aviuos.profiles = {
    desktop.enable = lib.mkEnableOption ''
      the everyday desktop: Plasma with the aviuos look, audio, Bluetooth,
      printing, every feature's standard set of apps (browsers, gaming,
      media, development, office, security, communication), the app store,
      Neovim (LazyVim) and tmux, devenv and direnv, Tailscale, nightly
      updates, KVM virtual machines, firmware updates and sensible Nix
      housekeeping. Leaves out the specialist modules (k3s, podman, ...)
      and the hardware-specific ones (openrgb, ups, laptop), which a host
      adds itself
    '';
  };

  config = lib.mkIf cfg.desktop.enable {
    aviuos = {
      # Desktop stack. Icons and the greeter follow these automatically.
      windowManager.session  = lib.mkDefault "plasma6";
      displayManager.backend = lib.mkDefault "sddm";
      theme.enable           = lib.mkDefault true;
      plasmaLook.enable      = lib.mkDefault true;
      plymouth.enable        = lib.mkDefault true;

      audio.enable       = lib.mkDefault true;
      bluetooth.enable   = lib.mkDefault true;
      printing.enable    = lib.mkDefault true;
      locale.enable      = lib.mkDefault true;
      nixSettings.enable = lib.mkDefault true;
      terminal.enable    = lib.mkDefault true;
      zsh.enable         = lib.mkDefault true;
      tools.enable       = lib.mkDefault true;

      # Ready to write code from the first boot: Neovim (LazyVim) with
      # language servers, tmux, devenv/direnv, and Tailscale with tsui.
      editor.enable    = lib.mkDefault true;
      tmux.enable      = lib.mkDefault true;
      devenv.enable    = lib.mkDefault true;
      tailscale.enable = lib.mkDefault true;

      # Every night at 04:00: refresh the base and rebuild (or rebuild from
      # autoUpdate.flake when there is one). Off with autoUpdate.enable = false.
      autoUpdate.enable = lib.mkDefault true;

      # Flatpak/AppImage/Snap/Homebrew: how a non-Nix user installs apps.
      appstore.enable = lib.mkDefault true;

      # KVM VMs with virt-manager, ready to use.
      virtualisation.enable = lib.mkDefault true;

      # Every feature (features/), each with its standard set: browsers,
      # gaming, media, development, office, security, communication, and any
      # added later. The installer records each one ticked or unticked, which
      # wins over this; a host turns one off with features.<name>.enable = false.
      features = lib.genAttrs (lib.attrNames options.aviuos.features)
        (_: { enable = lib.mkDefault true; });
    };

    # Device firmware (Wi-Fi, GPUs, ...) and CPU microcode fixes.
    hardware.enableRedistributableFirmware = lib.mkDefault true;
    hardware.cpu.intel.updateMicrocode     = lib.mkDefault true;
    hardware.cpu.amd.updateMicrocode       = lib.mkDefault true;

    networking.networkmanager.enable = lib.mkDefault true;
  };
}
