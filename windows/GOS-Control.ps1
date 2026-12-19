# GOS-Control.ps1
# Active ou masque l'entree GOS dans le menu de demarrage Windows.
# Ce script ne desinstalle pas GOS et ne modifie aucune partition.

[CmdletBinding()]
param(
    [Parameter(Position=0, Mandatory=$true)]
    [ValidateSet('on','off','status')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'

function Require-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    if (-not $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)) {
        throw 'Ouvre PowerShell en tant qu''administrateur puis relance la commande.'
    }
}

function Get-GosIdentifier {
    $all = & bcdedit.exe /enum all /v 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'Impossible de lire le magasin de demarrage Windows.' }

    $blocks = ($all -join "`n") -split "(?m)^\s*\r?\n"
    foreach ($block in $blocks) {
        if ($block -match '(?im)^description\s+GOS\s*$') {
            if ($block -match '(?im)^identifier\s+(\{[0-9a-f-]{36}\})\s*$') {
                return $Matches[1]
            }
        }
    }
    return $null
}

function Get-BootManagerText {
    $text = & bcdedit.exe /enum '{bootmgr}' 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'Impossible de lire Windows Boot Manager.' }
    return ($text -join "`n")
}

$guid = Get-GosIdentifier
if (-not $guid) {
    throw 'Aucune entree GOS trouvee. GOS doit d''abord etre installe dans le menu de demarrage.'
}

switch ($Action) {
    'status' {
        $manager = Get-BootManagerText
        if ($manager -match [regex]::Escape($guid)) {
            Write-Host 'GOS est ACTIVE dans le menu de demarrage.' -ForegroundColor Green
        } else {
            Write-Host 'GOS est DESACTIVE (masque du menu).'
        }
        Write-Host "Identifiant : $guid"
    }
    'on' {
        Require-Admin
        $manager = Get-BootManagerText
        if ($manager -match [regex]::Escape($guid)) {
            Write-Host 'GOS est deja active.' -ForegroundColor Green
        } else {
            & bcdedit.exe /displayorder $guid /addlast
            if ($LASTEXITCODE -ne 0) { throw 'Windows n''a pas pu reactiver GOS.' }
            Write-Host 'GOS est maintenant active dans le menu de demarrage.' -ForegroundColor Green
        }
    }
    'off' {
        Require-Admin
        $manager = Get-BootManagerText
        if ($manager -notmatch [regex]::Escape($guid)) {
            Write-Host 'GOS est deja desactive.'
        } else {
            & bcdedit.exe /displayorder $guid /remove
            if ($LASTEXITCODE -ne 0) { throw 'Windows n''a pas pu masquer GOS.' }
            Write-Host 'GOS est maintenant desactive dans le menu de demarrage.' -ForegroundColor Green
        }
    }
}
