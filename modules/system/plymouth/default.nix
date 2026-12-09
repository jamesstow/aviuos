{ config, lib, pkgs, ... }:

let
  cfg = config.aviuos.plymouth;

  # Stylix's Plymouth theme blits the logo at its native pixel size, centred —
  # its theme script only ever reads logo.image.GetWidth() — so the only way to
  # change how big it looks on screen is to scale the file itself.
  logo =
    if cfg.logo == null || cfg.logoScale == 100 then
      cfg.logo
    else
      pkgs.runCommand "plymouth-logo-${toString cfg.logoScale}pct.png"
        { nativeBuildInputs = [ pkgs.imagemagick ]; }
        ''
          magick ${cfg.logo} -resize ${toString cfg.logoScale}% $out
        '';

  # The pulsing splash (cfg.pulse): the logo centred on the theme's
  # background, its opacity easing between 100% and cfg.pulseMinOpacity so
  # it's obvious the machine is still working. Otherwise it is Stylix's
  # Plymouth theme: the same colours, and the same password (LUKS), question
  # and message handling, re-done here because Stylix's can only spin the
  # logo or hold it still.
  stylixOn = config.stylix.enable or false;
  bg = if stylixOn
    then with config.lib.stylix.colors; "${base00-dec-r}, ${base00-dec-g}, ${base00-dec-b}"
    else "0, 0, 0";
  fg = if stylixOn
    then with config.lib.stylix.colors; "${base05-dec-r}, ${base05-dec-g}, ${base05-dec-b}"
    else "1, 1, 1";

  pulseScript = pkgs.writeText "aviuos.script" ''
    center_x   = Window.GetWidth() / 2;
    center_y   = Window.GetHeight() / 2;
    baseline_y = Window.GetHeight() * 0.9;
    message_y  = Window.GetHeight() * 0.75;

    Window.SetBackgroundTopColor(${bg});
    Window.SetBackgroundBottomColor(${bg});

    logo.image  = Image("logo.png");
    logo.sprite = Sprite(logo.image);
    logo.sprite.SetPosition(center_x - logo.image.GetWidth() / 2,
                            center_y - logo.image.GetHeight() / 2, 1);

    # Plymouth calls the refresh function about 50 times a second; one
    # cosine period over pulse_frames frames, starting fully opaque.
    pulse_frames = ${toString (cfg.pulsePeriod * 50 / 1000)};
    pulse_mid    = (1 + ${toString cfg.pulseMinOpacity}) / 2;
    pulse_amp    = (1 - ${toString cfg.pulseMinOpacity}) / 2;
    frame = 0;
    prompt = null; bullets = null; question = null; answer = null; message = null;

    fun refresh_callback () {
      global.frame = (frame + 1) % pulse_frames;
      logo.sprite.SetOpacity(pulse_mid + pulse_amp * Math.Cos(2 * Math.Pi * frame / pulse_frames));
    }
    Plymouth.SetRefreshFunction(refresh_callback);

    fun centred_text (text, y) {
      t.image  = Image.Text(text, ${fg});
      t.sprite = Sprite(t.image);
      t.sprite.SetPosition(center_x - t.image.GetWidth() / 2, y, 1);
      return t;
    }

    bullet.image = Image.Text("•", ${fg});

    fun password_callback (prompt_text, bullet_count) {
      global.prompt = centred_text(prompt_text, baseline_y - bullet.image.GetHeight() * 2);
      start_x = center_x - bullet_count * bullet.image.GetWidth() / 2;
      global.bullets = null;
      for (i = 0; i < bullet_count; i++) {
        global.bullets[i].sprite = Sprite(bullet.image);
        global.bullets[i].sprite.SetPosition(start_x + i * bullet.image.GetWidth(),
                                      baseline_y + bullet.image.GetHeight(), 1);
      }
    }
    Plymouth.SetDisplayPasswordFunction(password_callback);

    fun question_callback (prompt_text, entry) {
      global.question = centred_text(prompt_text, baseline_y - bullet.image.GetHeight() * 2);
      global.answer   = centred_text(entry, baseline_y + bullet.image.GetHeight());
    }
    Plymouth.SetDisplayQuestionFunction(question_callback);

    fun message_callback (text) {
      global.message = centred_text(text, message_y);
    }
    Plymouth.SetMessageFunction(message_callback);

    fun normal_callback () {
      global.prompt = null; global.bullets = null; global.question = null;
      global.answer = null; global.message = null;
    }
    Plymouth.SetDisplayNormalFunction(normal_callback);
  '';

  pulseTheme = pkgs.runCommand "aviuos-plymouth-theme" { } ''
    dir=$out/share/plymouth/themes/aviuos
    mkdir -p $dir
    cp ${logo} $dir/logo.png
    cp ${pulseScript} $dir/aviuos.script
    cat > $dir/aviuos.plymouth <<EOF
    [Plymouth Theme]
    Name=aviuos
    ModuleName=script

    [script]
    ImageDir=$dir
    ScriptFile=$dir/aviuos.script
    EOF
  '';

  pulsing = cfg.pulse && cfg.logo != null;
in
{
  options.aviuos.plymouth = {
    enable = lib.mkEnableOption "themed Plymouth boot splash";

    theme = lib.mkOption {
      type        = lib.types.str;
      default     = "bgrt";
      description = "Plymouth theme name. Must match a theme provided by themePackage. Ignored where Stylix's Plymouth target is enabled.";
    };

    themePackage = lib.mkOption {
      type        = lib.types.nullOr lib.types.package;
      default     = null;
      description = "Package that provides the theme. Null uses Plymouth's built-in themes.";
      example     = "pkgs.catppuccin-plymouth";
    };

    logo = lib.mkOption {
      type        = lib.types.nullOr lib.types.path;
      default     = null;
      description = "Optional PNG logo to overlay on the splash. Useful for corporate branding.";
    };

    logoScale = lib.mkOption {
      type        = lib.types.ints.between 1 100;
      default     = 100;
      description = ''
        Logo size as a percentage of the source image. Plymouth draws the logo
        at its native pixel size, so this is the knob for how big it appears:
        assets/logo.png is 1678x937, which fills a third of a 2560-wide screen
        untouched.
      '';
      example     = 25;
    };

    pulse = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = ''
        Fade the logo in and out while booting, so it's obvious the machine
        isn't stuck. Uses this module's own Plymouth theme in place of
        Stylix's. Needs a logo.
      '';
    };

    pulseMinOpacity = lib.mkOption {
      type        = lib.types.numbers.between 0 1;
      default     = 0.6;
      description = "Opacity at the faintest point of the pulse (1 is solid).";
    };

    pulsePeriod = lib.mkOption {
      type        = lib.types.ints.positive;
      default     = 2400;
      description = "Length of one fade out and back in, in milliseconds.";
    };
  };

  config = lib.mkIf cfg.enable {
    # Stylix's Plymouth target (on wherever Stylix is) sets its own theme, which
    # wins over this default; hand it our logo so the logo still shows.
    # With pulse on, this module's own theme replaces Stylix's.
    stylix.targets.plymouth = if pulsing then { enable = false; }
      else lib.mkIf (cfg.logo != null) {
        logo         = logo;
        logoAnimated = lib.mkDefault false;
      };

    boot.plymouth = {
      enable        = true;
      theme         = if pulsing then "aviuos" else lib.mkDefault cfg.theme;
      themePackages = lib.optional pulsing pulseTheme
        ++ lib.optional (cfg.themePackage != null) cfg.themePackage;
    } // lib.optionalAttrs (cfg.logo != null) {
      logo = logo;
    };

    # Plymouth renders before the root filesystem is mounted, which needs the
    # systemd initrd. There's nothing to enable for it as of 26.11: the
    # scripted initrd was removed, taking boot.initrd.systemd.enable and
    # boot.initrd.verbose with it, so the systemd initrd is the only one left.

    # Keep kernel and systemd messages off the console so they don't draw over
    # (or replace) the splash.
    boot.consoleLogLevel = lib.mkDefault 3;
    boot.kernelParams    = [ "quiet" "udev.log_level=3" "systemd.show_status=auto" ];
  };
}
