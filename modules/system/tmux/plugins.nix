{ pkgs, lib }:

# tmux plugins the aviuos tmux config uses that nixpkgs doesn't have, built
# the same way as pkgs.tmuxPlugins. Pinned to a commit each; to bump one,
# change the rev and set hash = lib.fakeHash, and the build error prints
# the right one (or `nix flake prefetch github:owner/repo`).

let
  plugin = { pluginName, owner, repo, rev, hash, rtpFilePath, date, ... }@args:
    pkgs.tmuxPlugins.mkTmuxPlugin ((removeAttrs args [ "owner" "repo" "rev" "hash" "date" ]) // {
      inherit pluginName rtpFilePath;
      version = "0-unstable-${date}";
      src = pkgs.fetchFromGitHub { inherit owner repo rev hash; };
    });
in
{
  power-zoom = plugin {
    pluginName  = "power-zoom";
    owner       = "jaclu";
    repo        = "tmux-power-zoom";
    rev         = "12057b7a6ad6f1cdee5758f1cd12949d77ba0b5c";
    hash        = "sha256-0QAUJpbvMHShzimmT/P7cvkTciryi0ULkux82vcbKj4=";
    rtpFilePath = "power-zoom.tmux";
    date        = "2026-12-09";
  };

  pomodoro-plus = plugin {
    pluginName  = "pomodoro-plus";
    owner       = "olimorris";
    repo        = "tmux-pomodoro-plus";
    rev         = "f1b76b760157f4521d5c05ec64ac70ecd34cfb46";
    hash        = "sha256-pWnfq2yAy9PkXatxto9eRPczoyrNEpA6l9683Q0gWQA=";
    rtpFilePath = "pomodoro.tmux";
    date        = "2026-12-09";
  };

  autoreload = plugin {
    pluginName  = "autoreload";
    owner       = "b0o";
    repo        = "tmux-autoreload";
    rev         = "e98aa3b74cfd5f2df2be2b5d4aa4ddcc843b2eba";
    hash        = "sha256-9Rk+VJuDqgsjc+gwlhvX6uxUqpxVD1XJdQcsc5s4pU4=";
    rtpFilePath = "tmux-autoreload.tmux";
    date        = "2026-12-09";
  };

  cowboy = plugin {
    pluginName  = "cowboy";
    owner       = "tmux-plugins";
    repo        = "tmux-cowboy";
    rev         = "75702b6d0a866769dd14f3896e9d19f7e0acd4f2";
    hash        = "sha256-KJNsdDLqT2Uzc25U4GLSB2O1SA/PThmDj9Aej5XjmJs=";
    rtpFilePath = "cowboy.tmux";
    date        = "2026-12-09";
  };

  # Keeps a cache of rendered menus in its own directory, which is read-only
  # here; the config turns that off with @menus_use_cache.
  menus = plugin {
    pluginName  = "menus";
    owner       = "jaclu";
    repo        = "tmux-menus";
    rev         = "1943234dcb00b70595dc5662b70651896aa8823e";
    hash        = "sha256-zm5qPZZummJaeSady3Ysntz3iilWH0aNjmEB1gEAiy8=";
    rtpFilePath = "menus.tmux";
    date        = "2026-12-09";
  };

  # Compiles a small helper (pscheck) next to itself on first load, which
  # can't happen in the read-only store, so it's compiled here instead.
  mighty-scroll = plugin {
    pluginName  = "mighty-scroll";
    owner       = "noscript";
    repo        = "tmux-mighty-scroll";
    rev         = "fa5db0718e9e9f7278520ecf63b96b84b0cc57d6";
    hash        = "sha256-F62qF3rGhvSIP5MKamTZHswt8rvuBspRCi2iDjcZuTI=";
    rtpFilePath = "mighty-scroll.tmux";
    date        = "2026-12-09";
    postInstall = ''
      $CC -O3 -std=c99 $target/pscheck.c -o $target/pscheck
      # Newer than the source, so the plugin doesn't try to rebuild it.
      touch $target/pscheck
    '';
  };

  named-snapshot = plugin {
    pluginName  = "named-snapshot";
    owner       = "spywhere";
    repo        = "tmux-named-snapshot";
    rev         = "47615c4984ed79daab947e6d85a192c8d3b113e7";
    hash        = "sha256-UQNsub8id0DlmCNERbfpJ4q6i/QX7CrYjypTfiOlKfM=";
    rtpFilePath = "named-snapshot.tmux";
    date        = "2026-12-09";
  };

  tailscale = plugin {
    pluginName  = "tailscale";
    owner       = "jamesstow";
    repo        = "tmux-tailscale";
    rev         = "6437ab1c0d52615be045d47d597052673e145778";
    hash        = "sha256-M16x0dRwYs3mBFllnZhomfiClrW1lJE2uVEKhRmqMas=";
    rtpFilePath = "tailscale_status.tmux";
    date        = "2026-12-09";
  };
}
