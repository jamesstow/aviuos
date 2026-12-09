{ config, lib, ... }:

# The system account. Its password is not set here: the installer sets it in
# /etc/shadow, and `passwd` changes it as usual.

let
  m = builtins.fromJSON (builtins.readFile ../../machine.json);
in
lib.mkIf (config.aviuos.allowedUsers ? ${m.username}) {
  users.users.${m.username} = {
    isNormalUser = true;
    description  = m.fullname;
    extraGroups  = [ "wheel" "networkmanager" "audio" "video" "libvirtd" ];
  };
}
