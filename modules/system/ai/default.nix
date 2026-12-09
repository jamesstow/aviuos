{ config, pkgs, lib, ... }:

let
  cfg = config.aviuos.ai;
in
{
  options.aviuos.ai = {
    enable = lib.mkEnableOption "AI inference and development tools";

    claude = lib.mkOption {
      type        = lib.types.bool;
      default     = true;
      description = "Install the claude cli";
    };

    opencode = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = "Install the opencode cli";
    };

    aider = lib.mkOption {
      type        = lib.types.bool;
      default     = false;
      description = "Install the aider cli";
    };
  };

  config = lib.mkIf cfg.enable {
    environment.systemPackages = with pkgs; [
      #vllm  
    ]
    ++ lib.optionals cfg.claude [claude-code]
    ++ lib.optionals cfg.aider [aider-chat-full]
    ++ lib.optionals cfg.opencode [opencode]
    ;
  };
}
