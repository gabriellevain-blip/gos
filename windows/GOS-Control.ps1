# GOS-Control.ps1
# Lance GOS dans une machine virtuelle QEMU, sans redemarrer Windows.
# La VM demarre uniquement sur l'ISO Live et n'accede pas aux disques de l'hote.

[CmdletBinding()]
param(
    [Parameter(Position=0, Mandatory=$true)]
    [ValidateSet('on','off','status')]
    [string]$Action
)

$ErrorActionPreference = 'Stop'
$IsoPath = Join-Path $env:SystemDrive 'GOS-V1-amd64.iso'

function Find-GosVm {
    $items = @(Get-CimInstance Win32_Process -Filter "Name='qemu-system-x86_64.exe'" -ErrorAction SilentlyContinue)
    return @($items | Where-Object { $_.CommandLine -and $_.CommandLine.Contains('GOS-V1-amd64.iso') })
}

function Find-Qemu {
    $command = Get-Command qemu-system-x86_64.exe -ErrorAction SilentlyContinue
    if ($command) { return $command.Source }

    $programFilesX86 = [Environment]::GetFolderPath('ProgramFilesX86')
    $candidates = @(
        (Join-Path $env:ProgramFiles 'qemu\qemu-system-x86_64.exe'),
        (Join-Path $programFilesX86 'qemu\qemu-system-x86_64.exe'),
        'C:\Program Files\qemu\qemu-system-x86_64.exe'
    ) | Where-Object { $_ -and (Test-Path -LiteralPath $_) }

    if ($candidates.Count -gt 0) { return $candidates[0] }
    return $null
}

function Install-Qemu {
    $winget = Get-Command winget.exe -ErrorAction SilentlyContinue
    if (-not $winget) {
        throw 'QEMU manque et Windows ne dispose pas de winget. Installe QEMU depuis le site officiel qemu.org, puis relance gos on.'
    }

    Write-Host 'Installation initiale de QEMU (une seule fois)...'
    $arguments = 'install --id SoftwareFreedomConservancy.QEMU -e --silent --accept-package-agreements --accept-source-agreements'
    $installer = Start-Process -FilePath $winget.Source -ArgumentList $arguments -Verb RunAs -Wait -PassThru
    if ($installer.ExitCode -ne 0) {
        throw "L'installation de QEMU a echoue (code $($installer.ExitCode))."
    }

    Start-Sleep -Seconds 2
    $path = Find-Qemu
    if (-not $path) { throw 'QEMU a ete installe mais son executable reste introuvable. Relance gos on.' }
    return $path
}

function Start-GosVm {
    $running = @(Find-GosVm)
    if ($running.Count -gt 0) {
        Write-Host 'GOS est deja ouvert dans sa fenetre.' -ForegroundColor Green
        return
    }

    if (-not (Test-Path -LiteralPath $IsoPath)) {
        throw "ISO GOS introuvable : $IsoPath. Ouvre GOS Setup et clique sur Preparer GOS."
    }

    $qemu = Find-Qemu
    if (-not $qemu) { $qemu = Install-Qemu }

    $qemuDirectory = Split-Path -Parent $qemu
    $firmwareCandidates = @(
        (Join-Path $qemuDirectory 'share\edk2-x86_64-code.fd'),
        (Join-Path $qemuDirectory 'share\qemu\edk2-x86_64-code.fd'),
        (Join-Path (Split-Path -Parent $qemuDirectory) 'share\edk2-x86_64-code.fd')
    )
    $firmware = $firmwareCandidates | Where-Object { Test-Path -LiteralPath $_ } | Select-Object -First 1
    if (-not $firmware) {
        throw 'Le firmware UEFI de QEMU est introuvable. Repare QEMU depuis Applications installees, puis relance gos on.'
    }

    $memoryGB = [math]::Floor(([int64](Get-CimInstance Win32_ComputerSystem).TotalPhysicalMemory / 2) / 1GB)
    $memoryGB = [math]::Max(2, [math]::Min(4, $memoryGB))
    $arguments = @(
        '-name', 'GOS',
        '-machine', 'q35',
        '-m', ("{0}G" -f $memoryGB),
        '-smp', '2',
        '-bios', ('"' + $firmware + '"'),
        '-cdrom', $IsoPath,
        '-boot', 'menu=on,order=d',
        '-nic', 'user,model=e1000',
        '-display', 'sdl'
    )

    $process = Start-Process -FilePath $qemu -ArgumentList $arguments -WorkingDirectory $qemuDirectory -PassThru
    Start-Sleep -Seconds 3
    if ($process.HasExited) {
        throw "QEMU s'est ferme au demarrage (code $($process.ExitCode)). La fenetre GOS n'a pas pu s'ouvrir."
    }
    Write-Host "GOS est lance dans une fenetre. Memoire virtuelle : $memoryGB Go." -ForegroundColor Green
    Write-Host 'Cette session Live est temporaire : aucun disque Windows n'est partage avec GOS.'
}

switch ($Action) {
    'status' {
        $running = @(Find-GosVm)
        if ($running.Count -gt 0) {
            Write-Host 'GOS est ACTIF dans une fenetre Windows.' -ForegroundColor Green
        } else {
            Write-Host 'GOS est ARRETE.'
        }
    }
    'on' {
        Start-GosVm
    }
    'off' {
        $running = @(Find-GosVm)
        if ($running.Count -eq 0) {
            Write-Host 'GOS est deja arrete.'
        } else {
            foreach ($vm in $running) {
                Stop-Process -Id $vm.ProcessId -Force -ErrorAction Stop
            }
            Write-Host 'GOS a ete ferme.' -ForegroundColor Green
        }
    }
}
