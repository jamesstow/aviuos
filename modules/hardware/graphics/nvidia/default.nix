{ config, lib, pkgs, ... }:

let
  cfg = config.aviuos.graphics.nvidia;
in
{
  options.aviuos.graphics.nvidia = {
    enable = lib.mkEnableOption "NVIDIA proprietary driver";

    open = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = ''
        Use the open-source kernel modules. Correct for Turing (RTX 20xx) and
        newer; set false for Maxwell/Pascal and older, which the open modules
        do not support.
      '';
    };

    modesetting = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Required for Wayland, and for a flicker-free console handoff.";
    };

    powerManagement = lib.mkOption {
      type = lib.types.bool;
      default = false;
      description = ''
        Preserve video memory across suspend/resume. Fixes corruption after
        wake on some laptops, but is itself a source of resume hangs — hence
        off by default.
      '';
    };

    nvidiaSettings = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "Install the nvidia-settings GUI.";
    };

    enable32Bit = lib.mkOption {
      type = lib.types.bool;
      default = true;
      description = "32-bit OpenGL/Vulkan drivers, for Steam, Wine and friends.";
    };

    package = lib.mkOption {
      type = lib.types.package;
      default = config.boot.kernelPackages.nvidiaPackages.stable;
      defaultText = lib.literalExpression "config.boot.kernelPackages.nvidiaPackages.stable";
      description = "Driver package — e.g. nvidiaPackages.beta or .production.";
    };

    prime = {
      sync = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          PRIME sync: the NVIDIA GPU renders everything and the iGPU just
          drives the panel. Always on, so no battery saving. Needs
          nvidiaBusId plus one of intelBusId / amdgpuBusId.
        '';
      };

      offload = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          PRIME offload: the iGPU drives the desktop and the NVIDIA GPU is
          powered down until something is launched with nvidia-offload.
          Mutually exclusive with sync.
        '';
      };

      nvidiaBusId = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "PCI:1:0:0";
        description = "Bus ID of the NVIDIA GPU, from `lspci -D | grep -E 'VGA|3D'`.";
      };

      intelBusId = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "PCI:0:2:0";
        description = "Bus ID of the Intel iGPU, if that is the other GPU.";
      };

      amdgpuBusId = lib.mkOption {
        type = lib.types.nullOr lib.types.str;
        default = null;
        example = "PCI:5:0:0";
        description = "Bus ID of the AMD iGPU, if that is the other GPU.";
      };
    };
  };

  config = lib.mkIf cfg.enable {
    assertions = [
      {
        assertion = !(cfg.prime.sync && cfg.prime.offload);
        message = "graphics.nvidia: prime.sync and prime.offload are mutually exclusive — pick one.";
      }
      {
        assertion = (cfg.prime.sync || cfg.prime.offload)
          -> (cfg.prime.nvidiaBusId != null
              && (cfg.prime.intelBusId != null || cfg.prime.amdgpuBusId != null));
        message = ''
          graphics.nvidia: PRIME needs prime.nvidiaBusId and one of
          prime.intelBusId / prime.amdgpuBusId. Find them with
          `lspci -D | grep -E 'VGA|3D'`.
        '';
      }
    ];

    # A list, so this coexists with any other GPU module on the machine.
    services.xserver.videoDrivers = [ "nvidia" ];

    hardware.graphics = {
      enable      = lib.mkDefault true;
      enable32Bit = lib.mkDefault cfg.enable32Bit;
    };

    hardware.nvidia = {
      open                   = lib.mkDefault cfg.open;
      modesetting.enable     = lib.mkDefault cfg.modesetting;
      powerManagement.enable = lib.mkDefault cfg.powerManagement;
      nvidiaSettings         = lib.mkDefault cfg.nvidiaSettings;
      package                = lib.mkDefault cfg.package;

      prime =
        { sync.enable = cfg.prime.sync; }
        // lib.optionalAttrs cfg.prime.offload {
             offload = { enable = true; enableOffloadCmd = true; };
           }
        // lib.optionalAttrs (cfg.prime.nvidiaBusId != null) {
             nvidiaBusId = cfg.prime.nvidiaBusId;
           }
        // lib.optionalAttrs (cfg.prime.intelBusId != null) {
             intelBusId = cfg.prime.intelBusId;
           }
        // lib.optionalAttrs (cfg.prime.amdgpuBusId != null) {
             amdgpuBusId = cfg.prime.amdgpuBusId;
           };
    };
  };
}
