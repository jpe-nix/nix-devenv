{
  description = "OpenTofu infrastructure as code development environment";

  inputs = {
    # Channel pinned once in channels/flake.nix; see channels/flake.nix.
    channels.url = "github:dryvist/nix-devenv?ref=v0&dir=channels";
    nixpkgs.follows = "channels/nixpkgs";
    # Only opentofu is taken from here — see channels/flake.nix for why.
    nixpkgs-unstable.follows = "channels/nixpkgs-unstable";
    homelab-contracts = {
      url = "github:jpe-ansible/homelab-contracts?ref=v5";
      inputs.nixpkgs.follows = "nixpkgs";
    };
  };

  outputs =
    {
      nixpkgs,
      nixpkgs-unstable,
      homelab-contracts,
      ...
    }:
    let
      systems = builtins.filter (system: builtins.elem system nixpkgs-unstable.lib.systems.flakeExposed) [
        "aarch64-darwin"
        "x86_64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];
      forAllSystems =
        f:
        nixpkgs.lib.genAttrs systems (
          system:
          f {
            pkgs = import nixpkgs {
              inherit system;
              config.allowUnfree = true; # Terraform uses BSL license
            };
            pkgsUnstable = import nixpkgs-unstable {
              inherit system;
              config.allowUnfree = true;
            };
          }
        );
    in
    {
      devShells = forAllSystems (
        { pkgs, pkgsUnstable }:
        {
          default = import ./default.nix {
            inherit pkgs pkgsUnstable;
            extraPackages = [
              homelab-contracts.packages.${pkgs.stdenv.hostPlatform.system}.flow-lock
            ];
          };
        }
      );
    };
}
