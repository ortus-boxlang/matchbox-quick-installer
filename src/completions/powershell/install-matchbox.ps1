# PowerShell completion for install-matchbox, the MatchBox quick installer

Register-ArgumentCompleter -Native -CommandName install-matchbox, install-matchbox.cmd -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    $options = @('--help', '--system', '--user', '--force', '--keep-existing', '--without-runtime', '--uninstall', '--check-update', '--yes', '--non-interactive', '--verbose')
    $candidates = if ($wordToComplete -like '-*') { $options } else { @('latest', 'snapshot') }
    $candidates | Where-Object { $_ -like "$wordToComplete*" } | ForEach-Object {
        [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
    }
}
