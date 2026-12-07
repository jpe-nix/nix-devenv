{
  # Single source of truth for the nixpkgs channel used by every shell in this
  # repo. nix forbids referencing a variable in `inputs` (input URLs must be
  # string literals), so the "define once, inherit everywhere" pattern is this
  # tiny pin flake: each shells/<name>/flake.nix declares
  #   channels.url = "github:dryvist/nix-devenv?ref=v0&dir=channels";
  #   nixpkgs.follows = "channels/nixpkgs";
  # and the root flake follows it too. Bumping the channel is a one-line edit
  # here, publication, and lockfile-only relocks in the followers (Renovate-able).
  description = "Single source of truth for the nixpkgs channel in nix-devenv.";

  # Channel branch = the intended major-version pin. Renovate owns lockfile
  # updates through the shared Nix preset; do not edit flake.lock by hand.
  inputs = {
    pins.url = "github:jpe-nix/jpe-nix-inputs-pins?ref=v0";
    nixpkgs.follows = "pins/nixpkgs";
    nixpkgs-unstable.follows = "pins/nixpkgs-unstable";
  };

  # Escape hatch for tools whose usable version outruns the stable channel.
  # A stable branch cannot cross a release boundary, so when a tool on it is
  # too old to do its job, waiting for the next release is the only other
  # option — six months, in the worst case.
  #
  # Use it for INDIVIDUAL PACKAGES, never for a whole shell. Every package
  # taken from here trades reproducibility for currency, so each one should be
  # able to point at the thing that broke without it. Today: opentofu in
  # shells/tofu, because Terrakube workspaces require ~> 1.12.0 and the stable
  # channel carries 1.11.8, which fails every local state command.
  # No outputs are needed: followers reference the `nixpkgs` INPUT via `follows`,
  # not an output. This flake exists purely to own the channel pin + its lock.
  outputs = _: { };
}
