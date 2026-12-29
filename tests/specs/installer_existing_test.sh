#!/bin/sh
# An installed MatchBox: keep it, skip the same version, upgrade, force, uninstall.
. "$(dirname "$0")/lib.sh"
setup_sandbox

run_installer 1.0.0 --user --yes >/dev/null
assert_contains 'use 1.0.0' "$(cat "$CALLS")" "the first install activates 1.0.0"

: >"$CALLS"
OUT="$(run_installer 1.0.0 --user --yes)"
assert_contains 'already installed' "$OUT" "the same version is reported as installed"
assert_contains 'Use --force to reinstall' "$OUT" "the message names --force"
[ ! -s "$CALLS" ] && pass "the same version installs nothing" || fail "the same version installs nothing"

: >"$CALLS"
OUT="$(run_installer 2.0.0 --user --yes --keep-existing)"
assert_contains 'Keeping it' "$OUT" "--keep-existing keeps the installed version"
[ ! -s "$CALLS" ] && pass "--keep-existing installs nothing" || fail "--keep-existing installs nothing"

: >"$CALLS"
OUT="$(run_installer 2.0.0 --user --yes)"
assert_contains 'install 2.0.0' "$(cat "$CALLS")" "a different version is installed over it"

: >"$CALLS"
OUT="$(run_installer 2.0.0 --user --yes --force)"
assert_contains 'install 2.0.0 --force' "$(cat "$CALLS")" "--force reinstalls the same version"

OUT="$(run_installer --user --check-update)"
assert_contains 'Installed  2.0.0' "$OUT" "--check-update shows the installed version"
assert_contains 'Latest     9.9.9' "$OUT" "--check-update shows the latest version"
assert_contains 'newer MatchBox is available' "$OUT" "--check-update says when there is a newer one"
OUT="$(MATCHBOX_LATEST=2.0.0 run_installer --user --check-update)"
assert_contains 'up to date' "$OUT" "--check-update says when it is current"
finish
