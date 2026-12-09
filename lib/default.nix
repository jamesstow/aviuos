# The aviuos flake's helper functions.
#
# Exposed wholesale as `lib` on the flake outputs, so a calling flake can use
# any of these:
#
#   outputs = { aviuos, ... }: aviuos.lib.mkOutputs { hostsDir = ./hosts; ... };
#   extraModules = aviuos.lib.loadModules ./modules;
#
# Also handed to every NixOS module as the `aviuosLib` specialArg, see
# lib/mkOutputs.nix.
inputs:
{
  # Builds nixosConfigurations / homeConfigurations / homeManagerModules from a
  # directory layout. The entry point for a consuming flake.
  mkOutputs = import ./mkOutputs.nix inputs;

  # Every <dir>/*/default.nix, as an imports list.
  loadModules = import ./loadModules.nix inputs;

  # A feature module (features/<name>): a set of apps, switchable as a
  # whole or one by one. See mkFeature.nix.
  mkFeature = import ./mkFeature.nix inputs;

  # A standalone home-manager configuration from <homeUsersDir>/<name>.
  mkHome = import ./mkHome.nix inputs;
}
