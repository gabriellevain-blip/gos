# GOS Setup - programme de preparation Windows de test.`r`n# Publication verifiee : l'EXE est controle dans la release avant validation.
# Telecharge et verifie l-ISO GOS, puis ajoute une entree UEFI temporaire.
# Cette etape ne partitionne, ne reduit et ne formate jamais le disque Windows.

$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing

$ReleaseTag = 'gos-installer-test'
$OwnerRepo = 'gabriellevain-blip/gos'
$WorkDir = Join-Path $env:SystemDrive 'GOS-Setup'
$IsoPath = Join-Path $env:SystemDrive 'GOS-V1-amd64.iso'
$script:EspLetter = $null

function Show-Error([string]$Message) {
    [System.Windows.Forms.MessageBox]::Show($Message, 'GOS Setup', 'OK', 'Error') | Out-Null
}

function Run-External([string]$File, [string[]]$Arguments) {
    $process = Start-Process -FilePath $File -ArgumentList $Arguments -Wait -PassThru -NoNewWindow
    if ($process.ExitCode -ne 0) {
        throw "Echec de $File (code $($process.ExitCode))."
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
        throw 'Ce programme de test exige un demarrage UEFI. Aucun changement effectue.'
    }

    try {
        $secureBoot = Confirm-SecureBootUEFI
    } catch {
        throw 'Impossible de verifier Secure Boot. Aucun changement effectue.'
    }


    $systemDriveLetter = ($env:SystemDrive).TrimEnd(':')
    $systemPartition = Get-Partition -DriveLetter $systemDriveLetter -ErrorAction Stop
    $systemDisk = Get-Disk -Number $systemPartition.DiskNumber -ErrorAction Stop
    if ($systemDisk.PartitionStyle -ne 'GPT') {
        throw 'Le disque Windows n-est pas en GPT. Aucun changement effectue.'
    }

    $systemVolume = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
    if ([int64]$systemVolume.FreeSpace -lt 6GB) {
        throw 'Il faut au moins 6 Go libres sur le disque Windows. Aucun changement effectue.'
    }

    if (Get-Command Get-BitLockerVolume -ErrorAction SilentlyContinue) {
        try {
            $bitLocker = Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
            if ($bitLocker.ProtectionStatus -eq 'On') {
                throw 'BitLocker protege le disque Windows. Aucun changement effectue.'
            }
        } catch {
            if ($_.Exception.Message -like 'BitLocker protege*') { throw }
            throw 'Impossible de verifier BitLocker. Aucun changement effectue.'
        }
    }

    $bootEntries = & bcdedit.exe /enum all /v 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'Impossible de lire le menu de demarrage Windows. Aucun changement effectue.'
    }
    if (($bootEntries -join [Environment]::NewLine) -match '(?im)^description\s+GOS\s*$') {
        throw 'Une entree GOS existe deja dans le menu. Utilise  Retirer l-entree Live  avant de recommencer.'
    }
}

function Download-Asset([string]$Name, [string]$Destination, $StatusLabel, $ProgressBar) {
    $url = "https://github.com/$OwnerRepo/releases/download/$ReleaseTag/$Name"
    $StatusLabel.Text = "Telechargement : $Name"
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

    # Reutiliser l'ISO existante si elle correspond au checksum publie.
    if (-not (Test-Path -LiteralPath $checksumPath)) {
        Download-Asset 'GOS-V1-amd64.iso.sha256' $checksumPath $StatusLabel $ProgressBar
    }
    $expectedHash = ((Get-Content -LiteralPath $checksumPath -Raw).Trim() -split '\s+')[0].ToLowerInvariant()
    if ($expectedHash -notmatch '^[0-9a-f]{64}$') { throw 'Le fichier de verification SHA256 est invalide.' }

    $reuseIso = $false
    if ((Test-Path -LiteralPath $IsoPath) -and (Get-Item -LiteralPath $IsoPath).Length -gt 0) {
        $StatusLabel.Text = 'Verification de GOS deja telecharge...'
        [System.Windows.Forms.Application]::DoEvents()
        $reuseIso = ((Get-FileHash -LiteralPath $IsoPath -Algorithm SHA256).Hash.ToLowerInvariant() -eq $expectedHash)
    }

    if (-not $reuseIso) {
        Download-Asset 'GOS-V1-amd64.iso.part-aa' $partA $StatusLabel $ProgressBar
        Download-Asset 'GOS-V1-amd64.iso.part-ab' $partB $StatusLabel $ProgressBar
        $StatusLabel.Text = 'Assemblage et verification de GOS...'
        [System.Windows.Forms.Application]::DoEvents()
        $temporaryIso = "$IsoPath.new"
        if (Test-Path -LiteralPath $temporaryIso) { Remove-Item -LiteralPath $temporaryIso -Force }
        $output = [IO.File]::Open($temporaryIso, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
        try {
            foreach ($part in @($partA, $partB)) {
                $inputStream = [IO.File]::OpenRead($part)
                try { $inputStream.CopyTo($output) } finally { $inputStream.Dispose() }
            }
        } finally { $output.Dispose() }
        $newHash = (Get-FileHash -LiteralPath $temporaryIso -Algorithm SHA256).Hash.ToLowerInvariant()
        if ($newHash -ne $expectedHash) {
            Remove-Item -LiteralPath $temporaryIso -Force -ErrorAction SilentlyContinue
            throw 'La verification de l-ISO a echoue. Le fichier telecharge est incomplet ou altere.'
        }
        Move-Item -LiteralPath $temporaryIso -Destination $IsoPath -Force
    }
    Remove-Item -LiteralPath $partA, $partB -Force -ErrorAction SilentlyContinue

    $StatusLabel.Text = 'Preparation du demarrage Windows...'
    [System.Windows.Forms.Application]::DoEvents()

    $image = Mount-DiskImage -ImagePath $IsoPath -PassThru
    $espMounted = $false
    $createdGuid = $null
    $bootFileCopied = $false
    $assignedByGos = $false
    $efiPartition = $null

    try {
        $volume = $image | Get-Volume
        if (-not $volume.DriveLetter) {
            throw 'Impossible de lire le contenu de l-ISO.'
        }

        $isoBootDirectory = "$($volume.DriveLetter):\EFI\BOOT"
        $shimSource = Join-Path $isoBootDirectory 'BOOTX64.EFI'
        $grubSource = Join-Path $isoBootDirectory 'GRUBX64.EFI'
        if (-not (Test-Path -LiteralPath $shimSource) -or -not (Test-Path -LiteralPath $grubSource)) {
            throw 'Cette ISO ne contient pas les chargeurs UEFI signes attendus. Aucun changement effectue.'
        }

        # Identifier la partition EFI du disque qui contient Windows.
        $systemDriveLetter = $env:SystemDrive.TrimEnd(':')
        $windowsPartition = Get-Partition -DriveLetter $systemDriveLetter -ErrorAction Stop
        $efiPartitions = @(Get-Partition -DiskNumber $windowsPartition.DiskNumber -ErrorAction Stop |
            Where-Object { $_.GptType -eq '{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}' })
        if ($efiPartitions.Count -ne 1) {
            throw "Impossible d'identifier une partition EFI unique sur le disque Windows. Aucun changement effectue."
        }
        $efiPartition = $efiPartitions[0]
        if ($efiPartition.DriveLetter) {
            $script:EspLetter = ([string]$efiPartition.DriveLetter) + ':'
        } else {
            $usedLetters = @(
                Get-Volume -ErrorAction Stop |
                    Where-Object { $_.DriveLetter } |
                    ForEach-Object { ([string]$_.DriveLetter).ToUpperInvariant() }
            )
            $usedLetters += @(Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Name.ToUpperInvariant() })
            $freeLetter = @('Z','Y','X','W','V','U','T','S','R','Q','P','O','N','M','L','K','J','I','H','G','F','E','D') |
                Where-Object { $_ -notin $usedLetters } |
                Select-Object -First 1
            if (-not $freeLetter) {
                throw 'Aucune lettre libre pour acceder temporairement a la partition EFI. Aucun changement effectue.'
            }
            Add-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($freeLetter + ':\') -ErrorAction Stop
            $script:EspLetter = $freeLetter + ':'
            $assignedByGos = $true
        }
        $espMounted = $true
        if (-not (Test-Path -LiteralPath (Join-Path $script:EspLetter 'EFI'))) {
            throw "La partition EFI identifiee n'est pas accessible sur $script:EspLetter."
        }
        $debianConfigDirectory = Join-Path $EspLetter 'EFI\debian'
        if (Test-Path -LiteralPath $debianConfigDirectory) {
            throw 'Un dossier EFI\debian existe deja sur ce PC. Par securite, GOS ne le modifiera pas.'
        }

        $targetDirectory = Join-Path $EspLetter 'EFI\GOS'
        New-Item -ItemType Directory -Force -Path $targetDirectory | Out-Null
        Copy-Item -LiteralPath $shimSource -Destination (Join-Path $targetDirectory 'shimx64.efi') -Force
        Copy-Item -LiteralPath $grubSource -Destination (Join-Path $targetDirectory 'grubx64.efi') -Force
        $bootFileCopied = $true

        New-Item -ItemType Directory -Force -Path $debianConfigDirectory | Out-Null
        $gosGrubConfig = @'
set timeout=10
set default=0

search --no-floppy --file --set=gosdisk /GOS-V1-amd64.iso
if [ -z "$gosdisk" ]; then
    echo "ISO GOS introuvable sur le disque Windows."
    sleep 8
    reboot
fi

loopback gosiso ($gosdisk)/GOS-V1-amd64.iso
linux (gosiso)/live/vmlinuz boot=live components findiso=/GOS-V1-amd64.iso quiet splash persistence
initrd (gosiso)/live/initrd.img
'@
        Set-Content -LiteralPath (Join-Path $debianConfigDirectory 'grub.cfg') -Value $gosGrubConfig -Encoding ASCII

        $backupPath = Join-Path $WorkDir ("GOS-BCD-backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bcd')
        Run-External 'bcdedit.exe' @('/export', $backupPath)

        $createOutput = & bcdedit.exe /create /d 'GOS' /application BOOTAPP 2>&1
        if ($LASTEXITCODE -ne 0) {
            throw "Windows n-a pas pu creer l-entree GOS : $createOutput"
        }

        $guidMatch = [regex]::Match(($createOutput -join [Environment]::NewLine), '\{[0-9a-fA-F-]{36}\}')
        if (-not $guidMatch.Success) {
            throw 'Identifiant de demarrage GOS introuvable.'
        }
        $createdGuid = $guidMatch.Value

        try {
            Run-External 'bcdedit.exe' @('/set', $createdGuid, 'device', "partition=$EspLetter")
            Run-External 'bcdedit.exe' @('/set', $createdGuid, 'path', '\EFI\GOS\shimx64.efi')
            # Enregistrer GOS dans le menu du microprogramme UEFI, pas dans
            # le menu interne de Windows Boot Manager. Celui-ci ne sait pas
            # correctement chainloader shim Linux sur certaines machines
            # (erreur 0xc000007b). Le firmware lance shim directement.
            Run-External 'bcdedit.exe' @('/set', '{fwbootmgr}', 'displayorder', $createdGuid, '/addlast')
        } catch {
            & bcdedit.exe /delete $createdGuid /cleanup | Out-Null
            $createdGuid = $null
            throw
        }

        $StatusLabel.Text = 'GOS est pret. Redemarre le PC et choisis GOS.'
        $ProgressBar.Style = 'Continuous'
        $ProgressBar.Value = 100

        [System.Windows.Forms.MessageBox]::Show(
            "GOS a ete ajoute au menu de demarrage." + [Environment]::NewLine + [Environment]::NewLine +
            "Au redemarrage, choisis GOS. Une fois sur le bureau GOS, clique sur  Installer GOS  pour lancer l-installation." + [Environment]::NewLine + [Environment]::NewLine +
            "Aucune partition Windows n-a ete redimensionnee ni formatee.",
            'GOS Setup - pret', 'OK', 'Information'
        ) | Out-Null
    } finally {
        Dismount-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue
        if ($assignedByGos -and $efiPartition) {
            Remove-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($script:EspLetter + '\') -ErrorAction SilentlyContinue
        }
        if ($createdGuid) {
            # L-entree est conservee uniquement si toute sa configuration a reussi.
        } elseif ($bootFileCopied -and $espMounted) {
            # Le dossier EFI peut rester sans entree ; il ne modifie pas les partitions.
        }
    }
}

function Get-GosBootEntryGuid {
    $allEntries = & bcdedit.exe /enum all /v 2>&1
    if ($LASTEXITCODE -ne 0) {
        throw 'Impossible de lire le menu de demarrage Windows.'
    }

    # Ne pas decouper la sortie selon les lignes vides : leur format varie
    # selon la langue et la version de Windows. Verifier chaque identifiant.
    $identifiers = [regex]::Matches(($allEntries -join [Environment]::NewLine), '(?i)\{[0-9a-f-]{36}\}') |
        ForEach-Object { $_.Value } | Select-Object -Unique

    foreach ($candidate in $identifiers) {
        $entry = & bcdedit.exe /enum $candidate /v 2>&1
        if ($LASTEXITCODE -ne 0) { continue }

        $entryText = $entry -join [Environment]::NewLine
        # Le libelle peut varier selon la langue de Windows. Le chemin EFI
        # exact reste un identifiant fiable de l'entree creee par GOS Setup.
        $isGosDescription = $entryText -match '(?im)^\s*description\s+GOS\s*
    return $null
}

function Remove-GosBoot {
    $guid = Get-GosBootEntryGuid
    if (-not $guid) {
        throw 'Aucune entree GOS identifiee dans le menu Windows. Aucune modification effectuee.'
    }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        'Retirer uniquement l-entree GOS du menu de demarrage ? Les fichiers Windows et les partitions ne seront pas touches.',
        'Retirer le demarrage Live', 'YesNo', 'Warning'
    )
    if ($answer -ne 'Yes') { return }

    # Identifier exactement la partition EFI du disque Windows.
    $systemDriveLetter = $env:SystemDrive.TrimEnd(':')
    $windowsPartition = Get-Partition -DriveLetter $systemDriveLetter -ErrorAction Stop
    $efiPartitions = @(Get-Partition -DiskNumber $windowsPartition.DiskNumber -ErrorAction Stop |
        Where-Object { $_.GptType -eq '{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}' })
    if ($efiPartitions.Count -ne 1) {
        throw 'Impossible d-identifier la partition EFI de Windows. Entree non supprimee.'
    }
    $efiPartition = $efiPartitions[0]
    $cleanupLetter = $null
    $assignedByGos = $false

    try {
        if ($efiPartition.DriveLetter) {
            $cleanupLetter = ([string]$efiPartition.DriveLetter) + ':'
        } else {
            $usedLetters = @(
                Get-Volume -ErrorAction Stop |
                    Where-Object { $_.DriveLetter } |
                    ForEach-Object { ([string]$_.DriveLetter).ToUpperInvariant() }
            )
            $usedLetters += @(Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Name.ToUpperInvariant() })
            $freeLetter = @('Z','Y','X','W','V','U','T','S','R','Q','P','O','N','M','L','K','J','I','H','G','F','E','D') |
                Where-Object { $_ -notin $usedLetters } |
                Select-Object -First 1
            if (-not $freeLetter) { throw 'Aucune lettre libre pour acceder a la partition EFI.' }
            Add-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($freeLetter + ':\') -ErrorAction Stop
            $cleanupLetter = $freeLetter + ':'
            $assignedByGos = $true
        }

        if (-not (Test-Path -LiteralPath (Join-Path $cleanupLetter 'EFI'))) {
            throw 'La partition EFI n-est pas accessible. Entree non supprimee.'
        }

        # Verifier a nouveau l'entree juste avant de la retirer.
        $entry = & bcdedit.exe /enum $guid /v 2>&1
        if ($LASTEXITCODE -ne 0 -or
            (($entry -join [Environment]::NewLine) -notmatch '(?im)^\s*description\s+GOS\s*$')) {
            throw 'L-entree GOS a change. Aucune suppression effectuee.'
        }

        # Retirer GOS de l'ordre du firmware UEFI (et non de celui de Windows).
        & bcdedit.exe /set '{fwbootmgr}' displayorder $guid /remove 2>&1 | Out-Null
        Run-External 'bcdedit.exe' @('/delete', $guid, '/cleanup')

        $gosDirectory = Join-Path $cleanupLetter 'EFI\GOS'
        foreach ($file in @('shimx64.efi', 'grubx64.efi', 'GOSBOOT.EFI')) {
            $path = Join-Path $gosDirectory $file
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        }
        if ((Test-Path -LiteralPath $gosDirectory) -and
            (Get-ChildItem -LiteralPath $gosDirectory -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $gosDirectory -Force
        }

        # Ne toucher a EFI/debian/grub.cfg que s'il s'agit de notre configuration GOS.
        $debianDirectory = Join-Path $cleanupLetter 'EFI\debian'
        $gosConfig = Join-Path $debianDirectory 'grub.cfg'
        if (Test-Path -LiteralPath $gosConfig) {
            $configText = Get-Content -LiteralPath $gosConfig -Raw
            if ($configText -match 'GOS-V1-amd64\.iso') {
                Remove-Item -LiteralPath $gosConfig -Force
            }
        }
        if ((Test-Path -LiteralPath $debianDirectory) -and
            (Get-ChildItem -LiteralPath $debianDirectory -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $debianDirectory -Force
        }
    } finally {
        if ($assignedByGos -and $cleanupLetter) {
            Remove-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($cleanupLetter + '\') -ErrorAction SilentlyContinue
        }
    }

    [System.Windows.Forms.MessageBox]::Show('L-entree de demarrage GOS et ses fichiers associes ont ete retires. Windows et ses partitions sont conserves.', 'GOS Setup') | Out-Null
}

# Journal local pour que toute erreur reste visible et exploitable.
$LogPath = Join-Path $env:TEMP 'GOS-Setup.log'
try {
    "[$(Get-Date -Format o)] Demarrage GOS Setup" | Set-Content -LiteralPath $LogPath -Encoding UTF8
} catch {}

if (-not (Test-Admin)) {
    try {
        $currentExe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if ([IO.Path]::GetExtension($currentExe) -ieq '.exe') {
            Start-Process -FilePath $currentExe -Verb RunAs
        } else {
            $elevatedArguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
            Start-Process powershell.exe -Verb RunAs -ArgumentList $elevatedArguments
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show("GOS Setup n'a pas pu obtenir les droits administrateur." + [Environment]::NewLine + $_.Exception.Message, 'GOS Setup', 'OK', 'Error') | Out-Null
    }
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
$title.Text = 'Installer GOS a cote de Windows'
$title.Font = New-Object Drawing.Font('Segoe UI', 19, [Drawing.FontStyle]::Bold)
$title.Location = New-Object Drawing.Point(28, 22)
$title.Size = New-Object Drawing.Size(550, 42)
$form.Controls.Add($title)

$description = New-Object Windows.Forms.Label
$description.Text = 'GOS Setup verifie le PC, telecharge GOS et ajoute son demarrage au menu Windows. Cette etape ne modifie aucune partition.'
$description.Location = New-Object Drawing.Point(30, 82)
$description.Size = New-Object Drawing.Size(540, 70)
$form.Controls.Add($description)

$warning = New-Object Windows.Forms.Label
$warning.Text = 'Version de test : UEFI requis. Secure Boot reste active : GOS utilise un demarrage UEFI signe. BitLocker ne doit pas proteger le disque systeme. Ne lance ce test que sur le Lenovo de test.'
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
$status.Text = 'Pret a verifier la compatibilite.'
$status.Location = New-Object Drawing.Point(30, 292)
$status.Size = New-Object Drawing.Size(540, 30)
$form.Controls.Add($status)

$installButton = New-Object Windows.Forms.Button
$installButton.Text = 'Verifier et preparer GOS'
$installButton.Location = New-Object Drawing.Point(225, 335)
$installButton.Size = New-Object Drawing.Size(190, 34)
$installButton.BackColor = [Drawing.Color]::FromArgb(67, 136, 237)
$installButton.ForeColor = [Drawing.Color]::White
$installButton.FlatStyle = 'Flat'
$installButton.Add_Click({
    try {
        $installButton.Enabled = $false
        $status.Text = 'Verification de la compatibilite...'
        [Windows.Forms.Application]::DoEvents()
        Test-Compatibility

        $answer = [Windows.Forms.MessageBox]::Show(
            'GOS Setup va telecharger environ 2,3 Go puis ajouter une entree UEFI signee au demarrage. Il ne reduit et ne formate aucune partition. Continuer ?',
            'Confirmer la preparation', 'YesNo', 'Warning'
        )
        if ($answer -ne 'Yes') {
            $status.Text = 'Operation annulee.'
            return
        }

        Install-GosBoot $progress $status
    } catch {
        Show-Error $_.Exception.Message
        $status.Text = 'Echec - aucune installation de GOS terminee.'
    } finally {
        $installButton.Enabled = $true
    }
})
$form.Controls.Add($installButton)

$removeButton = New-Object Windows.Forms.Button
$removeButton.Text = 'Retirer l-entree Live'
$removeButton.Location = New-Object Drawing.Point(425, 335)
$removeButton.Size = New-Object Drawing.Size(145, 34)
$removeButton.BackColor = [Drawing.Color]::FromArgb(52, 68, 93)
$removeButton.ForeColor = [Drawing.Color]::White
$removeButton.FlatStyle = 'Flat'
$removeButton.Add_Click({
    try {
        $removeButton.Enabled = $false
        $status.Text = 'Recherche de l-entree de demarrage GOS...'
        [Windows.Forms.Application]::DoEvents()
        Remove-GosBoot
        $status.Text = 'Nettoyage du demarrage termine.'
    } catch {
        $details = $_.Exception.ToString()
        try { "[$(Get-Date -Format o)] Retrait GOS : $details" | Add-Content -LiteralPath $LogPath -Encoding UTF8 } catch {}
        Show-Error ($_.Exception.Message + [Environment]::NewLine + [Environment]::NewLine + "Journal : " + $LogPath)
        $status.Text = 'Le retrait de GOS n-a pas abouti. Aucun autre element n-a ete modifie.'
    } finally {
        $removeButton.Enabled = $true
    }
})
$form.Controls.Add($removeButton)

$form.Add_Shown({
    try {
        Test-Compatibility
        $status.Text = 'Compatibilite de base detectee.'
    } catch {
        $status.Text = 'Compatibilite non confirmee : ' + $_.Exception.Message
        $installButton.Enabled = $false
        try { "[$(Get-Date -Format o)] Compatibilite : $($_.Exception.ToString())" | Add-Content -LiteralPath $LogPath -Encoding UTF8 } catch {}
    }
})

try {
    [void]$form.ShowDialog()
} catch {
    $details = $_.Exception.ToString()
    try { "[$(Get-Date -Format o)] ERREUR FATALE : $details" | Add-Content -LiteralPath $LogPath -Encoding UTF8 } catch {}
    [System.Windows.Forms.MessageBox]::Show("GOS Setup a rencontre une erreur :" + [Environment]::NewLine + [Environment]::NewLine + $details + [Environment]::NewLine + "Journal : " + $LogPath, 'GOS Setup - erreur', 'OK', 'Error') | Out-Null
}

        $isGosEfiPath = $entryText -match '(?im)^\s*path\s+\\EFI\\GOS\\shimx64\.efi\s*
    return $null
}

function Remove-GosBoot {
    $guid = Get-GosBootEntryGuid
    if (-not $guid) {
        throw 'Aucune entree GOS identifiee dans le menu Windows. Aucune modification effectuee.'
    }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        'Retirer uniquement l-entree GOS du menu de demarrage ? Les fichiers Windows et les partitions ne seront pas touches.',
        'Retirer le demarrage Live', 'YesNo', 'Warning'
    )
    if ($answer -ne 'Yes') { return }

    # Identifier exactement la partition EFI du disque Windows.
    $systemDriveLetter = $env:SystemDrive.TrimEnd(':')
    $windowsPartition = Get-Partition -DriveLetter $systemDriveLetter -ErrorAction Stop
    $efiPartitions = @(Get-Partition -DiskNumber $windowsPartition.DiskNumber -ErrorAction Stop |
        Where-Object { $_.GptType -eq '{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}' })
    if ($efiPartitions.Count -ne 1) {
        throw 'Impossible d-identifier la partition EFI de Windows. Entree non supprimee.'
    }
    $efiPartition = $efiPartitions[0]
    $cleanupLetter = $null
    $assignedByGos = $false

    try {
        if ($efiPartition.DriveLetter) {
            $cleanupLetter = ([string]$efiPartition.DriveLetter) + ':'
        } else {
            $usedLetters = @(
                Get-Volume -ErrorAction Stop |
                    Where-Object { $_.DriveLetter } |
                    ForEach-Object { ([string]$_.DriveLetter).ToUpperInvariant() }
            )
            $usedLetters += @(Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Name.ToUpperInvariant() })
            $freeLetter = @('Z','Y','X','W','V','U','T','S','R','Q','P','O','N','M','L','K','J','I','H','G','F','E','D') |
                Where-Object { $_ -notin $usedLetters } |
                Select-Object -First 1
            if (-not $freeLetter) { throw 'Aucune lettre libre pour acceder a la partition EFI.' }
            Add-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($freeLetter + ':\') -ErrorAction Stop
            $cleanupLetter = $freeLetter + ':'
            $assignedByGos = $true
        }

        if (-not (Test-Path -LiteralPath (Join-Path $cleanupLetter 'EFI'))) {
            throw 'La partition EFI n-est pas accessible. Entree non supprimee.'
        }

        # Verifier a nouveau l'entree juste avant de la retirer.
        $entry = & bcdedit.exe /enum $guid /v 2>&1
        if ($LASTEXITCODE -ne 0 -or
            (($entry -join [Environment]::NewLine) -notmatch '(?im)^\s*description\s+GOS\s*$')) {
            throw 'L-entree GOS a change. Aucune suppression effectuee.'
        }

        Run-External 'bcdedit.exe' @('/displayorder', $guid, '/remove')
        Run-External 'bcdedit.exe' @('/delete', $guid, '/cleanup')

        $gosDirectory = Join-Path $cleanupLetter 'EFI\GOS'
        foreach ($file in @('shimx64.efi', 'grubx64.efi', 'GOSBOOT.EFI')) {
            $path = Join-Path $gosDirectory $file
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        }
        if ((Test-Path -LiteralPath $gosDirectory) -and
            (Get-ChildItem -LiteralPath $gosDirectory -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $gosDirectory -Force
        }

        # Ne toucher a EFI/debian/grub.cfg que s'il s'agit de notre configuration GOS.
        $debianDirectory = Join-Path $cleanupLetter 'EFI\debian'
        $gosConfig = Join-Path $debianDirectory 'grub.cfg'
        if (Test-Path -LiteralPath $gosConfig) {
            $configText = Get-Content -LiteralPath $gosConfig -Raw
            if ($configText -match 'GOS-V1-amd64\.iso') {
                Remove-Item -LiteralPath $gosConfig -Force
            }
        }
        if ((Test-Path -LiteralPath $debianDirectory) -and
            (Get-ChildItem -LiteralPath $debianDirectory -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $debianDirectory -Force
        }
    } finally {
        if ($assignedByGos -and $cleanupLetter) {
            Remove-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($cleanupLetter + '\') -ErrorAction SilentlyContinue
        }
    }

    [System.Windows.Forms.MessageBox]::Show('L-entree de demarrage GOS et ses fichiers associes ont ete retires. Windows et ses partitions sont conserves.', 'GOS Setup') | Out-Null
}

# Journal local pour que toute erreur reste visible et exploitable.
$LogPath = Join-Path $env:TEMP 'GOS-Setup.log'
try {
    "[$(Get-Date -Format o)] Demarrage GOS Setup" | Set-Content -LiteralPath $LogPath -Encoding UTF8
} catch {}

if (-not (Test-Admin)) {
    try {
        $currentExe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if ([IO.Path]::GetExtension($currentExe) -ieq '.exe') {
            Start-Process -FilePath $currentExe -Verb RunAs
        } else {
            $elevatedArguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
            Start-Process powershell.exe -Verb RunAs -ArgumentList $elevatedArguments
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show("GOS Setup n'a pas pu obtenir les droits administrateur." + [Environment]::NewLine + $_.Exception.Message, 'GOS Setup', 'OK', 'Error') | Out-Null
    }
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
$title.Text = 'Installer GOS a cote de Windows'
$title.Font = New-Object Drawing.Font('Segoe UI', 19, [Drawing.FontStyle]::Bold)
$title.Location = New-Object Drawing.Point(28, 22)
$title.Size = New-Object Drawing.Size(550, 42)
$form.Controls.Add($title)

$description = New-Object Windows.Forms.Label
$description.Text = 'GOS Setup verifie le PC, telecharge GOS et ajoute son demarrage au menu Windows. Cette etape ne modifie aucune partition.'
$description.Location = New-Object Drawing.Point(30, 82)
$description.Size = New-Object Drawing.Size(540, 70)
$form.Controls.Add($description)

$warning = New-Object Windows.Forms.Label
$warning.Text = 'Version de test : UEFI requis. Secure Boot reste active : GOS utilise un demarrage UEFI signe. BitLocker ne doit pas proteger le disque systeme. Ne lance ce test que sur le Lenovo de test.'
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
$status.Text = 'Pret a verifier la compatibilite.'
$status.Location = New-Object Drawing.Point(30, 292)
$status.Size = New-Object Drawing.Size(540, 30)
$form.Controls.Add($status)

$installButton = New-Object Windows.Forms.Button
$installButton.Text = 'Verifier et preparer GOS'
$installButton.Location = New-Object Drawing.Point(285, 335)
$installButton.Size = New-Object Drawing.Size(180, 34)
$installButton.BackColor = [Drawing.Color]::FromArgb(67, 136, 237)
$installButton.ForeColor = [Drawing.Color]::White
$installButton.FlatStyle = 'Flat'
$installButton.Add_Click({
    try {
        $installButton.Enabled = $false
        $status.Text = 'Verification de la compatibilite...'
        [Windows.Forms.Application]::DoEvents()
        Test-Compatibility

        $answer = [Windows.Forms.MessageBox]::Show(
            'GOS Setup va telecharger environ 2,3 Go puis ajouter une entree UEFI signee au demarrage. Il ne reduit et ne formate aucune partition. Continuer ?',
            'Confirmer la preparation', 'YesNo', 'Warning'
        )
        if ($answer -ne 'Yes') {
            $status.Text = 'Operation annulee.'
            return
        }

        Install-GosBoot $progress $status
    } catch {
        Show-Error $_.Exception.Message
        $status.Text = 'Echec - aucune installation de GOS terminee.'
    } finally {
        $installButton.Enabled = $true
    }
})
$form.Controls.Add($installButton)

$removeButton = New-Object Windows.Forms.Button
$removeButton.Text = 'Retirer l-entree Live'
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
        $status.Text = 'Compatibilite de base detectee.'
    } catch {
        $status.Text = 'Compatibilite non confirmee : ' + $_.Exception.Message
        $installButton.Enabled = $false
        try { "[$(Get-Date -Format o)] Compatibilite : $($_.Exception.ToString())" | Add-Content -LiteralPath $LogPath -Encoding UTF8 } catch {}
    }
})

try {
    [void]$form.ShowDialog()
} catch {
    $details = $_.Exception.ToString()
    try { "[$(Get-Date -Format o)] ERREUR FATALE : $details" | Add-Content -LiteralPath $LogPath -Encoding UTF8 } catch {}
    [System.Windows.Forms.MessageBox]::Show("GOS Setup a rencontre une erreur :" + [Environment]::NewLine + [Environment]::NewLine + $details + [Environment]::NewLine + "Journal : " + $LogPath, 'GOS Setup - erreur', 'OK', 'Error') | Out-Null
}

        if ($isGosDescription -or $isGosEfiPath) {
            return $candidate
        }
    }
    return $null
}

function Remove-GosBoot {
    $guid = Get-GosBootEntryGuid
    if (-not $guid) {
        throw 'Aucune entree GOS identifiee dans le menu Windows. Aucune modification effectuee.'
    }

    $answer = [System.Windows.Forms.MessageBox]::Show(
        'Retirer uniquement l-entree GOS du menu de demarrage ? Les fichiers Windows et les partitions ne seront pas touches.',
        'Retirer le demarrage Live', 'YesNo', 'Warning'
    )
    if ($answer -ne 'Yes') { return }

    # Identifier exactement la partition EFI du disque Windows.
    $systemDriveLetter = $env:SystemDrive.TrimEnd(':')
    $windowsPartition = Get-Partition -DriveLetter $systemDriveLetter -ErrorAction Stop
    $efiPartitions = @(Get-Partition -DiskNumber $windowsPartition.DiskNumber -ErrorAction Stop |
        Where-Object { $_.GptType -eq '{C12A7328-F81F-11D2-BA4B-00A0C93EC93B}' })
    if ($efiPartitions.Count -ne 1) {
        throw 'Impossible d-identifier la partition EFI de Windows. Entree non supprimee.'
    }
    $efiPartition = $efiPartitions[0]
    $cleanupLetter = $null
    $assignedByGos = $false

    try {
        if ($efiPartition.DriveLetter) {
            $cleanupLetter = ([string]$efiPartition.DriveLetter) + ':'
        } else {
            $usedLetters = @(
                Get-Volume -ErrorAction Stop |
                    Where-Object { $_.DriveLetter } |
                    ForEach-Object { ([string]$_.DriveLetter).ToUpperInvariant() }
            )
            $usedLetters += @(Get-PSDrive -PSProvider FileSystem | ForEach-Object { $_.Name.ToUpperInvariant() })
            $freeLetter = @('Z','Y','X','W','V','U','T','S','R','Q','P','O','N','M','L','K','J','I','H','G','F','E','D') |
                Where-Object { $_ -notin $usedLetters } |
                Select-Object -First 1
            if (-not $freeLetter) { throw 'Aucune lettre libre pour acceder a la partition EFI.' }
            Add-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($freeLetter + ':\') -ErrorAction Stop
            $cleanupLetter = $freeLetter + ':'
            $assignedByGos = $true
        }

        if (-not (Test-Path -LiteralPath (Join-Path $cleanupLetter 'EFI'))) {
            throw 'La partition EFI n-est pas accessible. Entree non supprimee.'
        }

        # Verifier a nouveau l'entree juste avant de la retirer.
        $entry = & bcdedit.exe /enum $guid /v 2>&1
        if ($LASTEXITCODE -ne 0 -or
            (($entry -join [Environment]::NewLine) -notmatch '(?im)^\s*description\s+GOS\s*$')) {
            throw 'L-entree GOS a change. Aucune suppression effectuee.'
        }

        Run-External 'bcdedit.exe' @('/displayorder', $guid, '/remove')
        Run-External 'bcdedit.exe' @('/delete', $guid, '/cleanup')

        $gosDirectory = Join-Path $cleanupLetter 'EFI\GOS'
        foreach ($file in @('shimx64.efi', 'grubx64.efi', 'GOSBOOT.EFI')) {
            $path = Join-Path $gosDirectory $file
            if (Test-Path -LiteralPath $path) { Remove-Item -LiteralPath $path -Force }
        }
        if ((Test-Path -LiteralPath $gosDirectory) -and
            (Get-ChildItem -LiteralPath $gosDirectory -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $gosDirectory -Force
        }

        # Ne toucher a EFI/debian/grub.cfg que s'il s'agit de notre configuration GOS.
        $debianDirectory = Join-Path $cleanupLetter 'EFI\debian'
        $gosConfig = Join-Path $debianDirectory 'grub.cfg'
        if (Test-Path -LiteralPath $gosConfig) {
            $configText = Get-Content -LiteralPath $gosConfig -Raw
            if ($configText -match 'GOS-V1-amd64\.iso') {
                Remove-Item -LiteralPath $gosConfig -Force
            }
        }
        if ((Test-Path -LiteralPath $debianDirectory) -and
            (Get-ChildItem -LiteralPath $debianDirectory -Force | Measure-Object).Count -eq 0) {
            Remove-Item -LiteralPath $debianDirectory -Force
        }
    } finally {
        if ($assignedByGos -and $cleanupLetter) {
            Remove-PartitionAccessPath -DiskNumber $efiPartition.DiskNumber -PartitionNumber $efiPartition.PartitionNumber -AccessPath ($cleanupLetter + '\') -ErrorAction SilentlyContinue
        }
    }

    [System.Windows.Forms.MessageBox]::Show('L-entree de demarrage GOS et ses fichiers associes ont ete retires. Windows et ses partitions sont conserves.', 'GOS Setup') | Out-Null
}

# Journal local pour que toute erreur reste visible et exploitable.
$LogPath = Join-Path $env:TEMP 'GOS-Setup.log'
try {
    "[$(Get-Date -Format o)] Demarrage GOS Setup" | Set-Content -LiteralPath $LogPath -Encoding UTF8
} catch {}

if (-not (Test-Admin)) {
    try {
        $currentExe = [Diagnostics.Process]::GetCurrentProcess().MainModule.FileName
        if ([IO.Path]::GetExtension($currentExe) -ieq '.exe') {
            Start-Process -FilePath $currentExe -Verb RunAs
        } else {
            $elevatedArguments = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
            Start-Process powershell.exe -Verb RunAs -ArgumentList $elevatedArguments
        }
    } catch {
        [System.Windows.Forms.MessageBox]::Show("GOS Setup n'a pas pu obtenir les droits administrateur." + [Environment]::NewLine + $_.Exception.Message, 'GOS Setup', 'OK', 'Error') | Out-Null
    }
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
$title.Text = 'Installer GOS a cote de Windows'
$title.Font = New-Object Drawing.Font('Segoe UI', 19, [Drawing.FontStyle]::Bold)
$title.Location = New-Object Drawing.Point(28, 22)
$title.Size = New-Object Drawing.Size(550, 42)
$form.Controls.Add($title)

$description = New-Object Windows.Forms.Label
$description.Text = 'GOS Setup verifie le PC, telecharge GOS et ajoute son demarrage au menu Windows. Cette etape ne modifie aucune partition.'
$description.Location = New-Object Drawing.Point(30, 82)
$description.Size = New-Object Drawing.Size(540, 70)
$form.Controls.Add($description)

$warning = New-Object Windows.Forms.Label
$warning.Text = 'Version de test : UEFI requis. Secure Boot reste active : GOS utilise un demarrage UEFI signe. BitLocker ne doit pas proteger le disque systeme. Ne lance ce test que sur le Lenovo de test.'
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
$status.Text = 'Pret a verifier la compatibilite.'
$status.Location = New-Object Drawing.Point(30, 292)
$status.Size = New-Object Drawing.Size(540, 30)
$form.Controls.Add($status)

$installButton = New-Object Windows.Forms.Button
$installButton.Text = 'Verifier et preparer GOS'
$installButton.Location = New-Object Drawing.Point(285, 335)
$installButton.Size = New-Object Drawing.Size(180, 34)
$installButton.BackColor = [Drawing.Color]::FromArgb(67, 136, 237)
$installButton.ForeColor = [Drawing.Color]::White
$installButton.FlatStyle = 'Flat'
$installButton.Add_Click({
    try {
        $installButton.Enabled = $false
        $status.Text = 'Verification de la compatibilite...'
        [Windows.Forms.Application]::DoEvents()
        Test-Compatibility

        $answer = [Windows.Forms.MessageBox]::Show(
            'GOS Setup va telecharger environ 2,3 Go puis ajouter une entree UEFI signee au demarrage. Il ne reduit et ne formate aucune partition. Continuer ?',
            'Confirmer la preparation', 'YesNo', 'Warning'
        )
        if ($answer -ne 'Yes') {
            $status.Text = 'Operation annulee.'
            return
        }

        Install-GosBoot $progress $status
    } catch {
        Show-Error $_.Exception.Message
        $status.Text = 'Echec - aucune installation de GOS terminee.'
    } finally {
        $installButton.Enabled = $true
    }
})
$form.Controls.Add($installButton)

$removeButton = New-Object Windows.Forms.Button
$removeButton.Text = 'Retirer l-entree Live'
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
        $status.Text = 'Compatibilite de base detectee.'
    } catch {
        $status.Text = 'Compatibilite non confirmee : ' + $_.Exception.Message
        $installButton.Enabled = $false
        try { "[$(Get-Date -Format o)] Compatibilite : $($_.Exception.ToString())" | Add-Content -LiteralPath $LogPath -Encoding UTF8 } catch {}
    }
})

try {
    [void]$form.ShowDialog()
} catch {
    $details = $_.Exception.ToString()
    try { "[$(Get-Date -Format o)] ERREUR FATALE : $details" | Add-Content -LiteralPath $LogPath -Encoding UTF8 } catch {}
    [System.Windows.Forms.MessageBox]::Show("GOS Setup a rencontre une erreur :" + [Environment]::NewLine + [Environment]::NewLine + $details + [Environment]::NewLine + "Journal : " + $LogPath, 'GOS Setup - erreur', 'OK', 'Error') | Out-Null
}
