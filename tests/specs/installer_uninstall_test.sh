#!/bin/sh
# --uninstall removes the install, keeps the runtime home, and fails cleanly when there is nothing to remove.
. "$(dirname "$0")/lib.sh"
setup_sandbox

if OUT="$(run_installer --user --uninstall --yes)"; then fail "uninstalling nothing fails"; else pass "uninstalling nothing fails"; fi
assert_contains 'not installed' "$OUT" "the error says nothing is installed"

run_installer --user --yes >/dev/null
mkdir -p "$HOME_DIR/.matchbox/modules/keepme"
OUT="$(run_installer --user --uninstall --yes)"
assert_contains 'Removed' "$OUT" "the uninstall reports the removal"
assert_missing "$MVM_HOME_DIR" "the install folder is gone"
assert_file "$HOME_DIR/.matchbox/modules/keepme" "the runtime home with its modules is kept"
assert_contains 'is kept' "$OUT" "the output says the runtime home is kept"
finish
