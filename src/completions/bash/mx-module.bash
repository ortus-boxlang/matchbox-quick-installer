# bash completion for mx-module, the MatchBox module manager

_mx_module_installed() {
    local dir
    if [[ " ${COMP_WORDS[*]} " == *" --local "* ]]; then
        dir="$(pwd)/boxlang_modules"
    else
        dir="${MATCHBOX_HOME:-$HOME/.matchbox}/modules"
    fi
    [ -d "$dir" ] || return 0
    find "$dir" -mindepth 1 -maxdepth 1 -type d ! -name '.*' -exec basename {} \; 2>/dev/null
}

_mx_module_complete() {
    local cur cmd
    cur="${COMP_WORDS[COMP_CWORD]}"
    COMPREPLY=()

    if [ "$COMP_CWORD" -eq 1 ]; then
        COMPREPLY=($(compgen -W "install remove list outdated update version help --help --version" -- "$cur"))
        return 0
    fi

    cmd="${COMP_WORDS[1]}"
    if [[ "$cur" == -* ]]; then
        case "$cmd" in
            install|list|outdated) COMPREPLY=($(compgen -W "--local" -- "$cur")) ;;
            remove|update)         COMPREPLY=($(compgen -W "--local --force" -- "$cur")) ;;
        esac
        return 0
    fi

    case "$cmd" in
        remove|update)
            COMPREPLY=($(compgen -W "$(_mx_module_installed)" -- "$cur"))
            ;;
        install)
            # Versions follow the module name: name@1.2.3, name@be, name@snapshot
            if [[ "$cur" == *@* ]]; then
                COMPREPLY=($(compgen -W "${cur%%@*}@be ${cur%%@*}@snapshot" -- "$cur"))
            fi
            ;;
    esac
}

complete -F _mx_module_complete mx-module 2>/dev/null || true
