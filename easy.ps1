<#
.SYNOPSIS
    Plain-language front end for the Fix script in this folder. Started by Check.cmd, Install.cmd and Rollback.cmd.
.DESCRIPTION
    Check     Says whether the patch fits this computer. Changes nothing.
    Install   Checks, asks, gets administrator rights, installs, checks again.
    Rollback  The same steps to undo the patch.
    The Fix script does the real work and has all the safety checks. It refuses any file it does not know.
#>
param(
    [Parameter(Mandatory)][ValidateSet('Check', 'Install', 'Rollback')][string]$Mode,
    [switch]$Elevated # only for the administrator window that this script opens itself
)

$ErrorActionPreference = 'Stop'
$FixAction = @{ Install = 'Install'; Rollback = 'Uninstall' }[$Mode]
# Restarting a service that holds hundreds of thousands of handles can freeze Windows for minutes.
$HandleLimit = 100000

function Get-FixScript {
    $files = @(Get-ChildItem -LiteralPath $PSScriptRoot -Filter 'Fix-*.ps1')
    if ($files.Count -ne 1) { throw 'The Fix script is missing from this folder. Download the ZIP again and extract all of it.' }
    $files[0].FullName
}

function Get-Reports {
    try { @(& $Fix -Action Check) }
    catch { if ("$_" -notlike '*does not exist on this computer*') { throw } }
}

# One answer for all services of this patch.
function Get-State($Reports) {
    $verdicts = @($Reports | ForEach-Object { $_.Verdict })
    if (-not $verdicts) { return 'NoService' }
    if ($verdicts -match 'roll back') { return 'RollBackFirst' }
    if ($verdicts -match 'NOT SUPPORTED') { return 'NotSupported' }
    if (-not ($verdicts -ne 'PATCHED')) { return 'Installed' }
    'Ready'
}

function Test-CanRollBack($Reports) { [bool]@($Reports | Where-Object { $_.Verdict -match '^(PATCH|FILE MISSING)' }) }

function Write-State($Reports) {
    switch (Get-State $Reports) {
        'NoService' { Write-Host 'This computer does not have every service that this patch repairs, so these files cannot be used here.' -ForegroundColor Yellow }
        'RollBackFirst' { Write-Host 'An update has changed or removed a file. Run Rollback, then run Check again.' -ForegroundColor Yellow }
        'NotSupported' { Write-Host 'The patch does NOT fit this computer: the service has a different version. Do not install it.' -ForegroundColor Yellow }
        'Installed' { Write-Host 'The patch is installed.' -ForegroundColor Green }
        'Ready' { Write-Host 'The patch fits this computer and can be installed.' -ForegroundColor Green }
    }
    if (-not $Reports) { return }
    Write-Host "`nOpen handles right now:"
    $Reports | ForEach-Object { Write-Host "  $($_.Service): $($_.Handles)   [$($_.Verdict)]" }
    Write-Host 'A few hundred is normal. Tens of thousands mean that the service is leaking.'
}

function Test-AllRunning($Reports) { -not @($Reports | Where-Object { $_.Handles -isnot [int] }) }

function Test-NeedsRestart($Reports) { [bool]@($Reports | Where-Object { $_.Handles -is [int] -and $_.Handles -ge $HandleLimit }) }

function Confirm-Change($Question) {
    Write-Host "`n$Question"
    (Read-Host 'Type Y or 1 and press Enter. Anything else cancels') -match '^\s*(y|yes|1)\s*$'
}

# Returns the exit code of the administrator window, or 0 when it is unknown: then only the state of the services counts.
function Invoke-AsAdministrator {
    Write-Host "`nWindows now asks for administrator rights. Please choose Yes and wait..."
    $arguments = "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`" -Mode $Mode -Elevated"
    try { [int](Start-Process (Join-Path $PSHOME 'powershell.exe') -ArgumentList $arguments -Verb RunAs -Wait -PassThru).ExitCode }
    catch { Write-Host "The administrator window did not work: $($_.Exception.Message)" -ForegroundColor Yellow; 0 }
}

function Invoke-Change($Reports, $Question, $IsDone, $DoneText) {
    if (Test-NeedsRestart $Reports) {
        Write-Host "`nThe service has too many open handles to be restarted safely. Restart the computer, then run this file again." -ForegroundColor Yellow
        return 1
    }
    if (-not (Confirm-Change $Question)) { Write-Host 'Cancelled. Nothing was changed.'; return 0 }
    $exitCode = Invoke-AsAdministrator
    $after = @(Get-Reports)
    if ($exitCode -eq 0 -and $after -and (Test-AllRunning $after) -and (& $IsDone $after)) {
        Write-Host "`n$DoneText" -ForegroundColor Green
        Write-Host 'Restart the computer now. Until then, programs that use this service may not work correctly.'
        return 0
    }
    Write-Host "`nIt did not work, or not completely. This is the state now:" -ForegroundColor Red
    Write-State $after
    Write-Host 'Restart the computer, then run Check again.'
    1
}

$Fix = Get-FixScript

if ($Elevated) {
    try {
        $global:LASTEXITCODE = 0
        & $Fix -Action $FixAction
        if ($LASTEXITCODE) { throw 'Not everything could be undone. The reason is above.' }
        exit 0
    } catch {
        Write-Host "`n$_" -ForegroundColor Red
        Read-Host 'Press Enter to close this window' | Out-Null
        exit 1
    }
}

try {
    $reports = @(Get-Reports)
    switch ($Mode) {
        'Check' { Write-State $reports; exit 0 }
        'Install' {
            Write-State $reports
            $state = Get-State $reports
            if ($state -eq 'Installed') { exit 0 }
            if ($state -ne 'Ready') { Write-Host "`nNothing was changed."; exit 1 }
            $question = 'Install the patch? The original files stay on the computer, and Rollback undoes it.'
            exit (Invoke-Change $reports $question { param($after) (Get-State $after) -eq 'Installed' } 'Done. The patch is installed.')
        }
        'Rollback' {
            if (-not $reports) { Write-State $reports; Write-Host 'If you installed the patch earlier, undo it with the Rollback script and commands, as the web page explains.'; exit 1 }
            if (-not (Test-CanRollBack $reports)) { Write-Host 'The patch is not installed, so there is nothing to undo.'; exit 0 }
            exit (Invoke-Change $reports 'Undo the patch and go back to the original service?' { param($after) -not (Test-CanRollBack $after) } 'Done. The original service is back.')
        }
    }
} catch {
    Write-Host "Something went wrong: $_" -ForegroundColor Red
    exit 1
}
