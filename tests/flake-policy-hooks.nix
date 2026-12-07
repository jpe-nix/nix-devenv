{ pkgs, hooks }:
let
  releaseHook = hooks.nix-release-literal;
  enterpriseRefHook = hooks.enterprise-flake-ref;
  releasePattern = builtins.toJSON releaseHook.entry;
  enterpriseRefPattern = builtins.toJSON enterpriseRefHook.entry;
in
assert releaseHook.enable;
assert releaseHook.language == "pygrep";
assert releaseHook.files == "\\.nix$";
assert enterpriseRefHook.enable;
assert enterpriseRefHook.language == "pygrep";
assert enterpriseRefHook.files == "\\.nix$";
pkgs.runCommand "flake-policy-hooks-selftest"
  {
    nativeBuildInputs = [ pkgs.python3 ];
  }
  ''
    set -euo pipefail
    ${pkgs.python3}/bin/python3 <<'PY'
    from pathlib import Path
    import re

    release_literal = re.compile(${releasePattern})
    enterprise_ref = re.compile(${enterpriseRefPattern})

    def check_fixture(name, pattern, content, should_match):
        fixture = Path(name + ".nix")
        fixture.write_text(content)
        matched = pattern.search(fixture.read_text()) is not None
        if matched != should_match:
            expected = "match" if should_match else "pass"
            actual = "match" if matched else "pass"
            raise SystemExit(
                f"{name}: expected {expected}, got {actual}; "
                f"pattern={pattern.pattern!r}; content={fixture.read_text()!r}"
            )
        print(f"passed: {name} ({'reject' if should_match else 'allow'})")

    check_fixture(
        "release-positive",
        release_literal,
        'inputs.nixpkgs.url = "github:NixOS/nixpkgs";',
        False,
    )
    check_fixture(
        "release-negative",
        release_literal,
        'inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixos-' + '26.11";',
        True,
    )

    internal = "github:" + "jpe-nix" + "/" + "nix-ai"
    check_fixture(
        "enterprise-ref-positive",
        enterprise_ref,
        'inputs.nix-ai.url = "' + internal + "?ref=v8" + '";',
        False,
    )
    for name, invalid_ref in (
        ("enterprise-ref-exact-tag", "?ref=v8." + "68.0"),
        ("enterprise-ref-rev", "?ref=v8&" + "rev=" + "a" * 40),
        ("enterprise-ref-branch", "?ref=" + "main"),
        ("enterprise-ref-sha", "/" + "a" * 40),
        ("enterprise-ref-unpinned", ""),
    ):
        check_fixture(
            name,
            enterprise_ref,
            'inputs.nix-ai.url = "' + internal + invalid_ref + '";',
            True,
        )
    PY
    touch "$out"
  ''
