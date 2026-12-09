{ config, lib, pkgs, ... }:

let
  cfg = config.aviuos.graphics.amd;
in
{
  options.aviuos.graphics.amd = {
    enable = lib.mkEnableOption "AMD GPU support (amdgpu kernel driver + Mesa)";

    initrd = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Load amdgpu in the initrd, so KMS comes up on the real display early
        in boot. Without it Plymouth starts on the framebuffer and the screen
        is handed over mid-boot, which flickers back to text.
      '';
    };

    enable32Bit = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "32-bit OpenGL/Vulkan drivers, for Steam, Wine and friends.";
    };

    opencl = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = "ROCm OpenCL runtime. Pulls in a large closure.";
    };

    extraPackages = lib.mkOption {
      type = lib.types.listOf lib.types.package;
      default = [];
      example = lib.literalExpression "[ pkgs.amdvlk ]";
      description = ''
        Extra packages for hardware.graphics.extraPackages. Mesa's RADV
        already provides Vulkan; add pkgs.amdvlk only if you specifically
        need AMD's own driver.
      '';
    };
  };

  config = lib.mkIf cfg.enable {
    # X and Wayland both drive amdgpu through the modesetting driver, so
    # services.xserver.videoDrivers needs no entry here.
    hardware.graphics = {
      enable         = lib.mkDefault true;
      enable32Bit    = lib.mkDefault cfg.enable32Bit;
      extraPackages  = cfg.extraPackages;
    };

    hardware.amdgpu = {
      initrd.enable = lib.mkDefault cfg.initrd;
      opencl.enable = lib.mkDefault cfg.opencl;
    };
  };
}
