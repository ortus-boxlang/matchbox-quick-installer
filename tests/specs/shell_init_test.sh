#!/bin/sh
# The shell initialization MVM writes loads the mx-module and install-matchbox completions, once, in every shell.
. "$(dirname "$0")/lib.sh"
require_mvm
SANDBOX="$(mktemp -d)"
trap 'rm -rf "${SANDBOX:?}"' EXIT
COMP="$PROJECT_ROOT/src/completions"

for shell_name in bash zsh fish; do
    home="$SANDBOX/$shell_name-home"
    mvm_home="$SANDBOX/$shell_name-mvm"
    mkdir -p "$home" "$mvm_home/bin"
    cp "$MVM_BIN" "$mvm_home/bin/mvm"
    HOME="$home" MVM_HOME="$mvm_home" MATCHBOX_HOME="" SHELL="/bin/$shell_name" PATH="$mvm_home/bin:$PATH" "$mvm_home/bin/mvm" doctor --fix >/dev/null 2>&1 || true
    init="$mvm_home/scripts/mvm-init.$shell_name"
    [ "$shell_name" = bash ] || [ "$shell_name" = zsh ] && init="$mvm_home/scripts/mvm-init.sh"
    [ "$shell_name" = fish ] && init="$mvm_home/scripts/mvm-init.fish"
    if [ -f "$init" ]; then
        pass "$shell_name init script was written"
        body="$(cat "$init")"
        assert_contains 'mx-module install-matchbox' "$body" "$shell_name init loads both tool completions"
        assert_contains 'completions/' "$body" "$shell_name init reads the completions folder"
        count="$(printf '%s\n' "$body" | grep -c 'mx-module install-matchbox')"
        assert_equals 1 "$count" "$shell_name init names the tools once"
    else
        fail "$shell_name init script was written ($init)"
    fi
done

# Sourcing the init script in Bash registers the completions.
home="$SANDBOX/bash-home"
mvm_home="$SANDBOX/bash-mvm"
mkdir -p "$mvm_home/completions"
cp "$COMP/bash/mx-module.bash" "$COMP/bash/install-matchbox.bash" "$mvm_home/completions/"
REGISTERED="$(HOME="$home" MVM_HOME="$mvm_home" MATCHBOX_HOME="" bash --noprofile --norc -c '. "$MVM_HOME/scripts/mvm-init.sh"; complete -p mx-module install-matchbox 2>&1')"
assert_contains '_mx_module_complete' "$REGISTERED" "bash registers the mx-module completion from the init script"
assert_contains '_install_matchbox_complete' "$REGISTERED" "bash registers the install-matchbox completion from the init script"

# Sourcing it twice does not duplicate PATH entries.
TWICE="$(HOME="$home" MVM_HOME="$mvm_home" MATCHBOX_HOME="" bash --noprofile --norc -c '. "$MVM_HOME/scripts/mvm-init.sh"; . "$MVM_HOME/scripts/mvm-init.sh"; printf "%s" "$PATH"')"
count="$(printf '%s' "$TWICE" | tr ':' '\n' | grep -c -F "$mvm_home/bin")"
assert_equals 1 "$count" "sourcing the init script twice adds MVM_HOME/bin once"

# Without the completion files the init script still loads cleanly.
rm -f "${mvm_home:?}"/completions/mx-module.bash "${mvm_home:?}"/completions/install-matchbox.bash
if HOME="$home" MVM_HOME="$mvm_home" MATCHBOX_HOME="" bash --noprofile --norc -c '. "$MVM_HOME/scripts/mvm-init.sh"' >/dev/null 2>&1; then
    pass "the init script loads without the completion files"
else
    fail "the init script loads without the completion files"
fi

# MATCHBOX_HOME defaults to ~/.matchbox, an explicit value is kept, and its bin folder is added once.
SHELL_COMMAND='. "$MVM_HOME/scripts/mvm-init.sh"; . "$MVM_HOME/scripts/mvm-init.sh"; echo "$MATCHBOX_HOME"; echo "$PATH"'
mkdir -p "$mvm_home/scripts"
HOME="$home" MVM_HOME="$mvm_home" MATCHBOX_HOME="" SHELL=/bin/bash PATH="$mvm_home/bin:$PATH" "$mvm_home/bin/mvm" doctor --fix >/dev/null 2>&1 || true
DEFAULT_OUTPUT="$(HOME="$home" MVM_HOME="$mvm_home" MATCHBOX_HOME="" bash --noprofile --norc -c "$SHELL_COMMAND")"
assert_contains "$home/.matchbox" "$DEFAULT_OUTPUT" "MATCHBOX_HOME defaults to ~/.matchbox"
count="$(printf '%s\n' "$DEFAULT_OUTPUT" | grep -F -o "$home/.matchbox/bin" | wc -l | tr -d ' ')"
assert_equals 1 "$count" "MATCHBOX_HOME/bin is added exactly once"
CUSTOM_HOME="$SANDBOX/custom-matchbox"
CUSTOM_OUTPUT="$(HOME="$home" MVM_HOME="$mvm_home" MATCHBOX_HOME="$CUSTOM_HOME" bash --noprofile --norc -c "$SHELL_COMMAND")"
assert_contains "$CUSTOM_HOME" "$CUSTOM_OUTPUT" "an explicit MATCHBOX_HOME is kept"
count="$(printf '%s\n' "$CUSTOM_OUTPUT" | grep -F -o "$CUSTOM_HOME/bin" | wc -l | tr -d ' ')"
assert_equals 1 "$count" "an explicit MATCHBOX_HOME/bin is added exactly once"
finish
