<#
.SYNOPSIS
    Puts Acer's original services back. Needs an elevated PowerShell window and Fix-AcerServiceHandleLeak.ps1 next to it.
.DESCRIPTION
    Restores the original path and description that Install saved, then restarts the service.
    If that record is lost, looks for the original file by its SHA-256.
    If a driver update has already replaced the patch, keeps the updated path and only restores the description.
    Does nothing when the service is not patched.
#>
$global:LASTEXITCODE = 0 # the session may still hold an older code
& (Join-Path $PSScriptRoot 'Fix-AcerServiceHandleLeak.ps1') -Action Uninstall
exit $LASTEXITCODE
