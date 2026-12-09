{ self, nixpkgs, home-manager, stylix, sops-nix, plasma-manager, disko, tsui, globalprotect-openconnect, nixos-wsl, nixos-hardware, nix-snapd, ... }@inputs:
{ hostsDir      ? null
, wslHostsDir   ? null
, usersDir      ? null
, homeUsersDir  ? null
, baseModule    ? null
, extraModules  ? []
, plymouthLogo  ? ../assets/logo.png
  # Primary nixpkgs channel. Defaults to the base flake's stable pin.
  # Downstream flakes can override to use unstable or a different release:
  #   nix-base.lib.mkOutputs { nixpkgs = inputs.nixpkgs-unstable; ... }
, nixpkgs       ? inputs.nixpkgs
}:
let
  aviuosLib = import ./default.nix inputs;
  lib       = nixpkgs.lib;

  readDirs = dir:
    if dir == null || !builtins.pathExists dir then {}
    else lib.filterAttrs (_: t: t == "directory") (builtins.readDir dir);

  hostDirs     = readDirs hostsDir;
  wslHostDirs  = readDirs wslHostsDir;
  userDirs     = readDirs usersDir;
  homeUserDirs = readDirs homeUsersDir;

  knownUsers  = builtins.attrNames userDirs;
  userModules = builtins.mapAttrs (name: _: import (usersDir + "/${name}")) userDirs;
  userSysModules = lib.filter builtins.pathExists
    (map (u: usersDir + "/${u}/system.nix") knownUsers);

  specialArgs = { inherit tsui aviuosLib globalprotect-openconnect plasma-manager nixos-wsl nixos-hardware; };

  hmModule = { config, lib, ... }: {
    options.aviuos.allowedUsers = lib.mkOption {
      type    = lib.types.listOf (lib.types.enum knownUsers);
      default = [];
      apply   = users: lib.genAttrs users (_: true);
      description = "Usernames to configure via home-manager on this host.";
    };
    config = lib.mkIf (config.aviuos.allowedUsers != {}) {
      home-manager.useGlobalPkgs   = true;
      home-manager.useUserPackages = true;
      home-manager.sharedModules   = [ plasma-manager.homeModules.plasma-manager ];
      home-manager.users           = builtins.mapAttrs (u: _: userModules.${u}) config.aviuos.allowedUsers;
    };
  };

  sharedModules =
    [ ../modules
      ../configuration.nix
      { aviuos.plymouth.logo = plymouthLogo; }
      home-manager.nixosModules.home-manager
      stylix.nixosModules.stylix
      sops-nix.nixosModules.sops
      disko.nixosModules.disko
      nix-snapd.nixosModules.default
    ]
    ++ extraModules
    ++ lib.optional (baseModule != null) baseModule
    ++ userSysModules
    ++ lib.optional (knownUsers != []) hmModule;

  mkNixosHost = name: lib.nixosSystem {
    inherit specialArgs;
    modules = sharedModules ++ [
      (hostsDir + "/${name}/hardware-configuration.nix")
      (hostsDir + "/${name}/configuration.nix")
    ];
  };

  mkWslHost = name: lib.nixosSystem {
    inherit specialArgs;
    modules = sharedModules ++ [
      nixos-wsl.nixosModules.wsl
      (wslHostsDir + "/${name}/configuration.nix")
    ];
  };

in {
  nixosConfigurations =
    lib.optionalAttrs (hostsDir    != null) (builtins.mapAttrs (n: _: mkNixosHost n) hostDirs) //
    lib.optionalAttrs (wslHostsDir != null) (builtins.mapAttrs (n: _: mkWslHost  n) wslHostDirs);

  homeConfigurations =
    lib.optionalAttrs (homeUsersDir != null)
      (builtins.mapAttrs (n: _: aviuosLib.mkHome homeUsersDir n) homeUserDirs);

  homeManagerModules = lib.optionalAttrs (usersDir != null)
    (builtins.mapAttrs (name: _: import (usersDir + "/${name}")) userDirs);
}
