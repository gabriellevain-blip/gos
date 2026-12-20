# GOS Setup — programme de préparation Windows de test.
# Télécharge et vérifie l'ISO GOS, puis ajoute une entrée UEFI temporaire.
# Cette étape ne partitionne, ne réduit et ne formate jamais le disque Windows.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ReleaseTag = 'gos-installer-test'
$OwnerRepo = 'gabriellevain-blip/gos'
$WorkDir = Join-Path $env:SystemDrive 'GOS-Setup'
$IsoPath = Join-Path $env:SystemDrive 'GOS-V1-amd64.iso'
$EspLetter = 'Z:'

function Show-Error([string]$Message) {
    [System.Windows.Forms.MessageBox]::Show($Message, 'GOS Setup', 'OK', 'Error') | Out-Null
}

function Run-External([string]$File, [string[]]$Arguments) {
    $process = Start-Process -FilePath $File -ArgumentList $Arguments -Wait -PassThru -NoNewWindow
    if ($process.ExitCode -ne 0) {
        throw "Échec de $File (code $($process.ExitCode))."
    }
}

function Test-Admin {
    $identity = [Security.Principal.WindowsIdentity]::GetCurrent()
    $principal = [Security.Principal.WindowsPrincipal]::new($identity)
    return $principal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}

function Test-Compatibility {
    $firmware = (Get-ComputerInfo -Property BiosFirmwareType).BiosFirmwareType
    if ("$firmware" -notmatch 'Uefi') {
        throw 'Ce programme de test exige un démarrage UEFI. Aucun changement effectué.'
    }

    try {
        $secureBoot = Confirm-SecureBootUEFI
    } catch {
        throw 'Impossible de vérifier Secure Boot. Aucun changement effectué.'
    }
    if ($secureBoot) {
        throw 'Secure Boot est activé. Le chargeur GOS de test n’est pas signé. Aucun changement effectué.'
    }

    $systemDriveLetter = ($env:SystemDrive).TrimEnd(':')
    $systemPartition = Get-Partition -DriveLetter $systemDriveLetter -ErrorAction Stop
    $systemDisk = Get-Disk -Number $systemPartition.DiskNumber -ErrorAction Stop
    if ($systemDisk.PartitionStyle -ne 'GPT') {
        throw 'Le disque Windows n’est pas en GPT. Aucun changement effectué.'
    }

    $systemVolume = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
    if ([int64]$systemVolume.FreeSpace -lt 6GB) {
        throw 'Il faut au moins 6 Go libres sur le disque Windows. Aucun changement effectué.'
    }

    if (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue) {
        try {
            $bitLocker = Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
            if ($bitLocker.ProtectionStatus -eq 'On') {
                throw 'BitLocker protège le disque Windows. Aucun changement effectué.'
            }
        } catch {
            if ($_.Exception.Message -like 'BitLocker protège*') { throw }
            throw 'Impossible de vérifier BitLocker. Aucun changement effectué.'
        }
    }

    $bootEntries = & bcdedit.exe /enum all /v 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'Impossible de lire le menu de démarrage Windows. Aucun changement effectué.'
    }
    if (($bootEntries -join [Environment]::NewLine) -match '(?im)^description\s+GOS\s*$') {
        throw 'Une entrée GOS existe déjà dans le menu. Utilise « Retirer l’entrée Live » avant de recommencer.'
    }
    if (Get-PSDrive -Name Z -ErrorAction SilentlyContinue) {
        throw 'La lettre Z: est déjà utilisée. Libère-la puis relance GOS Setup.'
    }
}

function Download-Asset([string]$Name, [string]$Destination, $StatusLabel, $ProgressBar) {
    $url = "https://github.com/$OwnerRepo/releases/download/$ReleaseTag/$Name"
    $StatusLabel.Text = "Téléchargement : $Name"
    $ProgressBar.Style = 'Continuous'
    $ProgressBar.Value = 0
    [System.Windows.Forms.Application]::DoEvents()

    $client = New-Object System.Net.WebClient
    $client.Headers.Add('User-Agent', 'GOS-Setup')
    $client.add_DownloadProgressChanged({
        param($sender, $eventArgs)
        $ProgressBar.Value = [Math]::Max(0, [Math]::Min(100, $eventArgs.ProgressPercentage))
        [System.Windows.Forms.Application]::DoEvents()
    })

    try {
        $downloadTask = $client.DownloadFileTaskAsync([Uri]$url, $Destination)
        while (-not $downloadTask.IsCompleted) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 100
        }
        $downloadTask.GetAwaiter().GetResult()
    } finally {
        $client.Dispose()
    }
}

function Install-GosBoot($ProgressBar, $StatusLabel) {
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    $partA = "$IsoPath.part-aa"
    $partB = "$IsoPath.part-ab"
    $checksumPath = "$IsoPath.sha256"

    Download-Asset 'GOS-V1-amd64.iso.part-aa' $partA $StatusLabel $ProgressBar
    Download-Asset 'GOS-V1-amd64.iso.part-ab' $partB $StatusLabel $ProgressBar
    Download-Asset 'GOS-V1-amd64.iso.sha256' $checksumPath $StatusLabel $ProgressBar

    $StatusLabel.Text = 'Assemblage et vérification de GOS…'
    [System.Windows.Forms.Application]::DoEvents()

    $output = [IO.File]::Open($IsoPath, [IO.FileMode]::Create, [IO.FileAccess]::Write)
    try {
        foreach ($part in @($partA, $partB)) {
            $inputStream = [IO.File]::OpenRead($part)
            try { $inputStream.CopyTo($output) } finally { $inputStream.Dispose() }
        }
    } finally {
        $output.Dispose()
    }

    $expectedHash = ((Get-Content $checksumPath -Raw).Trim() -split '\s+')[0].ToLowerInvariant()
    $actualHash = (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actualHash -ne $expectedHash) {
        throw 'La vérification de l’ISO a échoué. Le fichier téléchargé est incomplet ou altéré.'
    }

    Remove-Item -LiteralPath $partA, $partB, $checksumPath -Force -ErrorAction SilentlyContinue

    $StatusLabel.Text = 'Préparation du démarrage Windows…'
    [System.Windows.Forms.Application]::DoEvents()

    $image = Mount-DiskImage -ImagePath $IsoPath -PassThru
    $espMounted = $false
    $createdGuid = $null
    $bootFileCopied = $false

    try {
        $volume = $image | Get-Volume
        if (-not $volume.DriveLetter) {
            throw 'Impossible de lire le contenu de l’ISO.'
        }

        $bootSource = "$($volume.DriveLetter):\EFI\GOS\GOSBOOT.EFI"
        if (-not (Test-Path -LiteralPath $bootSource)) {
            throw 'Cette ISO ne contient pas le chargeur UEFI GOS attendu.'
        }

        Run-External 'mountvol.exe' @($EspLetter, '/S')
        $espMounted = $true

        $targetDirectory = Join-Path $EspLetter 'EFI\GOS'
        New-Item -ItemType Directory -Force -Path $targetDirectory | Out-Null
        Copy-Item -LiteralPath $bootSource -Destination (Join-Path $targetDirectory 'GOSBOOT.EFI') -Force
        $bootFileCopied = $true

        $backupPath = Join-Path $WorkDir ("GOS-BCD-backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bcd')
        Run-External 'bcdedit.exe' @('/export', $backupPath)

        $createOutput = & bcdedit.exe /create /d 'GOS' /application BOOTAPP 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Windows n’a pas pu créer l’entrée GOS : $createOutput"
        }

        $guidMatch = [regex]::Match(($createOutput -join [Environment]::NewLine), '\{[0-9a-fA-F-]{36}\}')
        if (-not $guidMatch.Success) {
            throw 'Identifiant de démarrage GOS introuvable.'
        }
        $createdGuid = $guidMatch.Value

        try {
            Run-External 'bcdedit.exe' @('/set', $createdGuid, 'device', "partition=$EspLetter")
            Run-External 'bcdedit.exe' @('/set', $createdGuid, 'path', '\EFI\GOS\GOSBOOT.EFI')
            Run-External 'bcdedit.exe' @('/displayorder', $createdGuid, '/addlast')
            Run-External 'bcdedit.exe' @('/timeout', '10')
        } catch {
            & bcdedit.exe /delete $createdGuid /cleanup | Out-Null
            $createdGuid = $null
            throw
        }

        $StatusLabel.Text = 'GOS est prêt. Redémarre le PC et choisis GOS.'
        $ProgressBar.Style = 'Continuous'
        $ProgressBar.Value = 100

        [System.Windows.Forms.MessageBox]::Show(
            "GOS a été ajouté au menu de démarrage." + [Environment]::NewLine + [Environment]::NewLine +
            "Au redémarrage, choisis GOS. Une fois sur le bureau GOS, clique sur « Installer GOS » pour lancer l’installation." + [Environment]::NewLine + [Environment]::NewLine +
            "Aucune partition Windows n’a été redimensionnée ni formatée.",
            'GOS Setup — prêt', 'OK', 'Information'
        ) | Out-Null
    } finally {
        Dismount-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue
        if ($espMounted) {
            & mountvol.exe $EspLetter /D | Out-Null
        }
        if ($createdGuid) {
            # L’entrée est conservée uniquement si toute sa configuration a réussi.
        } elseif ($bootFileCopied -and $espMounted) {
            # Le dossier EFI peut rester sans entrée ; il ne modifie pas les partitions.
        }
    }
}

function Remove-GosBoot {
    $allEntries = & bcdedit.exe /enum all /v 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'Impossible de lire le menu de démarrage Windows.'
    }

    $blocks = ($allEntries -join [Environment]::NewLine) -split "(?m)^\s*\r?\n"
    $guid = $null
    foreach ($block in $blocks) {
        if ($block -match '(?im)^description\s+GOS\s*$' -and
            $block -match '(?im)^identifier\s+(\{[0-9a-f-]{36}\})\s*$') {
            $guid = $Matches[1]
            break
        }
    }
    if (-not $guid) {
        throw 'Aucune entrée GOS trouvée.'
    }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        'Retirer uniquement l’entrée GOS du menu de démarrage ? Les fichiers Windows et les partitions ne seront pas touchés.',
        'Retirer le démarrage Live', 'YesNo', 'Warning'
    )
    if ($answer -ne 'Yes') { return }

    Run-External 'bcdedit.exe' @('/displayorder', $guid, '/remove')
    Run-External 'bcdedit.exe' @('/delete', $guid, '/cleanup')
    [System.Windows.Forms.MessageBox]::Show('L’entrée de démarrage Live a été retirée.', 'GOS Setup') | Out-Null
}

if (-not (Test-Admin)) {
    $elevatedArguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
    Start-Process powershell.exe -Verb RunAs -ArgumentList $elevatedArguments
    exit
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'GOS Setup'
$form.Size = New-Object System.Drawing.Size(620, 420)
$form.StartPosition = 'CenterScreen'
$form.BackColor = [Drawing.Color]::FromArgb(16, 24, 39)
$form.ForeColor = [Drawing.Color]::White
$form.Font = New-Object Drawing.Font('Segoe UI', 10)

$title = New-Object Windows.Forms.Label
$title.Text = 'Installer GOS à côté de Windows'
$title.Font = New-Object Drawing.Font('Segoe UI', 19, [Drawing.FontStyle]::Bold)
$title.Location = New-Object Drawing.Point(28, 22)
$title.Size = New-Object Drawing.Size(550, 42)
$form.Controls.Add($title)

$description = New-Object Windows.Forms.Label
$description.Text = 'GOS Setup vérifie le PC, télécharge GOS et ajoute son démarrage au menu Windows. Cette étape ne modifie aucune partition.'
$description.Location = New-Object Drawing.Point(30, 82)
$description.Size = New-Object Drawing.Size(540, 70)
$form.Controls.Add($description)

$warning = New-Object Windows.Forms.Label
$warning.Text = 'Version de test : UEFI requis. Si Secure Boot est activé, le programme s’arrête : ne le désactive pas pour ce test. BitLocker ne doit pas protéger le disque système. Ne lance ce test que sur le Lenovo de test.'
$warning.Location = New-Object Drawing.Point(30, 165)
$warning.Size = New-Object Drawing.Size(540, 85)
$warning.ForeColor = [Drawing.Color]::FromArgb(255, 205, 120)
$form.Controls.Add($warning)

$progress = New-Object Windows.Forms.ProgressBar
$progress.Location = New-Object Drawing.Point(30, 265)
$progress.Size = New-Object Drawing.Size(540, 20)
$progress.Style = 'Marquee'
$form.Controls.Add($progress)

$status = New-Object Windows.Forms.Label
$status.Text = 'Prêt à vérifier la compatibilité.'
$status.Location = New-Object Drawing.Point(30, 292)
$status.Size = New-Object Drawing.Size(540, 30)
$form.Controls.Add($status)

$installButton = New-Object Windows.Forms.Button
$installButton.Text = 'Vérifier et préparer GOS'
$installButton.Location = New-Object Drawing.Point(285, 335)
$installButton.Size = New-Object Drawing.Size(180, 34)
$installButton.BackColor = [Drawing.Color]::FromArgb(67, 136, 237)
$installButton.ForeColor = [Drawing.Color]::White
$installButton.FlatStyle = 'Flat'
$installButton.Add_Click({
    try {
        $installButton.Enabled = $false
        $status.Text = 'Vérification de la compatibilité…'
        [Windows.Forms.Application]::DoEvents()
        Test-Compatibility

        $answer = [Windows.Forms.MessageBox]::Show(
            'GOS Setup va télécharger environ 2,3 Go puis ajouter une entrée au démarrage UEFI. Il ne réduit et ne formate aucune partition. Continuer ?',
            'Confirmer la préparation', 'YesNo', 'Warning'
        )
        if ($answer -ne 'Yes') {
            $status.Text = 'Opération annulée.'
            return
        }

        Install-GosBoot $progress $status
    } catch {
        Show-Error $_.Exception.Message
        $status.Text = 'Échec — aucune installation de GOS terminée.'
    } finally {
        $installButton.Enabled = $true
    }
})
$form.Controls.Add($installButton)

$removeButton = New-Object Windows.Forms.Button
$removeButton.Text = 'Retirer l’entrée Live'
$removeButton.Location = New-Object Drawing.Point(475, 335)
$removeButton.Size = New-Object Drawing.Size(95, 34)
$removeButton.BackColor = [Drawing.Color]::FromArgb(52, 68, 93)
$removeButton.ForeColor = [Drawing.Color]::White
$removeButton.FlatStyle = 'Flat'
$removeButton.Add_Click({
    try { Remove-GosBoot } catch { Show-Error $_.Exception.Message }
})
$form.Controls.Add($removeButton)

$form.Add_Shown({
    try {
        Test-Compatibility
        $status.Text = 'Compatibilité de base détectée.'
    } catch {
        $status.Text = 'Compatibilité non confirmée : ' + $_.Exception.Message
        $installButton.Enabled = $false
    }
})

[void]$form.ShowDialog()
