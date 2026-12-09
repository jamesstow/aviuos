{ aviuosLib, ... }:
{
  imports =
    [ ./assets.nix ./hm-args.nix ] ++
    (aviuosLib.loadModules ./system) ++
    (aviuosLib.loadModules ./hardware) ++
    # User-facing app bundles (gaming, media, ...), one directory each.
    (aviuosLib.loadModules ../features);
}
