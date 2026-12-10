{ config, ... }:

# The bridge from the NixOS-side `aviuos` options into home-manager modules.
#
# specialArgs are flat function arguments and can't be dotted, so the whole
# namespace is handed over as one `aviuos` attrset. Home-manager modules take
# { aviuos, ... } and read aviuos.theme.*, aviuos.icons.*, and so on.
#
# It all lives in this one file deliberately: home-manager.extraSpecialArgs is
# types.attrs, which merges shallowly (`//`), so two modules each defining
# extraSpecialArgs.aviuos.* would clobber one another rather than combine.
# One definition, assembled from config, has no such problem.
#
# Deliberately not gated on any `enable`: consumers do their own
# `lib.mkIf aviuos.theme.enable`, so the argument must always exist.

{
  home-manager.extraSpecialArgs.aviuos = {
    theme = {
      inherit (config.aviuos.theme) enable screenLock suspendOnIdle;

      # The flake's own logo (assets/logo.png, discovered by modules/assets.nix),
      # for home-manager modules that need to draw it (e.g. a Plasma splash).
      logo = config.aviuos.assets.logo.path;
    };

    icons = {
      inherit (config.aviuos.icons) enable kickoff launcherIcon names theme themeName;
    };

    # The desktop's app store ({ name, package, desktopFile }) or null, so
    # desktop config can pin "the app store" without naming Discover.
    appstore = {
      inherit (config.aviuos.appstore) frontend;
    };

    # The selected browser ({ name, title, desktopFile }) or null
    # (features/browsers), so desktop config can use "the browser".
    browser = config.aviuos.browser;

    # .desktop files to pin to the taskbar, in order (modules/system/launchers).
    launchers = config.aviuos.launchers;

    # `plasma` is the question home-manager modules actually ask ("should I
    # write Plasma config?"), so it's answered here rather than re-derived from
    # the session name at each use site.
    windowManager = {
      inherit (config.aviuos.windowManager) session;
      plasma = config.aviuos.windowManager.session == "plasma6";
    };
  };
}
