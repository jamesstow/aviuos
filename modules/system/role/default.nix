{ lib, ... }:

# The machine's role (job, purpose), as chosen in the installer when it
# offers roles (aviuos.installer.roles) and recorded in the machine's
# features.nix. aviuos gives it no meaning of its own: a flake built on
# aviuos sets defaults by it (e.g. which apps a DevOps machine gets).
{
  options.aviuos.role = lib.mkOption {
    type        = lib.types.nullOr lib.types.str;
    default     = null;
    description = "The machine's role, for a flake built on aviuos to tailor its defaults to; null for none.";
    example     = "developer";
  };
}
