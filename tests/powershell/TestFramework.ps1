Set-StrictMode -Version Latest
$ErrorActionPreference = 'Stop'

$script:TestPassed = 0
$script:TestFailed = 0

function Initialize-TestSuite {
    param([string]$Name)
    $script:TestSuiteName = $Name
    Write-Host "Running $Name"
}

function Invoke-Test {
    param(
        [string]$Name,
        [scriptblock]$ScriptBlock
    )

    try {
        & $ScriptBlock
        $script:TestPassed++
        Write-Host "PASS: $Name"
    }
    catch {
        $script:TestFailed++
        Write-Host "FAIL: $Name" -ForegroundColor Red
        Write-Host "  $($_.Exception.Message)" -ForegroundColor Red
    }
}

function Assert-Equal {
    param($Expected, $Actual, [string]$Message)
    if ($Expected -ne $Actual) {
        throw "$Message. Expected: '$Expected'. Actual: '$Actual'."
    }
}

function Assert-Contains {
    param([string]$Expected, [string]$Actual, [string]$Message)
    # A plain substring test: -like would read [version] in the expected text as a wildcard class.
    if (-not $Actual.Contains($Expected)) {
        $shown = if ($Actual.Length -gt 400) { $Actual.Substring(0, 400) + '...' } else { $Actual }
        throw "$Message. Expected to find: '$Expected'. Got: $shown"
    }
}

function Complete-TestSuite {
    Write-Host "$($script:TestPassed) passed, $($script:TestFailed) failed"
    # Always set the exit code: after a passing suite, $LASTEXITCODE still holds the last failing command a test ran on purpose.
    if ($script:TestFailed -gt 0) {
        exit 1
    }
    exit 0
}
