{
  # One machine, installed from the aviuos ISO. This repo holds only this
  # machine's own config; the shared modules come from the base flake below,
  # which the nightly update (aviuos.autoUpdate, on unless switched off on
  # the installer's Features page) refreshes from GitHub before rebuilding.
  #
  # Rebuild by hand with:
  #   rebuild
  # Pick up the latest base first, then rebuild:
  #   update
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
