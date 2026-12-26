# PowerShell completion for mx-module, the MatchBox module manager

Register-ArgumentCompleter -Native -CommandName mx-module, mx-module.exe -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)
    $words = @($commandAst.CommandElements | ForEach-Object { $_.ToString() })
    $commands = @('install', 'remove', 'list', 'outdated', 'update', 'version', 'help')
    # $wordToComplete can be empty for a bare "--", so the word under the cursor is also read from the AST.
    $current = $wordToComplete
    $last = $commandAst.CommandElements[$commandAst.CommandElements.Count - 1]
    if (-not $current -and $last.Extent.EndOffset -eq $cursorPosition) { $current = $last.Extent.Text }
    $position = $words.Count
    if ($current) { $position-- }

    $candidates = @()
    if ($position -le 1) {
        $candidates = $commands
    } elseif ($current -like '-*') {
        $candidates = switch ($words[1]) {
            { $_ -in 'install', 'list', 'outdated' } { @('--local') }
            { $_ -in 'remove', 'update' } { @('--local', '--force') }
            default { @() }
        }
    } elseif ($words[1] -in 'remove', 'update') {
        $matchboxHome = if ($env:MATCHBOX_HOME) { $env:MATCHBOX_HOME } else { Join-Path $HOME '.matchbox' }
        $directory = if ($words -contains '--local') { Join-Path (Get-Location) 'boxlang_modules' } else { Join-Path $matchboxHome 'modules' }
        if (Test-Path -LiteralPath $directory) {
            $candidates = @(Get-ChildItem -LiteralPath $directory -Directory -ErrorAction SilentlyContinue |
                Where-Object { $_.Name -notlike '.*' } | ForEach-Object { $_.Name })
        }
    }
    $candidates | Where-Object { $_ -like "$current*" } | ForEach-Object {
        [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_)
    }
}
