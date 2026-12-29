# bash completion for install-matchbox, the MatchBox quick installer

_install_matchbox_complete() {
    local cur
    cur="${COMP_WORDS[COMP_CWORD]}"
    COMPREPLY=()

    if [[ "$cur" == -* ]]; then
        COMPREPLY=($(compgen -W "--help --system --user --force --keep-existing --without-runtime --uninstall --check-update --yes --non-interactive --verbose" -- "$cur"))
        return 0
    fi

    # The only positional argument is the version
    COMPREPLY=($(compgen -W "latest snapshot" -- "$cur"))
}

complete -F _install_matchbox_complete install-matchbox 2>/dev/null || true
