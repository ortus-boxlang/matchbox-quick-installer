# fish completion for install-matchbox, the MatchBox quick installer

complete -c install-matchbox -f
complete -c install-matchbox -a 'latest snapshot' -d 'MatchBox version'
complete -c install-matchbox -l help -d 'Show help'
complete -c install-matchbox -l system -d 'Install for every user (needs root)'
complete -c install-matchbox -l user -d 'Install for the current user'
complete -c install-matchbox -l force -d 'Reinstall an installed version'
complete -c install-matchbox -l keep-existing -d 'Exit when MatchBox is already installed'
complete -c install-matchbox -l without-runtime -d 'Install MVM and mx-module only'
complete -c install-matchbox -l uninstall -d 'Remove the installation'
complete -c install-matchbox -l check-update -d 'Compare with the newest release'
complete -c install-matchbox -l yes -s y -d 'Use the recommended answers'
complete -c install-matchbox -l non-interactive -d 'Never prompt'
complete -c install-matchbox -l verbose -d 'Show the output of every step'
