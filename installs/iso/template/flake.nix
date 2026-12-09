{
  # One machine, installed from the aviuos ISO. This repo holds only this
  # machine's own config; the shared modules come from the base flake below,
  # which auto-update pulls from GitHub before each nightly rebuild
  # (aviuos.autoUpdate.localFlake).
  #
  # Rebuild by hand with:
  #   sudo nixos-rebuild switch --flake /etc/nix-config
  # Pick up the latest base first with:
  #   sudo nix flake update nix-base --flake /etc/nix-config
  description = "NixOS machine installed from the aviuos ISO";

  outputs = { nix-base, ... }:
    nix-base.lib.mkOutputs {
      hostsDir = ./hosts;
      usersDir = ./users;
    };

  # The installer sets this to the repo chosen in Calamares. If GitHub was
  # unreachable during install, flake.lock points at the copy in
  # /etc/aviuos-base instead, until the first update moves it here.
  inputs.nix-base.url = "github:jamesstow/aviuos";
}
