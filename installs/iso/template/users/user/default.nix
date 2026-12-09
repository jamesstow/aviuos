{ ... }:

# Home-manager config for this machine's user. Empty on purpose: add your own
# programs and dotfiles here.

let
  m = builtins.fromJSON (builtins.readFile ../../machine.json);
in
{
  home = {
    username      = m.username;
    homeDirectory = "/home/${m.username}";
    stateVersion  = m.stateVersion;
  };
}
