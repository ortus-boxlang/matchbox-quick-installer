# fish completion for mx-module, the MatchBox module manager

function __mx_module_installed
    set -l dir (set -q MATCHBOX_HOME; and echo $MATCHBOX_HOME; or echo $HOME/.matchbox)/modules
    if contains -- --local (commandline -opc)
        set dir (pwd)/boxlang_modules
    end
    test -d $dir; or return 0
    for entry in $dir/*
        test -d $entry; and basename $entry
    end
end

complete -c mx-module -f
complete -c mx-module -n __fish_use_subcommand -a install -d 'Install modules from ForgeBox'
complete -c mx-module -n __fish_use_subcommand -a remove -d 'Remove installed modules'
complete -c mx-module -n __fish_use_subcommand -a list -d 'List installed modules'
complete -c mx-module -n __fish_use_subcommand -a outdated -d 'Check installed modules against ForgeBox'
complete -c mx-module -n __fish_use_subcommand -a update -d 'Update outdated modules'
complete -c mx-module -n __fish_use_subcommand -a version -d 'Show the mx-module version'
complete -c mx-module -n __fish_use_subcommand -a help -d 'Show help'
complete -c mx-module -n '__fish_seen_subcommand_from install list outdated remove update' -l local -d 'Use ./boxlang_modules'
complete -c mx-module -n '__fish_seen_subcommand_from remove update' -l force -d 'Skip the confirmation prompt'
complete -c mx-module -n '__fish_seen_subcommand_from remove update' -a '(__mx_module_installed)'
