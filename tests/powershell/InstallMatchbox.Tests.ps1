. (Join-Path $PSScriptRoot 'TestFramework.ps1')

Initialize-TestSuite 'install-matchbox on Windows'

$repo = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
$hostExe = Join-Path $PSHOME 'powershell.exe'
if (-not (Test-Path -LiteralPath $hostExe)) {
    $hostExe = Join-Path $PSHOME 'pwsh.exe'
}
$installer = Join-Path $repo 'install/install.ps1'
$sandbox = Join-Path ([IO.Path]::GetTempPath()) ('install-matchbox-test-' + [guid]::NewGuid().ToString('N'))
$saved = @{
    MvmHome = [Environment]::GetEnvironmentVariable('MVM_HOME', [EnvironmentVariableTarget]::User)
    MatchboxHome = [Environment]::GetEnvironmentVariable('MATCHBOX_HOME', [EnvironmentVariableTarget]::User)
    Path = [Environment]::GetEnvironmentVariable('Path', [EnvironmentVariableTarget]::User)
    ProcessMvmHome = $env:MVM_HOME
    ProcessMatchboxHome = $env:MATCHBOX_HOME
    ProcessMvmBin = $env:MVM_BIN
    ProcessMxBin = $env:MX_MODULE_BIN
    ProcessCompletions = $env:MATCHBOX_COMPLETIONS_DIR
    ProcessPath = $env:Path
}
$profilePath = $PROFILE
$profileExisted = Test-Path -LiteralPath $profilePath
$profileContents = if ($profileExisted) { Get-Content -LiteralPath $profilePath -Raw } else { $null }

function Invoke-Installer {
    param([string[]]$Arguments, [string]$Script = $installer)
    # Under 'Stop', Windows PowerShell turns the installer's stderr into a terminating error here, so run with 'Continue'
    # and read stderr lines as text.
    $previous = $ErrorActionPreference
    $ErrorActionPreference = 'Continue'
    try {
        $output = (& $hostExe -NoProfile -ExecutionPolicy Bypass -File $Script @Arguments 2>&1 | ForEach-Object { "$_" } | Out-String)
        $exitCode = $LASTEXITCODE
    }
    finally {
        $ErrorActionPreference = $previous
    }
    return @{ Output = $output; ExitCode = $exitCode }
}

try {
    New-Item -ItemType Directory -Path $sandbox -Force | Out-Null
    $mvmHome = Join-Path $sandbox 'mvm'
    # The installer copies these builds instead of downloading them. tests/integration/run.sh produces them.
    $mvmBuild = Join-Path $repo 'build/mvm.exe'
    $mxBuild = Join-Path $repo 'build/mx-module.exe'
    $haveBuilds = (Test-Path -LiteralPath $mvmBuild) -and (Test-Path -LiteralPath $mxBuild)
    if (-not $haveBuilds) { Write-Host 'SKIP: the install tests need build/mvm.exe and build/mx-module.exe' }
    $env:MVM_HOME = $mvmHome
    $env:MATCHBOX_HOME = Join-Path $sandbox 'matchbox'
    $env:MVM_BIN = $mvmBuild
    $env:MX_MODULE_BIN = $mxBuild
    $env:MATCHBOX_COMPLETIONS_DIR = Join-Path $repo 'src/completions/powershell'

    Invoke-Test '--help prints the usage and every option' {
        $result = Invoke-Installer @('--help')
        Assert-Equal 0 $result.ExitCode 'help exit code'
        Assert-Contains 'install-matchbox [version] [options]' $result.Output 'usage line'
        foreach ($option in @('--system', '--user', '--force', '--keep-existing', '--without-runtime', '--uninstall', '--check-update', '--yes', '--verbose')) {
            Assert-Contains $option $result.Output "help lists $option"
        }
        Assert-Contains 'https://matchbox.boxlang.io/' $result.Output 'help links the product site'
    }

    Invoke-Test 'an unknown option fails and names itself' {
        $result = Invoke-Installer @('--bogus')
        if ($result.ExitCode -eq 0) { throw 'An unknown option should fail.' }
        Assert-Contains 'Unknown option: --bogus' $result.Output 'the unknown option is named'
    }

    Invoke-Test 'a user install without the runtime installs the tools, the completions and install-matchbox' {
        if (-not $haveBuilds) { return }
        $result = Invoke-Installer @('--user', '--without-runtime', '--yes')
        Assert-Equal 0 $result.ExitCode "installer exit code. Output: $($result.Output)"
        Assert-Contains 'Mode       user' $result.Output 'the plan names the mode'
        Assert-Contains 'mx-module installed' $result.Output 'the summary names mx-module'
        foreach ($tool in @('mvm.exe', 'mx-module.exe', 'install-matchbox.cmd')) {
            if (-not (Test-Path -LiteralPath (Join-Path $mvmHome "bin/$tool"))) { throw "$tool was not installed" }
        }
        foreach ($tool in @('mx-module', 'install-matchbox')) {
            if (-not (Test-Path -LiteralPath (Join-Path $mvmHome "completions/$tool.ps1"))) { throw "the $tool completion was not installed" }
        }
        Assert-Equal $mvmHome ([Environment]::GetEnvironmentVariable('MVM_HOME', [EnvironmentVariableTarget]::User)) 'User MVM_HOME'
        Assert-Contains (Join-Path $mvmHome 'bin') ([Environment]::GetEnvironmentVariable('Path', [EnvironmentVariableTarget]::User)) 'User PATH holds the install folder'
    }

    Invoke-Test 'installing again does not duplicate the PATH entry' {
        if (-not $haveBuilds) { return }
        $null = Invoke-Installer @('--user', '--without-runtime', '--yes')
        $entries = @([Environment]::GetEnvironmentVariable('Path', [EnvironmentVariableTarget]::User) -split ';' | Where-Object { $_ -eq (Join-Path $mvmHome 'bin') })
        Assert-Equal 1 $entries.Count 'PATH entries for the install folder'
    }

    Invoke-Test 'the saved install-matchbox can reinstall over itself' {
        if (-not $haveBuilds) { return }
        # Running the saved copy makes it both the source and the destination of the copy that keeps the installer.
        $result = Invoke-Installer @('--user', '--without-runtime', '--yes') (Join-Path $mvmHome 'bin/install-matchbox.ps1')
        Assert-Equal 0 $result.ExitCode "saved installer exit code. Output: $($result.Output)"
        Assert-Contains 'mx-module installed' $result.Output 'the reinstall finishes'
    }

    Invoke-Test '--system without an administrator PowerShell is refused' {
        $isAdministrator = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
        if ($isAdministrator) { return }
        $result = Invoke-Installer @('--system', '--without-runtime', '--yes')
        if ($result.ExitCode -eq 0) { throw '--system should fail without administrator rights.' }
        Assert-Contains 'administrator' $result.Output 'the refusal says why'
    }

    Invoke-Test '--uninstall removes the install folder and the PATH entry but keeps the runtime home' {
        if (-not $haveBuilds) { return }
        New-Item -ItemType Directory -Path (Join-Path $env:MATCHBOX_HOME 'modules/keepme') -Force | Out-Null
        $result = Invoke-Installer @('--user', '--uninstall', '--yes')
        Assert-Equal 0 $result.ExitCode "uninstall exit code. Output: $($result.Output)"
        if (Test-Path -LiteralPath $mvmHome) { throw 'The install folder should be gone.' }
        if (-not (Test-Path -LiteralPath (Join-Path $env:MATCHBOX_HOME 'modules/keepme'))) { throw 'The runtime home should be kept.' }
        $remaining = @([Environment]::GetEnvironmentVariable('Path', [EnvironmentVariableTarget]::User) -split ';' | Where-Object { $_ -eq (Join-Path $mvmHome 'bin') })
        Assert-Equal 0 $remaining.Count 'PATH entries for the install folder after the uninstall'
    }

    Invoke-Test 'uninstalling when nothing is installed fails cleanly' {
        $result = Invoke-Installer @('--user', '--uninstall', '--yes')
        if ($result.ExitCode -eq 0) { throw 'Uninstalling nothing should fail.' }
        Assert-Contains 'not installed' $result.Output 'the error says nothing is installed'
    }
}
catch {
    $script:TestFailed++
    Write-Host "FAIL: install-matchbox test setup" -ForegroundColor Red
    Write-Host "  $($_.Exception.Message)" -ForegroundColor Red
}
finally {
    foreach ($entry in @(
        @{ Name = 'MVM_HOME'; Value = $saved.MvmHome },
        @{ Name = 'MATCHBOX_HOME'; Value = $saved.MatchboxHome },
        @{ Name = 'Path'; Value = $saved.Path }
    )) {
        [Environment]::SetEnvironmentVariable($entry.Name, $entry.Value, [EnvironmentVariableTarget]::User)
    }
    foreach ($pair in @(
        @{ Name = 'MVM_HOME'; Value = $saved.ProcessMvmHome },
        @{ Name = 'MATCHBOX_HOME'; Value = $saved.ProcessMatchboxHome },
        @{ Name = 'MVM_BIN'; Value = $saved.ProcessMvmBin },
        @{ Name = 'MX_MODULE_BIN'; Value = $saved.ProcessMxBin },
        @{ Name = 'MATCHBOX_COMPLETIONS_DIR'; Value = $saved.ProcessCompletions }
    )) {
        if ($null -eq $pair.Value) { Remove-Item "Env:$($pair.Name)" -ErrorAction SilentlyContinue } else { Set-Item "Env:$($pair.Name)" $pair.Value }
    }
    $env:Path = $saved.ProcessPath
    if ($profileExisted) {
        Set-Content -LiteralPath $profilePath -Value $profileContents -NoNewline
    } elseif (Test-Path -LiteralPath $profilePath) {
        Remove-Item -LiteralPath $profilePath -Force
    }
    Remove-Item -LiteralPath $sandbox -Recurse -Force -ErrorAction SilentlyContinue
}

Complete-TestSuite
