{ config, lib, pkgs, ... }:

# BeerSmith 4, home brewing recipe software (unfree; a 30-day trial, then a
# licence from beersmith.com, activated by logging in to BeerSmithRecipes.com
# from the app). Packaged from BeerSmith's Ubuntu .deb in ./package.nix.

let
  cfg = config.aviuos.beersmith;
in
{
  options.aviuos.beersmith = {
    enable = lib.mkEnableOption "BeerSmith home brewing software";

    package = lib.mkOption {
      type = lib.types.package;
      default = pkgs.callPackage ./package.nix { };
      defaultText = lib.literalExpression "pkgs.callPackage ./package.nix { }";
      description = "The BeerSmith package to use.";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = [ cfg.package ];
  };
}
