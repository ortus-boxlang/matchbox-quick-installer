. (Join-Path $PSScriptRoot 'TestFramework.ps1')

Initialize-TestSuite 'MatchBox PowerShell files and completions'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$hostExe = Join-Path $PSHOME 'powershell.exe'
if (-not (Test-Path -LiteralPath $hostExe)) {
    $hostExe = Join-Path $PSHOME 'pwsh.exe'
}

function Test-ParsesCleanly {
    param([string]$Path)
    $errors = $null
    $tokens = $null
    [System.Management.Automation.Language.Parser]::ParseFile($Path, [ref]$tokens, [ref]$errors) | Out-Null
    if ($errors -and $errors.Count -gt 0) {
        throw "$Path does not parse: $($errors[0].Message) (line $($errors[0].Extent.StartLineNumber))"
    }
}

function Test-HasBomWhenNonAscii {
    param([string]$Path)
    $bytes = [System.IO.File]::ReadAllBytes($Path)
    $nonAscii = $bytes | Where-Object { $_ -gt 127 } | Select-Object -First 1
    if ($null -ne $nonAscii) {
        if ($bytes.Length -lt 3 -or $bytes[0] -ne 0xEF -or $bytes[1] -ne 0xBB -or $bytes[2] -ne 0xBF) {
            throw "$Path has non-ASCII text but no UTF-8 BOM, which Windows PowerShell 5 reads as ANSI."
        }
    }
}

$completionFiles = @(
    (Join-Path $repo 'src/completions/powershell/mx-module.ps1'),
    (Join-Path $repo 'src/completions/powershell/install-matchbox.ps1')
)

Invoke-Test 'every PowerShell completion file exists and parses' {
    foreach ($file in $completionFiles) {
        if (-not (Test-Path -LiteralPath $file)) { throw "Missing completion file: $file" }
        Test-ParsesCleanly $file
        Assert-Contains 'Register-ArgumentCompleter' (Get-Content -LiteralPath $file -Raw) "$file registers a completer"
    }
}

Invoke-Test 'the installers parse and keep their BOM when they hold non-ASCII text' {
    foreach ($file in @((Join-Path $repo 'install/install.ps1')) + $completionFiles) {
        Test-ParsesCleanly $file
        Test-HasBomWhenNonAscii $file
    }
}

Invoke-Test 'the mx-module completion covers every command and flag' {
    $content = Get-Content -LiteralPath $completionFiles[0] -Raw
    foreach ($word in @('install', 'remove', 'list', 'outdated', 'update', 'version', 'help', '--local', '--force')) {
        Assert-Contains $word $content "mx-module completion has $word"
    }
}

Invoke-Test 'the install-matchbox completion covers every installer flag' {
    $help = (& $hostExe -NoProfile -ExecutionPolicy Bypass -File (Join-Path $repo 'install/install.ps1') --help 2>&1 | Out-String)
    $content = Get-Content -LiteralPath $completionFiles[1] -Raw
    $flags = [regex]::Matches($help, '(?m)(?<=\s)--[a-z-]+') | ForEach-Object { $_.Value } | Sort-Object -Unique
    if (@($flags).Count -lt 8) { throw "Expected the help to list the installer flags, found $(@($flags).Count)." }
    foreach ($flag in $flags) {
        if ($flag -eq '--user' -and $content -notlike "*$flag*") { throw "install-matchbox completion misses $flag" }
        Assert-Contains $flag $content "install-matchbox completion has $flag"
    }
    Assert-Contains 'snapshot' $content 'install-matchbox completion offers the snapshot channel'
}

Invoke-Test 'the mx-module completer answers for commands, flags and installed modules' {
    $sandbox = Join-Path ([IO.Path]::GetTempPath()) ('mx-completion-' + [guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Path (Join-Path $sandbox 'modules/bx-alpha') -Force | Out-Null
        New-Item -ItemType Directory -Path (Join-Path $sandbox 'modules/bx-beta') -Force | Out-Null
        $script = @"
`$env:MATCHBOX_HOME = '$($sandbox.Replace("'", "''"))'
. '$($completionFiles[0].Replace("'", "''"))'
(TabExpansion2 'mx-module re' 12).CompletionMatches.CompletionText -join ','
(TabExpansion2 'mx-module remove bx-a' 21).CompletionMatches.CompletionText -join ','
(TabExpansion2 'mx-module remove --fo' 21).CompletionMatches.CompletionText -join ','
"@
        $lines = @(& $hostExe -NoProfile -Command $script)
        Assert-Contains 'remove' ($lines[0]) 'completes the remove command'
        Assert-Contains 'bx-alpha' ($lines[1]) 'completes an installed module'
        Assert-Contains '--force' ($lines[2]) ("completes --force for remove (completer answered: $($lines -join ' | '))")
    }
    finally {
        Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
    }
}

Complete-TestSuite
