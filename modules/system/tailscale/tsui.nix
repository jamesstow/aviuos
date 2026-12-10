{ lib, buildGoModule, fetchFromGitHub, libx11, makeWrapper }:

# tsui, a terminal UI for Tailscale (github.com/neuralinkcorp/tsui), built
# here rather than taken from its own flake, whose old nixpkgs idioms printed
# deprecation warnings on every rebuild. To update: bump version and set
# hash and vendorHash to lib.fakeHash; the build errors print the right ones.

buildGoModule rec {
  pname   = "tsui";
  version = "0.2.0";

  src = fetchFromGitHub {
    owner = "neuralinkcorp";
    repo  = "tsui";
    rev   = "v${version}";
    hash  = "sha256-DVkiZc+7XNgj47T1uZg6bnfoMw+0dP4+72AxfCYKcL4=";
  };

  vendorHash = "sha256-FIbkPE5KQ4w7Tc7kISQ7ZYFZAoMNGiVlFWzt8BPCf+A=";

  ldflags = [ "-s" "-w" "-X main.Version=${version}" ];

  # The clipboard opens libX11 at runtime.
  buildInputs       = [ libx11 ];
  nativeBuildInputs = [ makeWrapper ];
  postFixup = ''
    wrapProgram $out/bin/tsui --prefix LD_LIBRARY_PATH : ${lib.makeLibraryPath [ libx11 ]}
  '';

  meta = {
    description = "Terminal UI for Tailscale";
    homepage    = "https://github.com/neuralinkcorp/tsui";
    license     = lib.licenses.mit;
    mainProgram = "tsui";
    platforms   = lib.platforms.linux;
  };
}
