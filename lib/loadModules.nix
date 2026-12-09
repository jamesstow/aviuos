{ nixpkgs, ... }:
let
  lib = nixpkgs.lib;
in
rootDir:
let
  dirs = lib.filterAttrs
    (_name: type: type == "directory")
    (builtins.readDir rootDir);
in
map
  (dir: rootDir + "/${dir}/default.nix")
  (builtins.attrNames dirs)
