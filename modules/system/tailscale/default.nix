{ config, pkgs, lib, tsui, ... }:

let
  cfg = config.aviuos.tailscale;

  tsuiPkg = tsui.packages.${pkgs.stdenv.hostPlatform.system}.tsui;
  tsuiWrapped = pkgs.symlinkJoin {
    name = "tsui";
    paths = [ tsuiPkg ];
    buildInputs = [ pkgs.makeWrapper ];
    postBuild = ''
      wrapProgram $out/bin/tsui \
        --prefix LD_LIBRARY_PATH : ${pkgs.lib.makeLibraryPath [ pkgs.libx11 ]}
    '';
  };
in
{  
  options.aviuos.tailscale = {
    enable = lib.mkEnableOption "Enable tailscale";
  };

  config = lib.mkIf cfg.enable {
    services.tailscale = {
      enable = true;
      useRoutingFeatures = "both";
    };

    environment.systemPackages = with pkgs; [
      tailscale
      tsuiWrapped
    ];
  };
}
