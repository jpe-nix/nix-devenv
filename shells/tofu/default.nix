# OpenTofu Infrastructure as Code Shell
#
# Local authoring and validation tools for OpenTofu configurations executed by
# Terrakube.
#
# NOTE: Caller must pass pkgs with config.allowUnfree = true for Terraform's BSL license.
#
# `pkgsUnstable` supplies opentofu alone and defaults to `pkgs`, so importing
# this file the old way still evaluates — it just gives you the stable version.
{
  pkgs,
  pkgsUnstable ? pkgs,
  extraPackages ? [ ],
}:
let
  awsShell = import ../aws/default.nix { inherit pkgs; };
in
pkgs.mkShell {
  inputsFrom = [ awsShell ];
  buildInputs =
    with pkgs;
    [
      # === Infrastructure as Code ===
      terraform
      # Unstable, not the stable channel. Terrakube workspaces declare a version
      # constraint, and the CLI enforces it on any command that touches state
      # LOCALLY — `state rm`, `state mv`, `taint`. Plans and applies run remotely
      # and never noticed, so the shell looked fine right up until someone needed
      # to correct state, and then the only offered way forward was
      # `-ignore-remote-version`, which its own error text says may leave the
      # workspace unusable. Stable carried 1.11.8 against a `~> 1.12.0`
      # constraint. Drop this override once the stable channel catches up.
      pkgsUnstable.opentofu
      terraform-docs
      tflint

      # === Security & Compliance ===
      # checkov and terrascan removed: checkov is broken in nixpkgs
      # (pycep-parser fails to build with uv_build backend). Both hooks are
      # also disabled in terraform-proxmox .pre-commit-config.yaml. Re-add
      # when the upstream nixpkgs pycep-parser derivation is fixed.
      tfsec
      trivy

      # === Secrets Management ===
      sops
      age
      openbao

      # === Development ===
      python3

      # === Utilities ===
      jq
      yq
      pre-commit
      # NOTE: awscli2 + aws-vault inherited from awsShell via inputsFrom
    ]
    ++ extraPackages;

  # Terrakube backend coordinates come from the environment: TF_CLOUD_HOSTNAME
  # and TF_CLOUD_ORGANIZATION. When either is unset and TF_CLOUD_ENV_CMD is
  # set, the shell runs that command, which prints the hostname and then the
  # organization, one per line. An empty result fails here rather than later
  # as OpenTofu's "organization must be set", which names a config field
  # instead of the missing value. Offline validation (`tofu init
  # -backend=false && tofu validate`) is the only supported reason to continue
  # without them, and it must be asked for. A shell with neither the values nor
  # the command still opens and says so.
  shellHook = ''
    # Keyed on the remote, not the checkout path: every clone and linked
    # worktree of a repo shares one workspace wherever it sits on disk.
    if _remote="$(git config --get remote.origin.url 2>/dev/null)"; then
      TF_WORKSPACE="$(basename -s .git "$_remote")"
      export TF_WORKSPACE
    elif _gitdir="$(git rev-parse --path-format=absolute --git-common-dir 2>/dev/null)"; then
      TF_WORKSPACE="$(basename "$(dirname "$_gitdir")")"
      export TF_WORKSPACE
    fi
    unset _remote _gitdir
    if [ -z "''${TERRAKUBE_ENV_OPTIONAL:-}" ]; then
      if [ -n "''${TF_CLOUD_HOSTNAME:-}" ] && [ -n "''${TF_CLOUD_ORGANIZATION:-}" ]; then
        export TF_CLOUD_HOSTNAME TF_CLOUD_ORGANIZATION
      elif [ -n "''${TF_CLOUD_ENV_CMD:-}" ]; then
        # The command may carry its own arguments.
        read -ra _tf_cloud_cmd <<<"$TF_CLOUD_ENV_CMD"
        { read -r TF_CLOUD_HOSTNAME; read -r TF_CLOUD_ORGANIZATION; } < <("''${_tf_cloud_cmd[@]}")
        unset _tf_cloud_cmd
        if [ -z "''${TF_CLOUD_HOSTNAME:-}" ] || [ -z "''${TF_CLOUD_ORGANIZATION:-}" ]; then
          echo "tofu shell: TF_CLOUD_ENV_CMD printed no Terrakube backend coordinates; TERRAKUBE_ENV_OPTIONAL=1 for offline validate only" >&2
          exit 1
        fi
        export TF_CLOUD_HOSTNAME TF_CLOUD_ORGANIZATION
      else
        echo "tofu shell: TF_CLOUD_HOSTNAME and TF_CLOUD_ORGANIZATION are not set." >&2
        echo "  - Set them in the environment, or" >&2
        echo "  - set TF_CLOUD_ENV_CMD to a command that prints them, one per line." >&2
        echo "  - Offline validate only: TERRAKUBE_ENV_OPTIONAL=1" >&2
        echo "tofu shell: continuing without Terrakube backend coordinates." >&2
      fi
    fi
    # OpenTofu reads a host's API token from TF_TOKEN_<host>: "." becomes "_" and "-" becomes "__".
    if [ -n "''${TERRAKUBE_TOKEN:-}" ] && [ -n "''${TF_CLOUD_HOSTNAME:-}" ]; then
      _tf_token_var="TF_TOKEN_$(printf '%s' "$TF_CLOUD_HOSTNAME" | sed 's/-/__/g; s/\./_/g')"
      export "$_tf_token_var=$TERRAKUBE_TOKEN"
      unset _tf_token_var
    fi
    if [ -z "''${DIRENV_IN_ENVRC:-}" ]; then
      echo "═══════════════════════════════════════════════════════════════"
      echo "OpenTofu Infrastructure as Code Environment"
      echo "═══════════════════════════════════════════════════════════════"
      echo ""
      echo "Infrastructure as Code:"
      echo "  - terraform: $(terraform version -json 2>/dev/null | jq -r '.terraform_version' 2>/dev/null || terraform version | head -1)"
      echo "  - opentofu: $(tofu version 2>/dev/null | head -1)"
      echo ""
      echo "Security & Compliance:"
      echo "  - tfsec: $(tfsec --version 2>/dev/null)"
      echo ""
      echo "Secrets Management:"
      echo "  - sops: $(sops --version --check-for-updates 2>/dev/null)"
      echo "  - age: $(age --version 2>/dev/null)"
      echo ""
      echo "Cloud:"
      echo "  - aws-cli: $(aws --version 2>/dev/null)"
      echo ""
      echo "Getting Started:"
      echo "  1. Author and validate locally with OpenTofu"
      echo "  2. Run plans and applies in Terrakube"
      echo "  3. Setup pre-commit hooks: pre-commit install"
      echo ""
    fi
  '';
}
