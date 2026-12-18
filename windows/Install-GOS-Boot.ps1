# Install the GOS no-USB boot entry.
# Opt-in only. Does not resize, format, or delete partitions.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$IsoPath)
$ErrorActionPreference = 'Stop'

function Require-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw "Relance PowerShell en tant qu'administrateur."
    }
}
function Run-BcdEdit([string[]]$Arguments) {
    & bcdedit.exe @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Echec de BCDEdit : $($Arguments -join ' ')" }
}

Require-Admin
Write-Host "ATTENTION : cette operation ajoute GOS au menu de demarrage Windows et copie un fichier dans la partition EFI." -ForegroundColor Yellow
Write-Host "Elle ne partitionne pas le disque, mais la procedure reste experimentale."
$confirmation = Read-Host "Tape INSTALLER GOS pour confirmer"
if ($confirmation -cne 'INSTALLER GOS') { throw "Operation annulee. Aucun changement effectue." }
if (-not (Test-Path -LiteralPath $IsoPath -PathType Leaf)) { throw "Fichier ISO introuvable : $IsoPath" }
if ([IO.Path]::GetExtension($IsoPath) -ne '.iso') { throw "Le fichier fourni doit etre une ISO." }

$firmware = (Get-ComputerInfo -Property BiosFirmwareType).BiosFirmwareType
if ("$firmware" -notmatch 'Uefi') { throw "Ce mode de demarrage exige un PC UEFI. Aucun changement effectue." }
try { $secureBoot = Confirm-SecureBootUEFI } catch { $secureBoot = $null }
if ($secureBoot -eq $true) {
    throw "Secure Boot est active. Ce chargeur de test n'est pas signe ; aucun changement effectue."
}
if ($null -eq $secureBoot) { throw "Impossible de verifier Secure Boot. Aucun changement effectue." }

$isoItem = Get-Item -LiteralPath $IsoPath
$targetIso = Join-Path $env:SystemDrive 'GOS-V1-amd64.iso'
if ($isoItem.FullName -ne $targetIso) {
    if (Test-Path -LiteralPath $targetIso) { throw "Le fichier cible existe deja : $targetIso." }
    Copy-Item -LiteralPath $isoItem.FullName -Destination $targetIso
}

$mount = Mount-DiskImage -ImagePath $targetIso -PassThru
$espMounted = $false
try {
    $volume = $mount | Get-Volume
    if (-not $volume.DriveLetter) { throw "Impossible d'attribuer une lettre au lecteur ISO." }
    $bootSource = "$($volume.DriveLetter):\EFI\GOS\GOSBOOT.EFI"
    if (-not (Test-Path -LiteralPath $bootSource)) {
        throw "Cette ISO ne contient pas encore le chargeur GOS attendu. Aucun changement de demarrage effectue."
    }

    if (Get-PSDrive -Name 'S' -ErrorAction SilentlyContinue) { throw "La lettre S: est deja utilisee." }
    & mountvol.exe 'S:' /S
    if ($LASTEXITCODE -ne 0) { throw "Impossible de monter la partition EFI." }
    $espMounted = $true

    $espGos = 'S:\EFI\GOS'
    New-Item -ItemType Directory -Force -Path $espGos | Out-Null
    Copy-Item -LiteralPath $bootSource -Destination (Join-Path $espGos 'GOSBOOT.EFI') -Force

    $backup = Join-Path $env:SystemDrive ("GOS-BCD-backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + ".bcd")
    & bcdedit.exe /export $backup
    if ($LASTEXITCODE -ne 0) { throw "Sauvegarde BCD impossible. Aucune entree creee." }

    $created = & bcdedit.exe /create /d "GOS" /application BOOTAPP 2>&1
    if ($LASTEXITCODE -ne 0) { throw "Creation de l'entree BCD impossible : $created" }
    $match = [regex]::Match(($created -join [Environment]::NewLine), '\{[0-9a-fA-F-]{36}\}')
    if (-not $match.Success) { throw "Identifiant BCD non recupere. Sauvegarde : $backup" }
    $guid = $match.Value

    try {
        Run-BcdEdit @('/set', $guid, 'device', 'partition=S:')
        Run-BcdEdit @('/set', $guid, 'path', '\EFI\GOS\GOSBOOT.EFI')
        Run-BcdEdit @('/displayorder', $guid, '/addlast')
    } catch {
        & bcdedit.exe /delete $guid /cleanup | Out-Null
        throw
    }

    Write-Host "Entree GOS ajoutee au menu Windows Boot Manager." -ForegroundColor Green
    Write-Host "Identifiant BCD : $guid"
    Write-Host "ISO conservee ici : $targetIso"
    Write-Host "Sauvegarde BCD : $backup"
    Write-Host "Aucune partition n'a ete redimensionnee ou formatee."
    Write-Host "Fonction experimentale : ne pas utiliser avant validation sur machine virtuelle."
} finally {
    Dismount-DiskImage -ImagePath $targetIso -ErrorAction SilentlyContinue
    if ($espMounted) { & mountvol.exe 'S:' /D | Out-Null }
}
