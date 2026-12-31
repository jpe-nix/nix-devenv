{ pkgs, shellHook }:
let
  hookScript = pkgs.writeText "ansible-shell-hook" shellHook;
in
pkgs.runCommand "ansible-collections-path-hook"
  {
    nativeBuildInputs = [
      pkgs.ansible
      pkgs.gitMinimal
      pkgs.jq
    ];
  }
  ''
    set -euo pipefail
    export HOME="$TMPDIR/home"
    export DIRENV_IN_ENVRC=1
    # ansible-core refuses to start without a UTF-8 locale.
    export LC_ALL=C.UTF-8
    defaults="$HOME/.ansible/collections:/usr/share/ansible/collections"
    mkdir -p "$HOME" "$TMPDIR/checkout/nested" "$TMPDIR/outside" "$TMPDIR/configured"
    git -C "$TMPDIR/checkout" -c init.defaultBranch=main init --quiet
    git -C "$TMPDIR/configured" -c init.defaultBranch=main init --quiet
    printf '[defaults]\ncollections_path = ./vendor/collections:/opt/shared\n' > "$TMPDIR/configured/ansible.cfg"

    (
      cd "$TMPDIR/checkout/nested"
      unset ANSIBLE_COLLECTIONS_PATH
      source "${hookScript}"
      test "$ANSIBLE_COLLECTIONS_PATH" = "$TMPDIR/checkout/.ansible/collections:$defaults"
    )

    (
      cd "$TMPDIR/checkout/nested"
      export ANSIBLE_COLLECTIONS_PATH=
      source "${hookScript}"
      test "$ANSIBLE_COLLECTIONS_PATH" = "$TMPDIR/checkout/.ansible/collections:$defaults"
    )

    (
      cd "$TMPDIR/checkout/nested"
      export ANSIBLE_COLLECTIONS_PATH=/x
      source "${hookScript}"
      test "$ANSIBLE_COLLECTIONS_PATH" = /x
    )

    (
      cd "$TMPDIR/configured"
      unset ANSIBLE_COLLECTIONS_PATH
      source "${hookScript}"
      test "$ANSIBLE_COLLECTIONS_PATH" = "$TMPDIR/configured/.ansible/collections:$TMPDIR/configured/vendor/collections:/opt/shared"
    )

    (
      cd "$TMPDIR/outside"
      export GIT_CEILING_DIRECTORIES="$TMPDIR"
      unset ANSIBLE_COLLECTIONS_PATH
      source "${hookScript}"
      test "$ANSIBLE_COLLECTIONS_PATH" = "$PWD/.ansible/collections:$defaults"
    )

    test ! -e "$TMPDIR/checkout/.ansible"
    test ! -e "$TMPDIR/configured/.ansible"
    test ! -e "$TMPDIR/outside/.ansible"

    git -C "$TMPDIR/checkout" -c user.name=t -c user.email=t@example.com commit --quiet --allow-empty -m init
    git -C "$TMPDIR/checkout" worktree add --quiet "$TMPDIR/worktree"
    mkdir -p "$TMPDIR/checkout/.ansible/collections/ansible_collections"
    echo seed > "$TMPDIR/checkout/.ansible/collections/ansible_collections/marker"
    ln -s "$TMPDIR/outside" "$TMPDIR/checkout/.ansible/collections/ansible_collections/absolute"
    ln -s marker "$TMPDIR/checkout/.ansible/collections/ansible_collections/relative"
    mkdir -p "$TMPDIR/worktree/.ansible/collections" # as ansible-lint --version leaves it
    (
      cd "$TMPDIR/worktree"
      unset ANSIBLE_COLLECTIONS_PATH
      chmod 000 "$TMPDIR/checkout/.ansible/collections/ansible_collections/marker"
      source "${hookScript}"
      test -z "$(ls .ansible/collections)" # a failed copy leaves nothing behind
      chmod 644 "$TMPDIR/checkout/.ansible/collections/ansible_collections/marker"
      unset ANSIBLE_COLLECTIONS_PATH
      source "${hookScript}"
      test "$(ls .ansible/collections)" = ansible_collections
      test "$(cat .ansible/collections/ansible_collections/relative)" = seed
      test ! -L .ansible/collections/ansible_collections/absolute
      echo own > .ansible/collections/ansible_collections/marker
      unset ANSIBLE_COLLECTIONS_PATH
      source "${hookScript}"
      test "$(cat .ansible/collections/ansible_collections/marker)" = own
    )
    test "$(cat "$TMPDIR/checkout/.ansible/collections/ansible_collections/marker")" = seed
    mkdir -p "$out"
  ''
