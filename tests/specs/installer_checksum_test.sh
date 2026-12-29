#!/bin/sh
# SHA-256 verification of the installer's downloads, the way bvm does it: a matching checksum passes, a mismatch stops the
# install, and a release with no checksum file is a note.
. "$(dirname "$0")/lib.sh"
require_mvm
setup_sandbox

OUT="$(run_installer --user --yes)"
assert_contains 'SHA-256 checksum verified for mvm-linux-' "$OUT" "the mvm download is verified"
assert_contains 'SHA-256 checksum verified for mx-module-linux-' "$OUT" "the mx-module download is verified"
assert_contains 'SHA-256 checksum verified for completion-mx-module.bash' "$OUT" "a completion download is verified"
assert_contains '.sha-256' "$(cat "$DOWNLOADS")" "the checksum files were requested"
assert_contains 'MatchBox is ready' "$OUT" "a verified install finishes"

setup_sandbox
if OUT="$(CURL_BAD_CHECKSUM=1 run_installer --user --yes)"; then fail "a checksum mismatch fails the install"; else pass "a checksum mismatch fails the install"; fi
assert_contains 'SHA-256 checksum verification failed for mvm-linux-' "$OUT" "the mismatch names the asset"
assert_contains 'Expected: 0000000000000000' "$OUT" "the mismatch shows the expected hash"
assert_contains 'Actual:' "$OUT" "the mismatch shows the actual hash"
assert_missing "$MVM_HOME_DIR/bin/mvm" "a download that fails verification is not installed"
assert_not_contains 'MatchBox is ready' "$OUT" "a failed verification does not report success"

setup_sandbox
if OUT="$(CURL_SIDECAR_STATUS=503 run_installer --user --yes)"; then fail "an unavailable checksum file fails the install"; else pass "an unavailable checksum file fails the install"; fi
assert_contains 'Could not download the SHA-256 checksum for mvm-linux-' "$OUT" "the failure names the checksum file"
assert_contains 'HTTP 503' "$OUT" "the failure shows the status"
assert_missing "$MVM_HOME_DIR/bin/mvm" "an unverifiable download is not installed"

setup_sandbox
if OUT="$(CURL_NO_CHECKSUMS=1 run_installer --user --yes)"; then pass "a release without checksum files installs"; else fail "a release without checksum files installs"; fi
assert_contains 'No SHA-256 checksum is published for mvm-linux-' "$OUT" "a missing checksum file is a note"
assert_executable "$MVM_HOME_DIR/bin/mvm" "mvm is installed without a checksum file"
finish
