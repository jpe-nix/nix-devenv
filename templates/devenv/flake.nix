# devenv template — module-based dev environment with services support
#
# Usage:
#   nix flake init -t github:dryvist/nix-devenv?ref=v0#devenv
#   nix develop --impure
{
  description = "Development environment (devenv)";

  inputs = {
    pins.url = "github:jpe-nix/jpe-nix-inputs-pins?ref=v0";
    nixpkgs.follows = "pins/nixpkgs";
    flake-parts.url = "github:hercules-ci/flake-parts";
    devenv = {
      url = "github:cachix/devenv";
      inputs.nixpkgs.follows = "nixpkgs";
    };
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
    inputs@{ flake-parts, devenv, ... }:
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
          devShells.default = devenv.lib.mkShell {
            inherit inputs pkgs;
            modules = [
              {
                devenv.root =
                  let
                    pwd = builtins.getEnv "PWD";
                  in
                  if pwd != "" then pwd else builtins.toString ./.;

                # Add your configuration here
                packages =
                  with pkgs;
                  [
                    jq
                    pre-commit
                  ]
                  ++ config.pre-commit.settings.enabledPackages;

                enterShell = ''
                  ${config.pre-commit.shellHook}
                  echo "Development environment ready"
                '';
              }
            ];
          };
        };
    };
}
