#!/bin/sh
# A user install: layout, downloads, runtime activation, shell integration, summary.
. "$(dirname "$0")/lib.sh"
require_mvm
setup_sandbox

OUT="$(run_installer --user --yes)"
assert_contains 'The Rust runtime for BoxLang' "$OUT" "banner shows the tagline"
assert_contains 'Installation plan' "$OUT" "the installer shows its plan"
assert_contains 'Mode       user' "$OUT" "the plan names the mode"
assert_contains "Install to $MVM_HOME_DIR" "$OUT" "the plan names the folder"
assert_contains 'MatchBox is ready' "$OUT" "the installer finishes"
assert_contains 'source ~/.bashrc' "$OUT" "the user is told what to source"
assert_contains 'mx-module install <module>' "$OUT" "the summary shows the module manager"

for tool in mvm mx-module install-matchbox matchbox; do
    assert_executable "$MVM_HOME_DIR/bin/$tool" "$tool is installed in MVM_HOME/bin"
done
for name in mx-module install-matchbox; do
    for ext in bash zsh fish; do
        assert_file "$MVM_HOME_DIR/completions/$name.$ext" "the $ext completion for $name is installed"
    done
done
assert_contains 'install latest' "$(cat "$CALLS")" "the default version is latest"
assert_contains 'use latest' "$(cat "$CALLS")" "the version is activated"
assert_contains '/mvm-linux-' "$(cat "$DOWNLOADS")" "mvm was downloaded"
assert_contains '/mx-module-linux-' "$(cat "$DOWNLOADS")" "mx-module was downloaded"
assert_contains '/completion-mx-module.bash' "$(cat "$DOWNLOADS")" "the completions were downloaded"

INIT_FILE="$MVM_HOME_DIR/scripts/mvm-init.sh"
assert_file "$INIT_FILE" "the init script was written"
assert_file "$HOME_DIR/.bashrc" "the shell profile was updated"
assert_contains '$MVM_HOME/scripts/mvm-init.sh' "$(cat "$HOME_DIR/.bashrc")" "the profile sources the init script"
assert_missing "$MVM_HOME_DIR/.mvm-stage" "no staging folders are left behind"
finish
