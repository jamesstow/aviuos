{ config, lib, ... }:

# Account pictures, by username: the picture Plasma shows for the user (the
# launcher, the lock screen, System Settings) and the login screen offers.
#
#   aviuos.userPictures.alice = ./avatar.png;
#
# Set through AccountsService, only when the user has no picture yet: one
# picked later in System Settings is kept, and never reset by a rebuild.

let
  cfg = config.aviuos.userPictures;
  icons = "/var/lib/AccountsService/icons";
in
{
  options.aviuos.userPictures = lib.mkOption {
    type        = lib.types.attrsOf lib.types.path;
    default     = { };
    description = "Account pictures by username, set once (see the module's header).";
    example     = lib.literalExpression "{ alice = ./avatar.png; }";
  };

  config = lib.mkIf (cfg != { }) {
    systemd.tmpfiles.rules = [
      "d /var/lib/AccountsService/users 0755 root root -"
      "d ${icons} 0755 root root -"
    ] ++ lib.concatLists (lib.mapAttrsToList (user: picture: [
      # C: copy only if absent; f: write only if absent.
      "C ${icons}/${user} 0644 root root - ${picture}"
      "f /var/lib/AccountsService/users/${user} 0600 root root - [User]\\nIcon=${icons}/${user}\\n"
    ]) cfg);
  };
}
