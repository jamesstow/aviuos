{ config, lib, ... }:

# The system account. Its password is not set here: the installer sets it in
# /etc/shadow, and `passwd` changes it as usual.
#
# If a GitHub account was given at install, its profile picture (avatar.png)
# is the account picture, and its public SSH keys (github.keys) can log in
# over SSH (when the machine runs an SSH server). Delete either file to stop
# using it.

let
  u = builtins.fromJSON (builtins.readFile ./user.json);
in
lib.mkIf (config.aviuos.allowedUsers ? ${u.username}) {
  users.users.${u.username} = {
    isNormalUser = true;
    description  = u.fullname;
    extraGroups  = [ "wheel" "networkmanager" "audio" "video" "libvirtd" ];
    openssh.authorizedKeys.keyFiles = lib.optional (builtins.pathExists ./github.keys) ./github.keys;
  };

  aviuos.userPictures = lib.optionalAttrs (builtins.pathExists ./avatar.png) {
    ${u.username} = ./avatar.png;
  };
}
