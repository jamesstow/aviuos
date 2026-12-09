{ pkgs, lib, config, ... }:

let
  fetch = url: sha256: pkgs.fetchurl { inherit url sha256; };

  wallpapers = {
    stranger-things-lite = {
      src = fetch "https://w.wallhaven.cc/full/e8/wallhaven-e8wrrr.jpg"
                  "1hndd0lvpk042b0s2x9gxi5znwbisrc2pdqmr95rmdjzj258r6iw";
      ext = "jpg";
    };
    iceberg-shenanigans = {
      src = fetch "https://w.wallhaven.cc/full/zp/wallhaven-zp523j.jpg"
                  "0vw9zid294m791rbs07gmcbrjzx49f2yn9zsm42cjnddk56qj8h0";
      ext = "jpg";
    };
    irradiated-deathscape = {
      src = fetch "https://w.wallhaven.cc/full/xe/wallhaven-xep3el.png"
                  "1a2n7j3rybb04vndbkd30xr75dkynv02cvbvxpf7hrk6k0m33yk4";
      ext = "png";
    };
    emo-earth = {
      src = fetch "https://w.wallhaven.cc/full/21/wallhaven-2133ly.png"
                  "1g7aqrbzqi2rzlih16pw3z936imwi7r6l1rdpljvamnv7gal0c3g";
      ext = "png";
    };
    anime-fake-italy = {
      src = fetch "https://w.wallhaven.cc/full/5y/wallhaven-5yr3m1.jpg"
                  "1jifrgbhhl1wy2697mmh2p3p162k6gnij7scsyzlbg83d5csqcha";
      ext = "jpg";
    };
    weeb-wave = {
      src = fetch "https://w.wallhaven.cc/full/yq/wallhaven-yqv2wx.jpg"
                  "1iir74jyqq26wz69z7cyb63iam9p4d7bkx080545s9q45bidzwas";
      ext = "jpg";
    };
    didnt-see-nothin = {
      src = fetch "https://w.wallhaven.cc/full/xe/wallhaven-xee53v.jpg"
                  "1a5ksjd6qny41m5zyxb8sy0k32qisym17fyg1b7qbqdnaqcil749";
      ext = "jpg";
    };
    space-couch = {
      src = fetch "https://w.wallhaven.cc/full/3q/wallhaven-3qr8z6.jpg"
                  "0xkdzrx8rp9f36fzs0a7881k3az8vavivd77i1fd3zjjmsybr47q";
      ext = "jpg";
    };
  };

  names = builtins.attrNames wallpapers;
in
{
  options.aviuos.wallpapers = {
    active = lib.mkOption {
      type        = lib.types.enum names;
      default     = "space-couch";
      description = "Name of the wallpaper to use as the desktop background.";
    };
  };

  config = {
    stylix.image = wallpapers.${config.aviuos.wallpapers.active}.src;

    home-manager.sharedModules = [{
      xdg.dataFile = lib.mapAttrs' (name: w:
        lib.nameValuePair
          "wallpapers/${name}.${w.ext}"
          { source = w.src; }
      ) wallpapers;
    }];
  };
}
