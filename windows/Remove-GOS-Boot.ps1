# Remove the experimental GOS UEFI entry created by Install-GOS-Boot.ps1.
# Keeps the ISO and all Windows partitions untouched.
[CmdletBinding()]
param([Parameter(Mandatory=$true)][string]$Guid)
$ErrorActionPreference = 'Stop'

$identity = [Security.Principal.WindowsIdentity]::GetCurrent()
$principal = [Security.Principal.WindowsPrincipal]::new($identity)
if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
    throw "Relance PowerShell en tant qu'administrateur."
}
if ($Guid -notmatch '^\{[0-9a-fA-F-]{36}\}$') { throw "Identifiant BCD invalide." }

$entry = & bcdedit.exe /enum $Guid 2>&1
if ($LASTEXITCODE -ne 0) { throw "Entree BCD introuvable. Aucun changement effectue." }
$entryText = $entry -join [Environment]::NewLine
if ($entryText -notmatch '\\EFI\\GOS\\GOSBOOT\.EFI') {
    throw "Cette entree ne semble pas pointer vers le chargeur GOS. Refus de la supprimer."
}

Write-Host "Cette operation supprimera uniquement l'entree GOS verifiee du menu Windows." -ForegroundColor Yellow
$confirmation = Read-Host "Tape SUPPRIMER GOS pour confirmer"
if ($confirmation -cne 'SUPPRIMER GOS') { throw "Operation annulee." }

& bcdedit.exe /delete $Guid /cleanup
if ($LASTEXITCODE -ne 0) { throw "Echec de suppression de l'entree BCD." }

$mounted = $false
try {
    if (-not (Get-PSDrive -Name 'S' -ErrorAction SilentlyContinue)) {
        & mountvol.exe 'S:' /S
        if ($LASTEXITCODE -eq 0) { $mounted = $true }
    }
    $gosLoader = 'S:\EFI\GOS\GOSBOOT.EFI'
    if (Test-Path -LiteralPath $gosLoader) {
        Remove-Item -LiteralPath $gosLoader -Force
        $dir = 'S:\EFI\GOS'
        if ((Get-ChildItem -LiteralPath $dir -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $dir -Force
        }
    }
} finally {
    if ($mounted) { & mountvol.exe 'S:' /D | Out-Null }
}
Write-Host "Entree GOS retiree. L'ISO et les partitions Windows sont conservees." -ForegroundColor Green
