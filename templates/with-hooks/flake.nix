# with-hooks template — dev environment + org-wide pre-commit hooks
#
# Usage:
#   nix flake init -t github:dryvist/nix-devenv?ref=v0#with-hooks
#   direnv allow              # picks up the devShell
#   pre-commit install        # done by git-hooks.nix shellHook automatically
#
# Picks ONE profile from nix-devenv's flakeModules. Profiles available:
#
#   base       — file hygiene + markdownlint + zizmor + treefmt (default)
#   nix        — alias for base; covers deadnix/statix via file-glob
#   markdown   — alias for base
#   docs       — Markdown/MDX docs: hygiene-core + markdownlint (.md/.mdx),
#                NO treefmt/prettier (won't reformat authored prose)
#   terraform  — base + terraform-format/validate + tflint
#   ansible    — base + ansible-lint + yamllint (canonical configs from JacobPEvans/.github)
#   python     — base + ruff + ruff-format + mypy
#
# Swap `base` below for the matching profile, then `direnv reload`.
#
# Hook ids versus the shared base set (precommit/templates/base.yaml): the
# git-hooks.nix attribute names check-merge-conflicts, trim-trailing-whitespace
# and detect-private-keys stand in for the shared ids check-merge-conflict,
# trailing-whitespace and detect-private-key. deadnix and statix are extra.
{
  description = "Development environment with org-wide pre-commit hooks";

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
    inputs@{ flake-parts, nix-devenv, ... }:
    flake-parts.lib.mkFlake { inherit inputs; } {
      systems = [
        "aarch64-darwin"
        "x86_64-darwin"
        "x86_64-linux"
        "aarch64-linux"
      ];

      imports = [ nix-devenv.flakeModules.base ];

      perSystem =
        { pkgs, ... }:
        {
          devShells.default = pkgs.mkShell {
            packages = with pkgs; [
              pre-commit
            ];
          };
        };
    };
}
