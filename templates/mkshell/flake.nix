# mkShell template — lightweight dev environment with org-wide pre-commit hooks
#
# Usage:
#   nix flake init -t github:dryvist/nix-devenv?ref=v0#mkshell
#   nix develop
{
  description = "Development environment";

  inputs = {
    pins.url = "github:jpe-nix/jpe-nix-inputs-pins?ref=v0";
    nixpkgs.follows = "pins/nixpkgs";
    flake-parts.url = "github:hercules-ci/flake-parts";
    nix-devenv = {
      url = "github:dryvist/nix-devenv?ref=v0";
      inputs = {
        nixpkgs.follows = "nixpkgs";
        channels.inputs.nixpkgs.follows = "pins/nixpkgs";
        channels.inputs.nixpkgs-unstable.follows = "pins/nixpkgs-unstable";
      };
    };
  };

  outputs =
    inputs@{ flake-parts, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];

      # Org-wide pre-commit hook set. The module wires git-hooks.nix and
      # installs the hooks when the shell is entered.
      imports = [ inputs.nix-devenv.flakeModules.base ];

      perSystem =
        { config, pkgs, ... }:
        {
          devShells.default = pkgs.mkShell {
            inputsFrom = [ config.pre-commit.devShell ];
            buildInputs = with pkgs; [
              # Add your packages here
              jq
            ];

            shellHook = ''
              if [ -z "''${DIRENV_IN_ENVRC:-}" ]; then
                echo "Development environment ready"
              fi
            '';
          };
        };
    };
}
