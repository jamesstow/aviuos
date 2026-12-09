{ config, lib, ... }:

# Everything under assets/ at the repo root, discovered automatically and
# exposed as aviuos.assets.<name> so modules don't hand-roll relative paths
# like ../../../assets/logo-small.png.
#
# Drop a file into assets/ and it's immediately available — no registry to
# update. Note the flake only sees git-tracked files, so a new asset has to be
# `git add`-ed before it resolves.
#
# Keys are the filename without its extension, so assets/logo-small.png is
# aviuos.assets.logo-small. Subdirectories are included too, slash-joined:
# assets/brand/mark.svg becomes aviuos.assets."brand/mark".

let
  assetsDir = ../assets;

  splitExt = filename:
    let parts = lib.splitString "." filename;
    in
      if lib.length parts < 2
      then { stem = filename; ext = ""; }
      else {
        stem = lib.concatStringsSep "." (lib.init parts);
        ext  = lib.last parts;
      };

  # Walks assetsDir, returning a flat list of { name = key; value = entry; }.
  collect = prefix: dir:
    lib.concatLists (lib.mapAttrsToList (filename: type:
      let
        inherit (splitExt filename) stem ext;
        prefixed = s: if prefix == "" then s else "${prefix}/${s}";
      in
        if type == "directory" then
          collect (prefixed filename) (dir + "/${filename}")
        else if type == "regular" then
          [{
            name = prefixed stem;
            value = {
              path = dir + "/${filename}";
              inherit ext;
              name = filename;
            };
          }]
        else
          # Symlinks and anything else: skipped rather than guessed at.
          []
    ) (builtins.readDir dir));

  entries = collect "" assetsDir;
  keys    = map (e: e.name) entries;
  dupes   = lib.filter (k: lib.count (x: x == k) keys > 1) (lib.unique keys);

  discovered =
    if dupes != [] then
      throw ''
        modules/assets.nix: these assets differ only by extension, so they map
        to the same key: ${lib.concatStringsSep ", " dupes}.
        Rename one of each pair, or give them their own subdirectory.
      ''
    else
      lib.listToAttrs entries;
in
{
  options.aviuos.assets = lib.mkOption {
    type = lib.types.attrsOf (lib.types.submodule {
      options = {
        path = lib.mkOption {
          type        = lib.types.path;
          description = "Path to the asset, usable as a derivation source.";
        };

        ext = lib.mkOption {
          type        = lib.types.str;
          default     = "";
          description = "Filename extension without the dot; empty if it has none.";
          example     = "png";
        };

        name = lib.mkOption {
          type        = lib.types.str;
          description = "Original filename, extension included.";
          example     = "logo-small.png";
        };
      };
    });

    default     = discovered;
    defaultText = lib.literalExpression
      "every file under assets/, keyed by filename without its extension";
    description = ''
      Static assets shipped with this flake. Populated from assets/ at the repo
      root; extra entries can be added by hand (a fetchurl result, say) and are
      merged with the discovered ones.
    '';
  };
}
