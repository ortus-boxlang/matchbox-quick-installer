#!/bin/sh
# Completion files: present for every shell, in step with the real commands and flags, and working.
. "$(dirname "$0")/lib.sh"
COMP="$PROJECT_ROOT/src/completions"

for tool in mx-module install-matchbox; do
    for pair in bash:bash zsh:zsh fish:fish powershell:ps1; do
        dir="${pair%%:*}"
        ext="${pair##*:}"
        if [ -s "$COMP/$dir/$tool.$ext" ]; then pass "$tool has a $dir completion"; else fail "$tool has a $dir completion"; fi
    done
done

# Every flag the installer lists in --help is completed in every shell.
HELP="$(bash "$INSTALLER" --help)"
for flag in $(printf '%s\n' "$HELP" | grep -o -E '(^| )--[a-z-]+' | tr -d ' ' | sort -u); do
    for pair in bash:bash zsh:zsh fish:fish powershell:ps1; do
        dir="${pair%%:*}"
        ext="${pair##*:}"
        name="${flag#--}"
        if grep -q -e "$flag" -e "-l $name" "$COMP/$dir/install-matchbox.$ext"; then :; else fail "$dir completes install-matchbox $flag"; fi
    done
done
pass "every installer flag was checked in every shell"

# Every mx-module command and flag is completed in every shell.
for word in install remove list outdated update version help --local --force; do
    for pair in bash:bash zsh:zsh fish:fish powershell:ps1; do
        dir="${pair%%:*}"
        ext="${pair##*:}"
        name="${word#--}"
        if grep -q -e "$word" -e "-l $name" "$COMP/$dir/mx-module.$ext"; then :; else fail "$dir completes mx-module $word"; fi
    done
done
pass "every mx-module command and flag was checked in every shell"

# Bash behaves.
bash_complete() {
    # bash_complete <function> <current-word-index> <words...>
    MATCHBOX_HOME="$MODULE_HOME" bash -c '
        . "$0/mx-module.bash"; . "$0/install-matchbox.bash"
        function="$1"; index="$2"; shift 2
        COMP_WORDS=("$@"); COMP_CWORD="$index"
        "$function"
        printf "%s\n" "${COMPREPLY[@]}"
    ' "$COMP/bash" "$@"
}
MODULE_HOME="$(mktemp -d)"
trap 'rm -rf "${MODULE_HOME:?}"' EXIT
mkdir -p "$MODULE_HOME/modules/bx-alpha" "$MODULE_HOME/modules/bx-beta" "$MODULE_HOME/modules/.hidden"
assert_contains 'install' "$(bash_complete _mx_module_complete 1 mx-module '')" "bash completes mx-module commands"
assert_contains 'bx-alpha' "$(bash_complete _mx_module_complete 2 mx-module remove '')" "bash completes installed modules for remove"
assert_contains 'bx-beta' "$(bash_complete _mx_module_complete 2 mx-module update bx-b)" "bash narrows module names by prefix"
assert_not_contains 'bx-alpha' "$(bash_complete _mx_module_complete 2 mx-module update bx-b)" "bash leaves out non-matching modules"
assert_not_contains '.hidden' "$(bash_complete _mx_module_complete 2 mx-module remove '')" "bash leaves out hidden folders"
assert_contains '--local' "$(bash_complete _mx_module_complete 2 mx-module install --)" "bash completes --local"
assert_contains '--force' "$(bash_complete _mx_module_complete 2 mx-module remove --)" "bash completes --force for remove"
assert_not_contains '--force' "$(bash_complete _mx_module_complete 2 mx-module install --)" "bash offers --force only where it applies"
assert_contains 'tool@snapshot' "$(bash_complete _mx_module_complete 2 mx-module install tool@)" "bash completes versions after @"
assert_contains 'snapshot' "$(bash_complete _install_matchbox_complete 1 install-matchbox '')" "bash completes the version channels"
assert_contains '--system' "$(bash_complete _install_matchbox_complete 1 install-matchbox --s)" "bash completes installer flags"

# zsh and fish parse, and register for the right command.
if command -v zsh >/dev/null 2>&1; then
    for file in "$COMP"/zsh/*.zsh; do
        if zsh -n "$file"; then pass "zsh parses $(basename "$file")"; else fail "zsh parses $(basename "$file")"; fi
    done
    REGISTERED="$(zsh -f -c 'autoload -U compinit && compinit -u; for f in '"$COMP"'/zsh/*.zsh; do source $f; done; print -l ${(k)_comps[mx-module]} ${(k)_comps[install-matchbox]}' 2>/dev/null)"
    assert_contains 'mx-module' "$REGISTERED" "zsh registers mx-module"
    assert_contains 'install-matchbox' "$REGISTERED" "zsh registers install-matchbox"
fi
if command -v fish >/dev/null 2>&1; then
    for file in "$COMP"/fish/*.fish; do
        if fish -n "$file"; then pass "fish parses $(basename "$file")"; else fail "fish parses $(basename "$file")"; fi
    done
    assert_contains 'outdated' "$(MATCHBOX_HOME="$MODULE_HOME" fish -c 'source '"$COMP"'/fish/mx-module.fish; complete -C "mx-module "' 2>/dev/null)" "fish completes mx-module commands"
    assert_contains 'bx-alpha' "$(MATCHBOX_HOME="$MODULE_HOME" fish -c 'source '"$COMP"'/fish/mx-module.fish; complete -C "mx-module remove "' 2>/dev/null)" "fish completes installed modules"
    assert_contains 'snapshot' "$(fish -c 'source '"$COMP"'/fish/install-matchbox.fish; complete -C "install-matchbox "' 2>/dev/null)" "fish completes the version channels"
fi
finish
