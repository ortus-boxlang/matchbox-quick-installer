$ErrorActionPreference = "Stop"
$installerVersion = "2.1.0"
$repository = "ortus-boxlang/matchbox-quick-installer"
$runtimeRepository = "ortus-boxlang/matchbox"
$productUrl = "https://matchbox.boxlang.io/"
$scriptUrl = "https://raw.githubusercontent.com/$repository/main/install/install.ps1"

$targetVersion = "latest"
$mode = ""
$force = $false
$action = "install"
$keepExisting = $false
$withRuntime = $true
$verbose = $false
$NON_INTERACTIVE = $env:MVM_NON_INTERACTIVE -in @("1", "true", "True", "TRUE")

function Show-Help {
    Write-Host "MatchBox quick installer v$installerVersion"
    Write-Host ""
    Write-Host "Installs MatchBox (RUST), the MVM version manager and the mx-module module manager."
    Write-Host ""
    Write-Host "USAGE"
    Write-Host "  install-matchbox [version] [options]"
    Write-Host ""
    Write-Host "ARGUMENTS"
    Write-Host "  [version]          'latest' (default), 'snapshot', or an exact version such as 1.2.3"
    Write-Host ""
    Write-Host "OPTIONS"
    Write-Host "  -h, --help         Show this help"
    Write-Host "      --system       Install for every user (needs an administrator PowerShell)"
    Write-Host "      --user         Install for the current user"
    Write-Host "      --force        Reinstall even if the version is already installed"
    Write-Host "      --keep-existing  Exit cleanly when MatchBox is already installed"
    Write-Host "      --uninstall    Remove MVM, mx-module and the MatchBox versions this installer put on the machine"
    Write-Host "      --check-update Report whether a newer MatchBox release exists"
    Write-Host "      --without-runtime  Install MVM and mx-module only; install MatchBox later with: mvm install latest"
    Write-Host "  -y, --yes, --non-interactive"
    Write-Host "                     Never prompt, use the recommended answers"
    Write-Host "      --verbose      Show the output of every step"
    Write-Host ""
    Write-Host "LOCATIONS"
    Write-Host "  user    MVM_HOME (default ~\.mvm), runtime home ~\.matchbox, User PATH"
    Write-Host "  system  C:\MatchBox (MVM_INSTALL_HOME), Machine PATH and variables"
    Write-Host ""
    Write-Host "Learn more: $productUrl"
}

foreach ($argument in $args) {
    switch -Regex ($argument) {
        '^(-h|--help|-Help)$' { Show-Help; exit 0 }
        '^(--system|-System)$' { $mode = "system"; break }
        '^(--user|-User)$' { $mode = "user"; break }
        '^(--force|-Force)$' { $force = $true; break }
        '^(--keep-existing|-KeepExisting)$' { $keepExisting = $true; break }
        '^(--uninstall|-Uninstall)$' { $action = "uninstall"; break }
        '^(--check-update|-CheckUpdate)$' { $action = "check"; break }
        '^(--without-runtime|-WithoutRuntime)$' { $withRuntime = $false; break }
        '^(--verbose|-Verbose)$' { $verbose = $true; break }
        '^(-y|--yes|-Yes|--non-interactive|-NonInteractive)$' { $NON_INTERACTIVE = $true; break }
        '^-' { throw "Unknown option: $argument. Run install-matchbox --help." }
        default { $targetVersion = $argument; break }
    }
}

$isAdministrator = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $mode) { $mode = "user" }
$scope = if ($mode -eq "system") { "Machine" } else { "User" }

if ($mode -eq "system") {
    $mvmHome = if ($env:MVM_INSTALL_HOME) { $env:MVM_INSTALL_HOME } else { "C:\MatchBox" }
} else {
    $mvmHome = if ($env:MVM_HOME) { $env:MVM_HOME } else { Join-Path $HOME ".mvm" }
}
$matchboxHome = if ($env:MATCHBOX_HOME) { $env:MATCHBOX_HOME } else { Join-Path $HOME ".matchbox" }

$architecture = [System.Runtime.InteropServices.RuntimeInformation]::OSArchitecture.ToString()
if ($architecture -notin @("X64", "Arm64")) {
    throw "Unsupported Windows architecture: $architecture"
}
$assetArchitecture = if ($architecture -eq "Arm64") { "arm64" } else { "x64" }
$installDir = Join-Path $mvmHome "bin"
$binary = Join-Path $installDir "mvm.exe"
$mxBinary = Join-Path $installDir "mx-module.exe"
$releaseVersion = if ($env:MVM_VERSION) { $env:MVM_VERSION } else { "latest" }

function Get-ReleaseUrl {
    param([string]$Asset)
    if ($releaseVersion -eq "latest") {
        return "https://github.com/$repository/releases/latest/download/$Asset"
    }
    $version = $releaseVersion
    if ($version.StartsWith("v")) { $version = $version.Substring(1) }
    if ($version -notmatch '^\d+\.\d+\.\d+(-[A-Za-z0-9.-]+)?(\+[A-Za-z0-9.-]+)?$') {
        throw "Invalid MVM version: $version"
    }
    return "https://github.com/$repository/releases/download/v$version/$Asset"
}

$COLOR_RESET = ""; $COLOR_BOLD = ""; $COLOR_DIM = ""; $COLOR_ACCENT = ""; $COLOR_SUCCESS = ""; $COLOR_WARNING = ""; $COLOR_ERROR = ""
if (-not $env:NO_COLOR -and $Host.Name -eq "ConsoleHost") {
    $COLOR_BOLD = [char]27 + "[1m"
    $COLOR_DIM = [char]27 + "[2m"
    $COLOR_ACCENT = [char]27 + "[36m"
    $COLOR_SUCCESS = [char]27 + "[32m"
    $COLOR_WARNING = [char]27 + "[33m"
    $COLOR_ERROR = [char]27 + "[31m"
    $COLOR_RESET = [char]27 + "[0m"
}
$interactive = -not $NON_INTERACTIVE -and -not ($env:CI -in @("1", "true")) -and [Environment]::UserInteractive -and -not [Console]::IsInputRedirected -and -not [Console]::IsOutputRedirected

$logo = @(
    '  ▄██████████████████████▄'
    '▄██▀▀          ▄▄      ▀▀██▄'
    '██▀          ▄███        ███'
    '██          ▄█████▄       ██'
    '██     ▄▄   ████████▄     ██'
    '██    ▄███▄ █████████▄    ██'
    '██    ████████  ██████    ██'
    '██    █████▀██   ▀████    ██'
    '██     ████       ███▀    ██'
    '██▄     ▀██▄▄   ▄██▀     ███'
    '▀██▄▄     ▀▀▀▀▀▀▀▀     ▄▄██▀'
    '  ▀██████████████████████▀'
)
$logoColors = @(
    "38;2;0;255;120", "38;2;0;247;140", "38;2;0;238;158", "38;2;0;229;177",
    "38;2;0;220;195", "38;2;0;211;213", "38;2;0;201;230", "38;2;0;192;247",
    "38;2;0;183;255", "38;2;0;174;255", "38;2;0;165;255", "38;2;0;155;255"
)

function Show-Banner {
    Write-Host ""
    for ($i = 0; $i -lt $logo.Count; $i++) {
        if ($COLOR_RESET) {
            Write-Host ("$([char]27)[$($logoColors[$i])m$($logo[$i])$COLOR_RESET")
        } else {
            Write-Host $logo[$i]
        }
    }
    Write-Host ""
    Write-Host "  ${COLOR_BOLD}${COLOR_ACCENT}MATCHBOX VERSION MANAGER${COLOR_RESET}"
    Write-Host "  The Rust runtime for BoxLang"
    Write-Host "  ${COLOR_DIM}${productUrl}${COLOR_RESET}"
    if ($interactive) { Write-Host "`n  Interactive installer" }
    Write-Host ""
}

function Write-Section {
    param([string]$Text)
    Write-Host ""
    Write-Host "  ${COLOR_ACCENT}${COLOR_BOLD}${Text}${COLOR_RESET}"
    Write-Host ""
}

function Write-Info {
    param([string]$Text)
    Write-Host "  ${COLOR_SUCCESS}✓${COLOR_RESET}  $Text"
}

function Write-Note {
    param([string]$Text)
    Write-Host "  ${COLOR_WARNING}!${COLOR_RESET}  $Text"
}

function Invoke-Step {
    param([string]$Label, [scriptblock]$Command)
    $output = & $Command 2>&1 | Out-String
    if ($LASTEXITCODE -and $LASTEXITCODE -ne 0) {
        if ($output.Trim()) { Write-Host $output }
        throw "$Label failed"
    }
    Write-Info $Label
}

function Select-YesNo {
    param([string]$Question, [string]$YesLabel, [string]$NoLabel)

    $labels = @($YesLabel, $NoLabel)
    $active = 0
    Write-Host ""
    $origin = $Host.UI.RawUI.CursorPosition

    function Draw-Prompt {
        $Host.UI.RawUI.CursorPosition = $origin
        $lines = @(
            "  ${COLOR_BOLD}${COLOR_ACCENT}${Question}${COLOR_RESET}"
            ""
        )
        for ($i = 0; $i -lt $labels.Count; $i++) {
            $marker = " "
            $color = $COLOR_RESET
            if ($i -eq $active) {
                $marker = "›"
                $color = "$COLOR_ACCENT$COLOR_BOLD"
            }
            $lines += ("  {0}{1}  {2}{3}" -f $color, $marker, $labels[$i], $COLOR_RESET)
        }
        $lines += ""
        $lines += "  ${COLOR_DIM}↑/↓ choose · Enter continue · Esc skip${COLOR_RESET}"
        foreach ($line in $lines) { Write-Host $line.PadRight(72) }
    }

    Draw-Prompt
    while ($true) {
        $key = $Host.UI.RawUI.ReadKey("NoEcho,IncludeKeyDown")
        switch ($key.VirtualKeyCode) {
            38 { $active = 0; Draw-Prompt } # Up
            40 { $active = 1; Draw-Prompt } # Down
            13 { Draw-Prompt; return $active -eq 0 } # Enter
            27 { Draw-Prompt; return $false }        # Esc
        }
    }
}


function Show-Plan {
    Write-Section "Installation plan"
    Write-Host "  Mode       $mode"
    Write-Host "  Version    MatchBox $targetVersion"
    Write-Host "  Install to $mvmHome"
    Write-Host "  Runtime    $matchboxHome"
    Write-Host ""
    if ($withRuntime) { Write-Host "  ${COLOR_ACCENT}+${COLOR_RESET}  MatchBox runtime, activated" }
    Write-Host "  ${COLOR_ACCENT}+${COLOR_RESET}  MVM version manager and mx-module module manager"
    Write-Host "  ${COLOR_ACCENT}+${COLOR_RESET}  MVM_HOME and MATCHBOX_HOME, and the bin folders on the $scope PATH"
}

function Get-InstalledRuntimeVersion {
    $matchbox = Join-Path $installDir "matchbox.cmd"
    if (-not (Test-Path -LiteralPath $matchbox)) { return "" }
    $env:MVM_HOME = $mvmHome
    $text = (& $matchbox --version 2>$null | Out-String)
    if ($text -match '(?im)matchbox version[: ]*(\S+)') { return $Matches[1] }
    return ""
}

function Get-LatestRuntimeVersion {
    $release = Invoke-RestMethod -Uri "https://api.github.com/repos/$runtimeRepository/releases/latest" -UseBasicParsing
    return ([string]$release.tag_name).TrimStart("v")
}

function Confirm-Checksum {
    # Compare a download with <url>.sha-256, as bvm does. A mismatch removes the file and throws. Only a confirmed 404 means no
    # checksum is published and is a note; a timeout or a server error throws too, so an unavailable checksum never disables
    # the check.
    param([string]$File, [string]$Url)
    $name = Split-Path $Url -Leaf
    $sidecar = "$File.sha-256"
    try {
        Invoke-WebRequest -Uri "$Url.sha-256" -OutFile $sidecar -UseBasicParsing -TimeoutSec 30 -ErrorAction Stop
    } catch {
        $status = 0
        if ($_.Exception.Response) { $status = [int]$_.Exception.Response.StatusCode }
        Remove-Item -LiteralPath $sidecar -Force -ErrorAction SilentlyContinue
        if ($status -eq 404) {
            Write-Note "No SHA-256 checksum is published for $name, skipping the check"
            return
        }
        Remove-Item -LiteralPath $File -Force -ErrorAction SilentlyContinue
        $reason = if ($status) { "HTTP $status" } else { $_.Exception.Message }
        throw "Could not download the SHA-256 checksum for $name ($reason). Nothing was installed, try again."
    }
    try {
        $expected = ((Get-Content -LiteralPath $sidecar -Raw).Trim() -split '\s+')[0].ToLower()
        $actual = (Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash.ToLower()
    } finally {
        Remove-Item -LiteralPath $sidecar -Force -ErrorAction SilentlyContinue
    }
    if ($actual -ne $expected) {
        Remove-Item -LiteralPath $File -Force -ErrorAction SilentlyContinue
        throw "SHA-256 checksum verification failed for $name. Expected: $expected Actual: $actual"
    }
    Write-Info "SHA-256 checksum verified for $name"
}

function Save-Tool {
    param([string]$Name, [string]$Destination)
    $download = "$Destination.download"
    $url = Get-ReleaseUrl "$Name-windows-$assetArchitecture.exe"
    try {
        Invoke-WebRequest -Uri $url -OutFile $download -UseBasicParsing
        Confirm-Checksum $download $url
        Move-Item -Path $download -Destination $Destination -Force
    } finally {
        if (Test-Path $download) { Remove-Item $download -Force }
    }
}

function Install-Runtime {
    Write-Section "Installing MatchBox $targetVersion"
    Write-Progress -Activity "Installing MatchBox" -Status "Downloading $targetVersion" -PercentComplete 0
    $installArguments = @("install", $targetVersion)
    if ($force) { $installArguments += "--force" }
    Invoke-Step "Downloaded and installed MatchBox $targetVersion" { & $binary @installArguments }
    Write-Progress -Activity "Installing MatchBox" -Status "Activating release" -PercentComplete 85
    Invoke-Step "Activated MatchBox $targetVersion" { & $binary use $targetVersion }
    Write-Progress -Activity "Installing MatchBox" -Completed
}

function Show-Summary {
    Write-Section "MatchBox is ready"
    $version = Get-InstalledRuntimeVersion
    if (-not $version) { $version = $targetVersion }
    if ($withRuntime) { Write-Info "MatchBox $version, MVM and mx-module installed ($mode) at $mvmHome" }
    else { Write-Info "MVM and mx-module installed ($mode) at $mvmHome. Install MatchBox with: mvm install latest" }
    Write-Host "`n  Open a new terminal to use MatchBox, or run:"
    Write-Host "    . `$PROFILE"
    Write-Host "`n  ${COLOR_BOLD}Quick start:${COLOR_RESET}"
    Write-Host "    matchbox --version"
    Write-Host "    mx-module install <module>"
    Write-Host "    mvm list-remote"
    Write-Host "`n  ${COLOR_DIM}Learn more: ${productUrl}${COLOR_RESET}`n"
}

function Invoke-CheckUpdate {
    $latest = Get-LatestRuntimeVersion
    $installed = Get-InstalledRuntimeVersion
    $shown = if ($installed) { $installed } else { "none" }
    Write-Host "  Installed  $shown"
    Write-Host "  Latest     $latest"
    if ($installed -eq $latest) { Write-Info "MatchBox is up to date" }
    else { Write-Note "A newer MatchBox is available: install-matchbox latest" }
}

function Invoke-Uninstall {
    if (-not (Test-Path -LiteralPath $mvmHome)) { throw "MatchBox is not installed at $mvmHome" }
    if (-not $NON_INTERACTIVE -and $interactive) {
        if (-not (Select-YesNo "Remove MVM, mx-module and every MatchBox version in ${mvmHome}?" "Yes, uninstall" "No, keep them")) {
            Write-Host "`n  Nothing was removed.`n"
            exit 0
        }
    }
    Write-Section "Uninstalling MatchBox"
    Remove-Item -LiteralPath $mvmHome -Recurse -Force
    Write-Info "Removed $mvmHome"
    foreach ($name in @("MVM_HOME")) { [Environment]::SetEnvironmentVariable($name, $null, $scope) }
    $currentPath = [Environment]::GetEnvironmentVariable("Path", $scope)
    $kept = @($currentPath -split ";" | Where-Object { $_ -and $_ -ne $installDir })
    [Environment]::SetEnvironmentVariable("Path", ($kept -join ";"), $scope)
    Write-Info "Removed MVM from the $scope PATH"
    Write-Host "`n  ${COLOR_DIM}$matchboxHome is kept: it holds your modules and settings.${COLOR_RESET}`n"
}

Show-Banner
Write-Host "  ${COLOR_DIM}Windows · windows-$assetArchitecture${COLOR_RESET}"

if ($action -eq "check") { Invoke-CheckUpdate; exit 0 }
if ($mode -eq "system" -and -not $isAdministrator) {
    throw "A system wide install needs an administrator PowerShell."
}
if ($action -eq "uninstall") { Invoke-Uninstall; exit 0 }

$installed = Get-InstalledRuntimeVersion
if ($installed -and -not $force) {
    if ($keepExisting) {
        Write-Info "MatchBox $installed is already installed. Keeping it."
        exit 0
    }
    if ($targetVersion -eq $installed) {
        Write-Info "MatchBox $installed is already installed. Use --force to reinstall."
        exit 0
    }
    if ($interactive -and -not $NON_INTERACTIVE) {
        if (-not (Select-YesNo "MatchBox $installed is already installed" "Install MatchBox $targetVersion over it" "Keep the installed version")) {
            Write-Host "`n  Keeping MatchBox $installed.`n"
            exit 0
        }
    }
}

if ($interactive -and -not $NON_INTERACTIVE) {
    if ($mode -eq "user" -and $isAdministrator -and -not $env:MVM_HOME) {
        # Offered only to administrators: a normal user cannot install system wide.
        if (-not (Select-YesNo "Where should MatchBox be installed?" "For my user (recommended)" "System wide, for every user")) {
            $mode = "system"; $scope = "Machine"
            $mvmHome = if ($env:MVM_INSTALL_HOME) { $env:MVM_INSTALL_HOME } else { "C:\MatchBox" }
            $installDir = Join-Path $mvmHome "bin"; $binary = Join-Path $installDir "mvm.exe"; $mxBinary = Join-Path $installDir "mx-module.exe"
        }
    }
    if ($targetVersion -eq "latest") {
        if (-not (Select-YesNo "Which MatchBox version?" "Latest stable release (recommended)" "Latest snapshot")) { $targetVersion = "snapshot" }
    }
}

Show-Plan
Write-Section "Installing MVM"
Write-Info "Detected windows-$assetArchitecture"
New-Item -ItemType Directory -Path $installDir -Force | Out-Null
$localBinary = if ($env:MVM_BIN) { $env:MVM_BIN } else { "" }
if ($localBinary -and (Test-Path -LiteralPath $localBinary)) {
    Copy-Item -LiteralPath $localBinary -Destination $binary -Force
} else {
    Save-Tool "mvm" $binary
}
Write-Info "Downloaded MVM $releaseVersion"
$localMx = if ($env:MX_MODULE_BIN) { $env:MX_MODULE_BIN } else { "" }
if ($localMx -and (Test-Path -LiteralPath $localMx)) {
    Copy-Item -LiteralPath $localMx -Destination $mxBinary -Force
} else {
    Save-Tool "mx-module" $mxBinary
}
Write-Info "Installed MVM and mx-module to $installDir"

# Completion scripts for mx-module and install-matchbox are release assets; a miss is a note, not a failure.
$completionDir = Join-Path $mvmHome "completions"
New-Item -ItemType Directory -Path $completionDir -Force | Out-Null
$missingCompletions = 0
$verify = $false
foreach ($tool in @("mx-module", "install-matchbox")) {
    $localCompletion = if ($env:MATCHBOX_COMPLETIONS_DIR) { Join-Path $env:MATCHBOX_COMPLETIONS_DIR "$tool.ps1" } else { "" }
    try {
        if ($localCompletion -and (Test-Path -LiteralPath $localCompletion)) {
            Copy-Item -LiteralPath $localCompletion -Destination (Join-Path $completionDir "$tool.ps1") -Force
        } else {
            $completionUrl = Get-ReleaseUrl "completion-$tool.ps1"
            $completionDownload = Join-Path $completionDir "$tool.ps1.download"
            Invoke-WebRequest -Uri $completionUrl -OutFile $completionDownload -UseBasicParsing
            # Outside the catch: a checksum mismatch stops the install instead of counting as a missing file.
            $verify = $true
        }
    } catch { $missingCompletions++; continue }
    if ($verify) {
        Confirm-Checksum $completionDownload $completionUrl
        Move-Item -LiteralPath $completionDownload -Destination (Join-Path $completionDir "$tool.ps1") -Force
        $verify = $false
    }
}
if ($missingCompletions -gt 0) { Write-Note "Could not download $missingCompletions completion file(s). Run mvm update to try again." }
else { Write-Info "Installed completions for mx-module and install-matchbox" }

# Keep this installer next to them, so install-matchbox works later.
$savedInstaller = Join-Path $installDir "install-matchbox.ps1"
if ($PSCommandPath -and (Test-Path -LiteralPath $PSCommandPath)) {
    # Running the saved copy again is the same file: nothing to copy.
    if ([IO.Path]::GetFullPath($PSCommandPath) -ine [IO.Path]::GetFullPath($savedInstaller)) {
        Copy-Item -LiteralPath $PSCommandPath -Destination $savedInstaller -Force
    }
} else {
    try { Invoke-WebRequest -Uri $scriptUrl -OutFile $savedInstaller -UseBasicParsing } catch { Write-Note "Could not save install-matchbox next to MVM" }
}
Set-Content -Path (Join-Path $installDir "install-matchbox.cmd") -Value "@echo off`r`npowershell -NoProfile -ExecutionPolicy Bypass -File `"%~dp0install-matchbox.ps1`" %*`r`n"

[Environment]::SetEnvironmentVariable("MVM_HOME", $mvmHome, $scope)
# A system install must not pin every user to the administrator's runtime home: each user keeps the runtime's own default.
if ($mode -eq "user") { [Environment]::SetEnvironmentVariable("MATCHBOX_HOME", $matchboxHome, $scope) }
$currentPath = [Environment]::GetEnvironmentVariable("Path", $scope)
$pathEntries = @($currentPath -split ";" | Where-Object { $_ })
if ($pathEntries -notcontains $installDir) {
    [Environment]::SetEnvironmentVariable("Path", ((@($pathEntries) + $installDir) -join ";"), $scope)
}
$env:MVM_HOME = $mvmHome
$env:MATCHBOX_HOME = $matchboxHome
if (($env:Path -split ";") -notcontains $installDir) { $env:Path = "$installDir;$env:Path" }

if ($mode -eq "user") { Invoke-Step "Configured shell integration" { & $binary doctor --fix } }
if ($withRuntime) { Install-Runtime }

function Test-RuntimeRunsModules {
    # True when the installed runtime has module entry points (matchbox module:<name>), which mx-module's launchers use.
    $matchbox = Join-Path $installDir "matchbox.cmd"
    if (-not (Test-Path -LiteralPath $matchbox)) { return $true }
    try {
        $previous = $ErrorActionPreference
        $ErrorActionPreference = "Continue"
        $help = (& $matchbox --help 2>&1 | ForEach-Object { "$_" } | Out-String)
        $ErrorActionPreference = $previous
        return $help.Contains("module:")
    } catch { return $true }
}
if ($withRuntime -and -not (Test-RuntimeRunsModules)) {
    Write-Note "This MatchBox release cannot run module commands (matchbox module:<name>) yet, so the launchers mx-module installs will not work with it."
    Write-Note "Install a build that can: install-matchbox snapshot"
}
Show-Summary
