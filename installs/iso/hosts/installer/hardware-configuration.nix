# The ISO runs on whatever it boots on; the installer image module brings its
# own hardware support. This file only exists because mkOutputs expects one
# per host, and to say which platform the image is for.
{
  nixpkgs.hostPlatform = "x86_64-linux";
}
