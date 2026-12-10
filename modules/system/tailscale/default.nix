{ config, pkgs, lib, ... }:

# Tailscale, with tsui (a terminal UI for it), usable without sudo.
#
# Tailscale lets one user, the "operator", control it without root: `tailscale
# up`, switching exit nodes, and tsui all work for them as themselves. That's
# the machine's first user unless the host says otherwise.

let
  cfg = config.aviuos.tailscale;

  tsui = pkgs.callPackage ./tsui.nix { };

  # The host's users, in the order of aviuos.allowedUsers when it's set
  # (sorted by name either way), falling back to its normal users.
  allowed = lib.attrNames (config.aviuos.allowedUsers or { });
  normal  = lib.attrNames (lib.filterAttrs (_: u: u.isNormalUser) config.users.users);
  users   = if allowed != [ ] then allowed else normal;
in
{
  options.aviuos.tailscale = {
    enable = lib.mkEnableOption "Tailscale and tsui";

    operator = lib.mkOption {
      type        = lib.types.nullOr lib.types.str;
      default     = if users == [ ] then null else lib.head users;
      defaultText = lib.literalMD "the first of `aviuos.allowedUsers`, or else of the normal users";
      description = "The user who can run tailscale and tsui without sudo; null for root only.";
      example     = "alice";
    };
  };

  config = lib.mkIf cfg.enable {
    services.tailscale = {
      enable             = true;
      useRoutingFeatures = lib.mkDefault "both";
      extraSetFlags      = lib.optional (cfg.operator != null) "--operator=${cfg.operator}";
    };

    environment.systemPackages = [ tsui ];
  };
}
