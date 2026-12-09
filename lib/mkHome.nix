{ nixpkgs, home-manager, ... }@inputs:
homeUsersDir: name:
let
  userDir  = homeUsersDir + "/${name}";
  metaFile = userDir + "/meta.nix";
  meta     = if builtins.pathExists metaFile then import metaFile else {};
  system   = meta.system or "x86_64-linux";
  pkgs     = nixpkgs.legacyPackages.${system};
in
home-manager.lib.homeManagerConfiguration {
  inherit pkgs;
  modules = [ (userDir + "/default.nix") ];
}
