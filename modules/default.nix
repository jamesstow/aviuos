{ aviuosLib, ... }:
{
  imports =
    [ ./assets.nix ./hm-args.nix ] ++
    (aviuosLib.loadModules ./system) ++
    (aviuosLib.loadModules ./hardware);
}
