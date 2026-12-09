{ ... }:
# loadModules only picks up <dir>/default.nix one level deep, so this is the
# aggregator for the per-vendor GPU modules.
#
# The vendor modules are deliberately independent — enable both on a machine
# with two GPUs. Everything they set is mkDefault, and the options they share
# (hardware.graphics.*) are set to the same values, so there is nothing to
# conflict. services.xserver.videoDrivers is a list and concatenates.
{
  imports = [
    ./amd
    ./nvidia
  ];
}
