# GOS Windows preflight — READ ONLY
# This script intentionally makes no boot, partition, firmware or BitLocker changes.
$ErrorActionPreference = 'SilentlyContinue'

function Write-Section([string]$Title) {
    Write-Host ""
    Write-Host "=== $Title ===" -ForegroundColor Cyan
}

Write-Host "GOS - Verification de compatibilite Windows" -ForegroundColor Green
Write-Host "Mode lecture seule : aucune modification ne sera effectuee." -ForegroundColor Yellow

Write-Section "Windows"
try {
    $os = Get-CimInstance Win32_OperatingSystem
    Write-Host ("Version : {0} ({1})" -f $os.Caption, $os.Version)
    Write-Host ("Architecture : {0}" -f $os.OSArchitecture)
} catch { Write-Host "Informations Windows indisponibles." }

Write-Section "Demarrage et firmware"
try {
    $firmware = (Get-ComputerInfo -Property BiosFirmwareType).BiosFirmwareType
    Write-Host ("Mode firmware : {0}" -f $firmware)
} catch { Write-Host "Mode firmware : non disponible" }
try {
    $secureBoot = Confirm-SecureBootUEFI
    Write-Host ("Secure Boot : {0}" -f $secureBoot)
} catch {
    Write-Host "Secure Boot : non disponible (BIOS classique, droits ou firmware non compatible)"
}

Write-Section "BitLocker"
try {
    $volumes = Get-BitLockerVolume
    if ($volumes) {
        $volumes | ForEach-Object {
            Write-Host ("{0} : protection={1}, statut={2}" -f $_.MountPoint, $_.ProtectionStatus, $_.VolumeStatus)
        }
    } else {
        Write-Host "Aucun volume BitLocker detecte ou information inaccessible."
    }
} catch { Write-Host "Etat BitLocker non disponible." }

Write-Section "Volumes et espace libre"
try {
    Get-CimInstance Win32_LogicalDisk -Filter "DriveType=3" |
        Sort-Object DeviceID |
        ForEach-Object {
            $free = if ($_.FreeSpace) { [math]::Round($_.FreeSpace / 1GB, 1) } else { 0 }
            $size = if ($_.Size) { [math]::Round($_.Size / 1GB, 1) } else { 0 }
            Write-Host ("{0} : {1} Go libres / {2} Go" -f $_.DeviceID, $free, $size)
        }
} catch { Write-Host "Informations des volumes indisponibles." }

Write-Section "Disque systeme"
try {
    $systemDrive = $env:SystemDrive
    $partition = Get-Partition -DriveLetter $systemDrive.TrimEnd(':')
    if ($partition) {
        $disk = Get-Disk -Number $partition.DiskNumber
        Write-Host ("Disque : {0} | style de partition : {1} | taille : {2} Go" -f $disk.Number, $disk.PartitionStyle, [math]::Round($disk.Size / 1GB, 1))
        $online = -not $disk.IsOffline
        Write-Host ("Etat : {0} | En ligne : {1}" -f $disk.HealthStatus, $online)
    } else {
        Write-Host "Disque systeme non identifie."
    }
} catch { Write-Host "Details du disque systeme non disponibles." }

Write-Section "Windows Boot Manager (lecture seule)"
try {
    $bcd = & bcdedit.exe /enum '{bootmgr}' 2>&1
    if ($LASTEXITCODE -eq 0) {
        $bcd | ForEach-Object { Write-Host $_ }
    } else {
        Write-Host "Magasin BCD non lisible sans droits supplementaires."
    }
} catch { Write-Host "BCDEdit indisponible." }

Write-Section "Fin"
Write-Host "Verification terminee. Aucun parametre du PC n'a ete modifie." -ForegroundColor Green
Write-Host "Ce rapport ne signifie pas que l'installation GOS est deja possible."
