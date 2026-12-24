#!/bin/sh
# install-matchbox arguments: help, unknown options, the version argument and the options that need a mode.
. "$(dirname "$0")/lib.sh"
setup_sandbox

HELP="$(bash "$INSTALLER" --help)"
assert_contains 'install-matchbox [version] [options]' "$HELP" "help shows the usage"
for option in --help --system --user --force --keep-existing --without-runtime --uninstall --check-update --yes --non-interactive --verbose; do
    assert_contains "$option" "$HELP" "help lists $option"
done
assert_contains 'https://matchbox.boxlang.io/' "$HELP" "help links the product site"
assert_contains 'latest' "$HELP" "help names the latest channel"
assert_contains 'snapshot' "$HELP" "help names the snapshot channel"

if OUT="$(run_installer --bogus)"; then fail "an unknown option is refused"; else pass "an unknown option is refused"; fi
assert_contains 'Unknown option: --bogus' "$OUT" "the unknown option is named"
assert_contains 'install-matchbox --help' "$OUT" "the error points at --help"

OUT="$(run_installer snapshot --user --yes)"
assert_contains 'Version    MatchBox snapshot' "$OUT" "the plan shows the snapshot channel"
assert_contains 'install snapshot' "$(cat "$CALLS")" "snapshot reaches mvm install"
assert_contains 'use snapshot' "$(cat "$CALLS")" "snapshot is activated"

: >"$CALLS"
rm -rf "$MVM_HOME_DIR"
OUT="$(run_installer 1.2.3 --user --yes)"
assert_contains 'install 1.2.3' "$(cat "$CALLS")" "an exact version reaches mvm install"

: >"$CALLS"
rm -rf "$MVM_HOME_DIR"
OUT="$(run_installer --user --yes --without-runtime)"
[ ! -s "$CALLS" ] && pass "--without-runtime installs no runtime" || fail "--without-runtime installs no runtime"
assert_contains 'Install MatchBox with: mvm install latest' "$OUT" "--without-runtime says how to install it later"
assert_not_contains 'MatchBox runtime, activated' "$OUT" "--without-runtime leaves it out of the plan"
finish
