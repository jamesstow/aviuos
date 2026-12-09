{ config, lib, ... }:

# Curated bundles of aviuos modules, shipped by the base flake so any install
# can opt in with one line. Unlike installs/personal/configurations (which is
# "what Jim wants"), these are meant for machines set up by someone else, e.g.
# from the installer ISO in installs/iso.
#
# Everything is mkDefault, so a host can switch any single piece off without
# mkForce.

let
  cfg = config.aviuos.profiles;
in
{
  options.aviuos.profiles = {
    desktop.enable = lib.mkEnableOption ''
      the everyday desktop: Plasma, audio, Bluetooth, printing, theming, the
      app store, KVM virtual machines, and sensible Nix housekeeping.
      Deliberately leaves out the specialist modules (devops, k3s, AI, VPN,
      ...) and the hardware-specific ones (openrgb, ups, laptop), which a host
      adds itself
    '';
  };

  config = lib.mkIf cfg.desktop.enable {
    aviuos = {
      # Desktop stack. Icons and the greeter follow these automatically.
      windowManager.session  = lib.mkDefault "plasma6";
      displayManager.backend = lib.mkDefault "sddm";
      theme.enable           = lib.mkDefault true;
      plymouth.enable        = lib.mkDefault true;

      audio.enable       = lib.mkDefault true;
      bluetooth.enable   = lib.mkDefault true;
      printing.enable    = lib.mkDefault true;
      locale.enable      = lib.mkDefault true;
      nixSettings.enable = lib.mkDefault true;
      terminal.enable    = lib.mkDefault true;
      tools.enable       = lib.mkDefault true;

      # Flatpak/AppImage/Snap/Homebrew: how a non-Nix user installs apps.
      appstore.enable = lib.mkDefault true;

      # KVM VMs with virt-manager, ready to use.
      virtualisation.enable = lib.mkDefault true;
    };

    networking.networkmanager.enable = lib.mkDefault true;
  };
}
