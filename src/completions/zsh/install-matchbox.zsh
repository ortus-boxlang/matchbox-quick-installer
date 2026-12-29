# zsh completion for install-matchbox, the MatchBox quick installer

_install_matchbox() {
    _arguments \
        '--help[Show help]' \
        '--system[Install for every user (needs root)]' \
        '--user[Install for the current user]' \
        '--force[Reinstall an installed version]' \
        '--keep-existing[Exit when MatchBox is already installed]' \
        '--without-runtime[Install MVM and mx-module only]' \
        '--uninstall[Remove the installation]' \
        '--check-update[Compare with the newest release]' \
        '(--non-interactive)--yes[Use the recommended answers]' \
        '(--yes)--non-interactive[Never prompt]' \
        '--verbose[Show the output of every step]' \
        '1:version:(latest snapshot)'
}

compdef _install_matchbox install-matchbox
