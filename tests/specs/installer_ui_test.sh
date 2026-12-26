#!/bin/sh
# Installer output: plain without a terminal, steps in order, --verbose, and the log kept on failure.
. "$(dirname "$0")/lib.sh"
setup_sandbox
TMPDIR="$SANDBOX/tmp"
mkdir -p "$TMPDIR"
export TMPDIR

OUT="$(NO_COLOR=1 run_installer --user --yes)"
case "$OUT" in
    *"$(printf '\033')"*) fail "no escape sequences without a terminal" ;;
    *) pass "no escape sequences without a terminal" ;;
esac
assert_not_contains 'mvm stub: install' "$OUT" "task output is hidden by default"

# The sections come in a fixed order.
ORDER="$(printf '%s\n' "$OUT" | grep -E 'Installation plan|Checking requirements|Installing MVM|Installing MatchBox|MatchBox is ready' | tr -s ' ' | tr '\n' '|')"
assert_equals ' Installation plan| Checking requirements| Installing MVM| Installing MatchBox latest| MatchBox is ready|' "$ORDER" "the sections appear in order"
assert_contains 'Detected linux-' "$OUT" "the platform is reported"
if [ -z "$(ls "$TMPDIR" | grep 'install-matchbox-log' || true)" ]; then pass "a successful install leaves no log"; else fail "a successful install leaves no log"; fi

rm -rf "${MVM_HOME_DIR:?}"
OUT="$(run_installer --user --yes --verbose)"
assert_contains 'mvm stub: install' "$OUT" "--verbose shows the task output"

# A failing step keeps the log and says where it is.
rm -rf "${MVM_HOME_DIR:?}"
if OUT="$(MVM_STUB_FAIL=1 run_installer --user --yes)"; then fail "a failing step fails the install"; else pass "a failing step fails the install"; fi
assert_contains 'failed' "$OUT" "the failure is reported"
assert_contains 'installer log is' "$OUT" "the log location is printed"
LOG="$(ls "$TMPDIR" | grep 'install-matchbox-log' | head -n 1 || true)"
if [ -n "$LOG" ]; then
    pass "the log is kept"
    assert_contains 'stub failure' "$(cat "$TMPDIR/$LOG")" "the log holds the failing output"
else
    fail "the log is kept"
fi

rm -rf "${MVM_HOME_DIR:?}"
if OUT="$(CURL_FAIL_MVM=1 run_installer --user --yes)"; then fail "a failed download fails the install"; else pass "a failed download fails the install"; fi
assert_contains 'Downloading mvm failed' "$OUT" "the download that failed is named"
assert_contains '404' "$OUT" "the download error is shown"
assert_missing "$MVM_HOME_DIR/bin/mvm" "no half-downloaded mvm is installed"
finish
