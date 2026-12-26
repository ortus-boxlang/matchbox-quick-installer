# PowerShell completion for install-matchbox, the MatchBox quick installer

Register-ArgumentCompleter -Native -CommandName install-matchbox, install-matchbox.cmd -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    $options = @('--help', '--system', '--user', '--force', '--keep-existing', '--without-runtime', '--uninstall', '--check-update', '--yes', '--non-interactive', '--verbose')
    # $wordToComplete can be empty for a bare "--", so the word under the cursor is also read from the AST.
    $current = $wordToComplete
    $last = $commandAst.CommandElements[$commandAst.CommandElements.Count - 1]
    if (-not $current -and $last.Extent.EndOffset -eq $cursorPosition) { $current = $last.Extent.Text }
    $candidates = if ($current -like '-*') { $options } else { @('latest', 'snapshot') }
    $candidates | Where-Object { $_ -like "$current*" } | ForEach-Object {
        [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
    }
}
