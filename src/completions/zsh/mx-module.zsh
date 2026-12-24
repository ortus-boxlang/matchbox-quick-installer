# zsh completion for mx-module, the MatchBox module manager

_mx_module_installed() {
    local dir
    if (( ${words[(I)--local]} )); then
        dir="$PWD/boxlang_modules"
    else
        dir="${MATCHBOX_HOME:-$HOME/.matchbox}/modules"
    fi
    [[ -d "$dir" ]] || return 0
    local -a modules
    modules=("$dir"/*(N/:t))
    compadd -a modules
}

_mx_module() {
    local -a commands
    commands=(
        'install:Install modules from ForgeBox'
        'remove:Remove installed modules'
        'list:List installed modules'
        'outdated:Check installed modules against ForgeBox'
        'update:Update outdated modules'
        'version:Show the mx-module version'
        'help:Show help'
    )

    if (( CURRENT == 2 )); then
        _describe -t commands 'mx-module command' commands
        return
    fi

    case "${words[2]}" in
        install|list|outdated) _arguments '--local[Use ./boxlang_modules]' '*:module:' ;;
        remove|update)         _arguments '--local[Use ./boxlang_modules]' '--force[Skip the confirmation prompt]' '*:module:_mx_module_installed' ;;
    esac
}

compdef _mx_module mx-module
