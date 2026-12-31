# Ansible Configuration Management Shell
#
# Minimal Ansible-only environment for configuration management repositories.
# No Terraform/Packer overhead - focused on Ansible, linting, and testing.
{
  pkgs,
  extraPackages ? [ ],
  extraPythonPackages ? (_: [ ]),
}:
let
  # One python env carrying ansible AND its library deps. Ansible executes
  # implicit-localhost modules with its own sys.executable — a separate
  # python3.withPackages env on PATH is invisible to those tasks, so
  # amazon.aws (S3 inventory resolvers) silently loses boto3 unless the
  # interpreter that runs ansible itself can import it.
  ansiblePython = pkgs.python3.withPackages (
    ps:
    (with ps; [
      ansible # full package: bundles community collections (amazon.aws etc.)
      paramiko
      jsondiff
      pyyaml
      jinja2
      # botocore is listed explicitly — not left to boto3's propagation — so
      # the native amazon.aws S3 path keeps working if that ever changes.
      boto3
      botocore
      # community.hashi_vault's library dep, for the same reason as boto3
      # above. Without it every vault_* task fails on import, and a caller
      # that registers the result with failed_when: false swallows the import
      # error and reports a missing secret-store permission instead.
      hvac
      # ansible.windows targets reach their host over WinRM, and the winrm
      # connection plugin imports this from the interpreter running ansible
      # itself — the same reason boto3 and hvac are pinned here. Without it a
      # Windows host fails at connection time, before any task runs, which
      # reads as an unreachable guest rather than a missing library.
      pywinrm
    ])
    ++ (extraPythonPackages ps)
  );
in
pkgs.mkShell {
  buildInputs =
    with pkgs;
    [
      # === Configuration Management ===
      # ansible-playbook/ansible come from ansiblePython (via ansible-core
      # propagation) so localhost tasks run on the boto3-capable interpreter.
      ansiblePython
      ansible-lint
      molecule

      # === Secrets Management ===
      sops
      age

      # === Testing ===
      bats # Bash Automated Testing System — moved from nix-home global env (project-scoped tool)

      # === Utilities ===
      jq
      yq
      pre-commit
    ]
    ++ extraPackages;

  shellHook = ''
    # OrbStack exposes its Docker socket under the user's home, not /var/run;
    # point the Docker SDK (molecule) at it when present and nothing is set.
    if [ -z "''${DOCKER_HOST:-}" ] && [ -S "$HOME/.orbstack/run/docker.sock" ]; then
      export DOCKER_HOST="unix://$HOME/.orbstack/run/docker.sock"
    fi

    if [ -z "''${DIRENV_IN_ENVRC:-}" ]; then
      echo "═══════════════════════════════════════════════════════════════"
      echo "Ansible Configuration Management Environment"
      echo "═══════════════════════════════════════════════════════════════"
      echo ""
      echo "Configuration Management:"
      echo "  - ansible: $(ansible --version 2>/dev/null | head -1)"
      echo "  - ansible-lint: $(ansible-lint --version 2>/dev/null)"
      echo "  - molecule: $(molecule --version 2>/dev/null)"
      echo ""
      echo "Secrets Management:"
      echo "  - sops: $(sops --version --check-for-updates 2>/dev/null)"
      echo "  - age: $(age --version 2>/dev/null)"
      echo ""
      echo "Getting Started:"
      echo "  1. Install collections: ansible-galaxy install -r requirements.yml"
      echo "  2. Setup pre-commit: pre-commit install"
      echo "  3. Run playbook: ansible-playbook -i inventory/hosts.yml playbooks/site.yml"
      echo ""
    fi

    # Galaxy installs into the first entry, so put this checkout's folder first
    # and keep the configured search paths (ansible.cfg or defaults) after it.
    # Set it after the banner probes, which initialize configured collection paths.
    if [ -z "''${ANSIBLE_COLLECTIONS_PATH:-}" ]; then
      # An empty value would make ansible-config report the working directory.
      unset ANSIBLE_COLLECTIONS_PATH
      _ansible_project_root="$(git rev-parse --show-toplevel 2>/dev/null)" || _ansible_project_root="$PWD"
      _ansible_configured_paths="$(
        ansible-config dump --format json 2>/dev/null \
          | jq -r '.[] | select(.name == "COLLECTIONS_PATHS") | .value | join(":")' 2>/dev/null
      )"
      export ANSIBLE_COLLECTIONS_PATH="$_ansible_project_root/.ansible/collections''${_ansible_configured_paths:+:$_ansible_configured_paths}"

      # A new worktree starts with a clone of the collections that another
      # worktree used last. On APFS, Btrfs and XFS a clone shares its blocks, and
      # each worktree still installs and changes only its own folder: an absolute
      # link would lead out of it, and only a complete copy gets the final name.
      _ansible_seed="$(
        git worktree list --porcelain 2>/dev/null \
          | sed -n 's|^worktree \(.*\)|\1/.ansible/collections/ansible_collections|p' \
          | xargs -r -d '\n' ls -td 2>/dev/null | head -1
      )" || true # no worktree has collections yet
      _ansible_own="$_ansible_project_root/.ansible/collections/ansible_collections"
      if [ -n "$_ansible_seed" ] && [ ! -e "$_ansible_own" ]; then
        mkdir -p "$_ansible_project_root/.ansible/collections"
        cp -R --reflink=auto "$_ansible_seed" "$_ansible_own.$$" \
          && find "$_ansible_own.$$" -type l -lname '/*' -delete \
          && mv -T "$_ansible_own.$$" "$_ansible_own" \
          || { rm -rf "$_ansible_own.$$"; echo "Collections not cloned; ansible-galaxy installs them." >&2; }
      fi
      unset _ansible_project_root _ansible_configured_paths _ansible_seed _ansible_own
    fi
  '';
}
