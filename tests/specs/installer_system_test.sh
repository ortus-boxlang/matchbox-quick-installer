#!/bin/sh
# A system install (root only: it writes outside the user's home) and the refusal for everyone else.
. "$(dirname "$0")/lib.sh"
setup_sandbox

if [ "$(id -u)" -ne 0 ]; then
    if OUT="$(run_installer --system --yes)"; then fail "--system without root is refused"; else pass "--system without root is refused"; fi
    assert_contains 'needs root' "$OUT" "the refusal says why"
    finish
    exit 0
fi

mkdir -p "$SANDBOX/system-bin" "$SANDBOX/profile.d"
OUT="$(run_installer --system --yes)"
assert_contains 'Mode       system' "$OUT" "the plan names the system mode"
assert_contains 'MatchBox is ready' "$OUT" "the installer finishes"
for tool in mvm mx-module matchbox install-matchbox; do
    assert_executable "$SANDBOX/system-bin/$tool" "$tool is linked for every user"
done
assert_contains 'MVM_HOME' "$(cat "$SANDBOX/system-bin/matchbox")" "the wrapper points MVM_HOME at the system folder"
assert_contains "$SANDBOX/system-mvm" "$(cat "$SANDBOX/system-bin/matchbox")" "the wrapper names the system folder"
assert_file "$SANDBOX/profile.d/matchbox.sh" "a profile.d script adds the module launcher folder"
assert_contains 'MATCHBOX_HOME' "$(cat "$SANDBOX/profile.d/matchbox.sh")" "the profile.d script sets MATCHBOX_HOME"
assert_equals "matchbox version latest" "$("$SANDBOX/system-bin/matchbox" --version)" "the linked matchbox runs"
assert_executable "$SANDBOX/system-mvm/bin/install-matchbox" "install-matchbox is kept for later"
# The shared completion files are made during the privileged install, and the profile script loads them for every user.
assert_file "$SANDBOX/system-mvm/completions/mvm.bash" "the mvm completion is created by the system install"
assert_file "$SANDBOX/system-mvm/completions/mx-module.bash" "the mx-module completion is installed system wide"
assert_contains "$SANDBOX/system-mvm/completions" "$(cat "$SANDBOX/profile.d/matchbox.sh")" "the profile.d script loads the shared completions"
assert_not_contains 'mvm doctor --fix' "$OUT" "system users are not sent to a repair they cannot run"

OUT="$(run_installer --system --uninstall --yes)"
assert_contains 'Removed' "$OUT" "the uninstall reports the removal"
assert_missing "$SANDBOX/system-mvm" "the system folder is removed"
for tool in mvm mx-module matchbox install-matchbox; do
    assert_missing "$SANDBOX/system-bin/$tool" "$tool is no longer linked"
done
assert_missing "$SANDBOX/profile.d/matchbox.sh" "the profile.d script is removed"
finish
