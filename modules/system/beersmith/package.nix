{ lib
, stdenv
, fetchurl
, dpkg
, autoPatchelfHook
, wrapGAppsHook3
, imagemagick
, webkitgtk_4_1
, gtk3
, libx11
, libsm
, libxkbcommon
, wayland
, nghttp2
, libpsl
, openssl
, zstd
, brotli
, sqlite
, libpng
, zlib
, buildFHSEnv
, writeShellScript
}:

# BeerSmith 4, from its Ubuntu 24.04 .deb (BeerSmith publishes no other Linux
# build). A wxWidgets/GTK 3 app whose data (databases, report templates,
# icons) must be at /usr/share/BeerSmith4: it doesn't look anywhere else
# ("LoadSqlResources: Can't open resource database file"). So the patched
# app is run in an FHS environment, where /usr/share holds its files.
let
unwrapped = stdenv.mkDerivation (finalAttrs: {
  pname = "beersmith-unwrapped";
  version = "4.0.22";

  src = fetchurl {
    url = "https://beersmith4.s3.us-east-1.amazonaws.com/BeerSmith-${finalAttrs.version}_amd64.deb";
    hash = "sha256-9CvP88R9N+V97n6ma/0fVACW8LyZ4TNWjPY2xGF4gdg=";
  };

  nativeBuildInputs = [ dpkg autoPatchelfHook wrapGAppsHook3 imagemagick ];

  buildInputs = [
    webkitgtk_4_1 gtk3 libx11 libsm libxkbcommon wayland
    nghttp2 libpsl openssl zstd brotli sqlite libpng zlib
    stdenv.cc.cc.lib
  ];

  unpackPhase = ''
    runHook preUnpack
    dpkg-deb -x $src .
    runHook postUnpack
  '';

  installPhase = ''
    runHook preInstall

    install -Dm755 usr/bin/beersmith4 $out/bin/beersmith4
    mkdir -p $out/share
    cp -r usr/share/BeerSmith4 $out/share/

    install -Dm644 usr/share/applications/beersmith4.desktop $out/share/applications/beersmith4.desktop
    substituteInPlace $out/share/applications/beersmith4.desktop \
      --replace-fail "Exec=/usr/bin/beersmith4" "Exec=beersmith4" \
      --replace-fail "Name=BeerSmith4" "Name=BeerSmith 4"

    # The .deb only has a Windows .ico; take its largest image for the menu.
    mkdir -p $out/share/icons/hicolor/256x256/apps
    magick "usr/share/BeerSmith4/BeerSmith.ico[-1]" -resize 256x256 \
      $out/share/icons/hicolor/256x256/apps/beersmith4.png

    runHook postInstall
  '';

  meta = {
    description = "Home brewing recipe software for beer, mead, wine and cider";
    homepage = "https://beersmith.com";
    license = lib.licenses.unfree;
    sourceProvenance = [ lib.sourceTypes.binaryNativeCode ];
    platforms = [ "x86_64-linux" ];
    mainProgram = "beersmith4";
  };
});
in
buildFHSEnv {
  pname = "beersmith";
  inherit (unwrapped) version meta;

  # Its share/ becomes /usr/share inside the environment.
  targetPkgs = _: [ unwrapped ];

  # BeerSmith copies DefRecipe.sqlite from /usr/share into ~/.beersmith4 on
  # first run, and the copy keeps the store's read-only mode, so its schema
  # upgrade then fails ("attempt to write a readonly database"). Seed a
  # writable copy first, and make anything already there writable.
  runScript = writeShellScript "beersmith-launch" ''
    data="$HOME/.beersmith4"
    mkdir -p "$data"
    [ -e "$data/DefRecipe.sqlite" ] || install -m 644 /usr/share/BeerSmith4/DefRecipe.sqlite "$data/"
    chmod -R u+w "$data" 2>/dev/null || true
    # Under XWayland: on GTK's Wayland backend, wxWidgets' mouse capture
    # misbehaves ("Destroying window before releasing mouse capture: this
    # will result in a crash later"). GDK_BACKEND=wayland overrides.
    export GDK_BACKEND="''${GDK_BACKEND:-x11}"
    exec beersmith4 "$@"
  '';

  extraInstallCommands = ''
    ln -s $out/bin/beersmith $out/bin/beersmith4
    mkdir -p $out/share
    cp -r ${unwrapped}/share/applications ${unwrapped}/share/icons $out/share/
  '';

  passthru = { inherit unwrapped; };
}
