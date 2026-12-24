<#
.SYNOPSIS
    Stops the handle leaks in Acer's ASMSvc and AASSvc services.
.DESCRIPTION
    Check      Default. Compares version and SHA-256 with the supported file, shows the handle count. Changes nothing.
               Exit code 1 means: this file is not supported.
    Build      Writes the patched file to -OutputFolder. Does not touch the service.
    Install    Puts a patched copy in Program Files, points the service at it and marks the service description.
               The original file stays as it is. An older version of this patch is replaced.
    Uninstall  Restores the original path and description.
#>
param(
    [ValidateSet('Check', 'Build', 'Install', 'Uninstall')][string]$Action = 'Check',
    [string]$OutputFolder = '.\patched'
)

# Each edit: file offset, bytes that must be there, bytes to write. TECHNICAL.md explains every one.
$Services = @(
    @{
        Name = 'ASMSvc'; File = 'AcerSystemCentralService.exe'; FileVersion = '1.0.1019.0'; CopyFolder = $true
        Before = '34A1BCF18E79CE4231248427B1A430B16F4545D4A15368F7A5E0934335A8D7CE'
        After  = '1241F5EBFFB38024289037F3A20EE7F3047D022B9BBD7850BA5DEBB81DC4149D'
        Older  = @()
        Edits = @(
            @(0x000228, '7C 03', '00 04'),
            @(0x006914, '8B 1D 9E 92 03 00', 'E8 67 9E 02 00 90'),
            @(0x006DC1, '8B 3D F1 8D 03 00', 'E8 DA 99 02 00 90'),
            @(0x030780, '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00', '48 83 EC 28 48 8B CB FF 15 2B 0E 00 00 8B 1D 25 F4 00 00 48 83 C4 28 C3'),
            @(0x0307A0, '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00', '48 83 EC 28 48 8B CF FF 15 0B 0E 00 00 8B 3D 05 F4 00 00 48 83 C4 28 C3')
        )
    },
    @{
        Name = 'AASSvc'; File = 'AcerCentralService.exe'; FileVersion = '1.2.2108.0'; CopyFolder = $true
        Before = '5BB16FA594878F7014BC61E2A7B2A6C6B640F0CE0E6A1BF1E18E440C3DD4C9F3'
        After  = 'D6C79EB5C0C8D87AAAD4FA0C8BD831818F04C44F8C86A03B5887268EF933BBBE'
        Older  = @('165C9FF6CF25C7AC01BC250A36584FF09E5B5D7960E198505AF6DA4DEEE47A3A') # v0.1.0 and v0.2.0
        Edits = @(
            @(0x000220, '6C 05', '00 06'),
            @(0x005512, '33 D2 B9 02 00 00 00', 'E8 79 B4 02 00 66 90'),
            @(0x0056E7, 'B8 01 00 00 00', 'E8 C4 B2 02 00'),
            @(0x006674, '8B 1D 86 94 03 00', 'E8 F7 A2 02 00 90'),
            @(0x0069A1, '8B 1D 59 91 03 00', 'E8 CA 9F 02 00 90'),
            @(0x006DB4, '8B 1D 46 8D 03 00', 'E8 B7 9B 02 00 90'),
            @(0x030970, '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00', '48 83 EC 28 48 8B CB FF 15 3B 0C 00 00 8B 1D 7D F1 00 00 48 83 C4 28 C3'),
            @(0x030990, '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00', '48 83 EC 28 48 8B 8C 24 90 00 00 00 FF 15 16 0C 00 00 33 D2 B9 02 00 00 00 48 83 C4 28 C3'),
            @(0x0309B0, '00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00 00', '48 83 EC 28 49 8B 0F FF 15 FB 0B 00 00 49 8B 4F 08 FF 15 F1 0B 00 00 B8 01 00 00 00 48 83 C4 28 C3')
        )
    }
)

$Version = '0.3.0'
$Source = 'https://github.com/logunovFGP/acer-service-handle-leak-fix'
# ProgramW6432: the same folder from 32-bit PowerShell too.
$InstallRoot = Join-Path $(if ($env:ProgramW6432) { $env:ProgramW6432 } else { $env:ProgramFiles }) 'AcerServiceHandleLeakFix'
$Mark = "PATCHED, not the vendor's original file"

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

function Get-ServiceCommand($Name) {
    $service = Get-CimInstance Win32_Service -Filter "Name='$Name'"
    if (-not $service) { throw "Service $Name does not exist on this computer. Nothing was changed." }
    $service.PathName
}

function Set-ServiceCommand($Name, $Command) {
    $result = Get-CimInstance Win32_Service -Filter "Name='$Name'" | Invoke-CimMethod -MethodName Change -Arguments @{ PathName = $Command }
    if ($result.ReturnValue -ne 0) { throw "Windows refused to change the path of $Name (code $($result.ReturnValue))." }
}

function Get-ServiceDescription($Name) {
    (Get-Item "HKLM:\SYSTEM\CurrentControlSet\Services\$Name").GetValue('Description', $null, 'DoNotExpandEnvironmentNames')
}

function Set-ServiceDescription($Name, $Text) {
    $key = "HKLM:\SYSTEM\CurrentControlSet\Services\$Name"
    if ($null -eq $Text) { Remove-ItemProperty $key -Name Description -ErrorAction SilentlyContinue }
    else { Set-ItemProperty $key -Name Description -Value $Text }
}

function Get-ServiceHandleCount($Name) {
    $processId = (Get-CimInstance Win32_Service -Filter "Name='$Name'").ProcessId
    if ($processId) { (Get-Process -Id $processId).HandleCount } else { 'not running' }
}

function Restart-AndConfirm($Name) {
    Restart-Service $Name -Force
    Start-Sleep -Seconds 3
    if ((Get-Service $Name).Status -ne 'Running') { throw "$Name did not stay running." }
}

function Get-Sha256([byte[]]$Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '') } finally { $sha.Dispose() }
}

function ConvertFrom-Hex($Text) { , [byte[]]($Text -split ' ' | ForEach-Object { [Convert]::ToByte($_, 16) }) }

# The only way to a patched file. Refuses any file except the exact one the patch was written for.
function Get-PatchedBytes($Service, $Path) {
    $bytes = [IO.File]::ReadAllBytes($Path)
    $hash = Get-Sha256 $bytes
    if ($hash -ne $Service.Before) {
        throw "NOT SUPPORTED: $Path has SHA-256 $hash, this patch is only for $($Service.Before) (version $($Service.FileVersion)). Nothing was changed."
    }
    foreach ($edit in $Service.Edits) {
        $offset, $old, $new = $edit[0], (ConvertFrom-Hex $edit[1]), (ConvertFrom-Hex $edit[2])
        for ($i = 0; $i -lt $old.Length; $i++) {
            if ($bytes[$offset + $i] -ne $old[$i]) { throw ('Unexpected byte at 0x{0:X}.' -f ($offset + $i)) }
            $bytes[$offset + $i] = $new[$i]
        }
    }
    if ((Get-Sha256 $bytes) -ne $Service.After) { throw "The patched copy of $Path has a wrong checksum. Nothing was changed." }
    , $bytes
}

function Get-FileSha256($Path) { if (Test-Path $Path) { Get-Sha256 ([IO.File]::ReadAllBytes($Path)) } }

# What Install saved about the original service, or nothing when it is lost or damaged.
function Get-Record($Service) {
    $file = Join-Path (Join-Path $InstallRoot $Service.Name) 'patch-info.json'
    if (-not (Test-Path $file)) { return }
    try {
        $record = Get-Content $file -Raw -Encoding UTF8 | ConvertFrom-Json
        $null = $record.OriginalDescription # strict mode: throws when the field is missing
        if ($record.OriginalCommand) { $record }
    } catch { Write-Warning "$file is damaged and will be ignored." }
}

function Get-VendorFiles($Service) {
    $system = Join-Path $env:SystemRoot 'System32'
    $store = Join-Path $system 'DriverStore\FileRepository\*'
    Get-Item (Join-Path $system $Service.File), (Join-Path $store $Service.File), (Join-Path $store "x64\$($Service.File)") -ErrorAction SilentlyContinue
}

function Get-OriginalCommand($Service, $Record) {
    if ($Record -and (Test-Path $Record.OriginalCommand.Trim('"'))) { return $Record.OriginalCommand }
    $file = Get-VendorFiles $Service | Where-Object { (Get-FileSha256 $_.FullName) -eq $Service.Before } | Select-Object -First 1
    if (-not $file) { throw "The original $($Service.File) is no longer on this computer. Reinstall the vendor's driver." }
    $file.FullName
}

# The vendor's file to patch, also when the service already runs one of our patched copies.
function Get-SourcePath($Service) {
    $path = (Get-ServiceCommand $Service.Name).Trim('"')
    if ((Get-FileSha256 $path) -notin (@($Service.After) + $Service.Older)) { return $path }
    (Get-OriginalCommand $Service (Get-Record $Service)).Trim('"')
}

function Get-Verdict($Service, $Hash) {
    if (-not $Hash) { return 'FILE MISSING: roll back' }
    $isMarked = (Get-ServiceDescription $Service.Name) -like "$Mark*"
    if ($Hash -in (@($Service.After) + $Service.Older)) {
        $record = Get-Record $Service
        if ($record -and (Get-FileSha256 $record.OriginalCommand.Trim('"')) -ne $Service.Before) { return 'PATCHED, but an update replaced the original file: roll back, then check again' }
        if ($Hash -in $Service.Older) { return 'PATCHED by an older version: install again to upgrade' }
        return 'PATCHED'
    }
    if ($Hash -eq $Service.Before) {
        if ($isMarked) { return 'PATCH OVERWRITTEN by an update, this file is SUPPORTED: install again' }
        return 'SUPPORTED, not patched'
    }
    if ($isMarked) { return 'PATCH OVERWRITTEN by an update, the new file is NOT SUPPORTED: roll back to clear the mark' }
    'NOT SUPPORTED, do not patch'
}

function Get-Report($Service) {
    $path = (Get-ServiceCommand $Service.Name).Trim('"')
    $exists = Test-Path $path
    $hash = Get-FileSha256 $path
    [pscustomobject]@{
        Service = $Service.Name; Verdict = Get-Verdict $Service $hash; Handles = Get-ServiceHandleCount $Service.Name; Path = $path
        FileVersion = if ($exists) { (Get-Item $path).VersionInfo.FileVersion }; ExpectedVersion = $Service.FileVersion
        Sha256 = $hash; ExpectedSha256 = $Service.Before; PatchedSha256 = $Service.After
        Signature = if ($exists) { (Get-AuthenticodeSignature $path).Status }; Description = Get-ServiceDescription $Service.Name
    }
}

function Install-Patch($Service) {
    $command = Get-ServiceCommand $Service.Name
    $original = $command.Trim('"')
    $folder = Join-Path $InstallRoot $Service.Name
    $target = Join-Path $folder $Service.File
    if ($original -eq $target) {
        if ((Get-FileSha256 $target) -eq $Service.After) { Write-Host "$($Service.Name): already installed."; return }
        # An older version of the patch: go back to the vendor's file first, then install as usual.
        Uninstall-Patch $Service 6>$null
        $command = Get-ServiceCommand $Service.Name
        $original = $command.Trim('"')
    }
    $bytes = Get-PatchedBytes $Service $original
    $description = Get-ServiceDescription $Service.Name
    if ($description -like "$Mark*") {
        # Left over from a patch that an update has overwritten: keep the vendor's text, not our own mark.
        $record = Get-Record $Service
        $description = if ($record) { $record.OriginalDescription }
    }

    New-Item -ItemType Directory -Force $folder | Out-Null
    if ($Service.CopyFolder) { Copy-Item (Join-Path (Split-Path $original) '*') $folder -Recurse -Force }
    [IO.File]::WriteAllBytes($target, $bytes)
    [pscustomobject]@{
        Patch = $Source; PatchVersion = $Version; Service = $Service.Name; FileVersion = $Service.FileVersion
        OriginalSha256 = $Service.Before; PatchedSha256 = $Service.After
        OriginalCommand = $command; OriginalDescription = $description
    } | ConvertTo-Json | Set-Content (Join-Path $folder 'patch-info.json') -Encoding UTF8
    try {
        # The quotes matter: an unquoted path with spaces lets another program start in the service's place.
        Set-ServiceCommand $Service.Name "`"$target`""
        Set-ServiceDescription $Service.Name "${Mark}: handle leak fix v$Version. Source and rollback: $Source"
        Restart-AndConfirm $Service.Name
    } catch {
        Set-ServiceCommand $Service.Name $command
        Set-ServiceDescription $Service.Name $description
        Start-Service $Service.Name -ErrorAction Continue
        throw
    }
    Write-Host "$($Service.Name): now runs the patched copy, $target"
}

function Uninstall-Patch($Service) {
    $folder = Join-Path $InstallRoot $Service.Name
    $record = Get-Record $Service
    $isMarked = (Get-ServiceDescription $Service.Name) -like "$Mark*"
    $isPatched = (Get-ServiceCommand $Service.Name).Trim('"') -eq (Join-Path $folder $Service.File)
    if (-not $isPatched -and -not $isMarked) { Write-Host "$($Service.Name): not patched, nothing to roll back."; return }

    if ($isPatched) { Set-ServiceCommand $Service.Name (Get-OriginalCommand $Service $record) }
    if ($isMarked) { Set-ServiceDescription $Service.Name $(if ($record) { $record.OriginalDescription }) }
    if ($isPatched) {
        Restart-AndConfirm $Service.Name
        Write-Host "$($Service.Name): original restored. You can delete $folder."
    } else {
        # A driver update already moved the service to a vendor file. Going back to the recorded path would undo the update.
        Write-Host "$($Service.Name): an update had already replaced the patch. Only the description was restored. You can delete $folder."
    }
}

if ($Action -in 'Install', 'Uninstall') {
    $principal = [Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) { throw "$Action needs an elevated PowerShell window." }
}

switch ($Action) {
    'Check' {
        $reports = @($Services | ForEach-Object { Get-Report $_ })
        $reports
        if ($reports.Verdict -match 'NOT SUPPORTED|MISSING') { exit 1 }
    }
    'Build' {
        New-Item -ItemType Directory -Force $OutputFolder | Out-Null
        foreach ($service in $Services) {
            $file = Join-Path (Resolve-Path $OutputFolder) $service.File
            [IO.File]::WriteAllBytes($file, (Get-PatchedBytes $service (Get-SourcePath $service)))
            Write-Host "Written: $file"
        }
    }
    'Install' {
        # Check every file before the first change, so an unsupported one stops everything.
        foreach ($service in $Services) {
            if ((Get-FileSha256 (Get-ServiceCommand $service.Name).Trim('"')) -ne $service.After) { Get-PatchedBytes $service (Get-SourcePath $service) | Out-Null }
        }
        $Services | ForEach-Object { Install-Patch $_ }
    }
    'Uninstall' {
        $failed = 0
        foreach ($service in $Services) {
            try { Uninstall-Patch $service } catch { Write-Warning "$($service.Name): $_"; $failed++ }
        }
        if ($failed) { exit 1 }
    }
}

if ($Action -in 'Install', 'Uninstall') { Write-Host 'Now restart NitroSense or PredatorSense. If it was open, it may show no sensor data and ignore the fan buttons until then.' }
