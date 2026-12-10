{ ... }:

# Home-manager config for this machine's user. Empty on purpose: add your own
# programs and dotfiles here.

let
  u = builtins.fromJSON (builtins.readFile ./user.json);
in
{
  home = {
    username      = u.username;
    homeDirectory = "/home/${u.username}";
    stateVersion  = u.stateVersion;
  };
}
