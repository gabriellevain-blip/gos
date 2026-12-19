# GOS Setup — bootstrapper Windows de test.
# Télécharge et vérifie l'ISO, puis ajoute un démarrage GOS sans partitionner Windows.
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
function Run-External([string]$File, [string[]]$Args) {
    $p = Start-Process -FilePath $File -ArgumentList $Args -Wait -PassThru -NoNewWindow
    if ($p.ExitCode -ne 0) { throw "Échec de $File (code $($p.ExitCode))." }
}
function Test-Admin {
    $id = [Security.Principal.WindowsIdentity]::GetCurrent()
    $p = [Security.Principal.WindowsPrincipal]::new($id)
    return $p.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
}
function Test-Compatibility {
    $fw = (Get-ComputerInfo -Property BiosFirmwareType).BiosFirmwareType
    if ("$fw" -notmatch 'Uefi') { throw 'Ce programme de test exige un démarrage UEFI. Aucun changement effectué.' }
    try { $secure = Confirm-SecureBootUEFI } catch { throw 'Impossible de vérifier Secure Boot. Aucun changement effectué.' }
    if ($secure) { throw 'Secure Boot est activé. Le chargeur GOS de test n’est pas signé. Aucun changement effectué.' }
    $system = Get-Partition -DriveLetter $env:SystemDrive.TrimEnd(':') -ErrorAction Stop
    $disk = Get-Disk -Number $system.DiskNumber -ErrorAction Stop
    if ($disk.PartitionStyle -ne 'GPT') { throw 'Le disque Windows n’est pas en GPT. Aucun changement effectué.' }
    $systemVolume = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
    if ([int64]$systemVolume.FreeSpace -lt 6GB) { throw 'Il faut au moins 6 Go libres sur le disque Windows pour télécharger et préparer GOS. Aucun changement effectué.' }
    try {
        $bl = Get-BitLockerVolume -MountPoint $env:SystemDrive -ErrorAction Stop
        if ($bl.ProtectionStatus -eq 'On') { throw 'BitLocker protège le disque Windows. Sauvegarde la clé de récupération et suspends BitLocker avant de relancer GOS Setup.' }
    } catch {
        if ($_.Exception.Message -like 'BitLocker protège*') { throw }
    }
    $bootEntries = & bcdedit.exe /enum all /v 2>&1
    if (($bootEntries -join [Environment]::NewLine) -match '(?im)^description\s+GOS\s*}
function Download-Asset([string]$Name, [string]$Destination, $StatusLabel, $ProgressBar) {
    $url = "https://github.com/$OwnerRepo/releases/download/$ReleaseTag/$Name"
    $StatusLabel.Text = "Téléchargement : $Name"
    $ProgressBar.Style = 'Continuous'
    $ProgressBar.Value = 0
    [System.Windows.Forms.Application]::DoEvents()
    $client = New-Object System.Net.WebClient
    $client.Headers.Add('User-Agent', 'GOS-Setup')
    $client.add_DownloadProgressChanged({
        param($sender, $event)
        $ProgressBar.Value = [Math]::Max(0, [Math]::Min(100, $event.ProgressPercentage))
        [System.Windows.Forms.Application]::DoEvents()
    })
    try {
        $task = $client.DownloadFileTaskAsync([Uri]$url, $Destination)
        while (-not $task.IsCompleted) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 100
        }
        $task.GetAwaiter().GetResult()
    } finally {
        $client.Dispose()
    }
}
function Install-GosBoot($ProgressBar, $StatusLabel) {
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    $partA = "$IsoPath.part-aa"
    $partB = "$IsoPath.part-ab"
    Download-Asset 'GOS-V1-amd64.iso.part-aa' $partA $StatusLabel $ProgressBar
    Download-Asset 'GOS-V1-amd64.iso.part-ab' $partB $StatusLabel $ProgressBar
    Download-Asset 'GOS-V1-amd64.iso.sha256' "$IsoPath.sha256" $StatusLabel $ProgressBar

    $StatusLabel.Text = 'Assemblage et vérification de GOS…'
    [System.Windows.Forms.Application]::DoEvents()
    $out = [IO.File]::Open($IsoPath, [IO.FileMode]::Create, [IO.FileAccess]::Write)
    try {
        foreach ($part in @($partA, $partB)) {
            $input = [IO.File]::OpenRead($part)
            try { $input.CopyTo($out) } finally { $input.Dispose() }
        }
    } finally { $out.Dispose() }
    $expected = ((Get-Content "$IsoPath.sha256" -Raw).Trim() -split '\s+')[0].ToLowerInvariant()
    $actual = (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $expected) { throw 'La vérification de l’ISO a échoué. Le fichier téléchargé est incomplet ou altéré.' }
    Remove-Item -LiteralPath $partA, $partB, "$IsoPath.sha256" -Force -ErrorAction SilentlyContinue

    $StatusLabel.Text = 'Préparation du démarrage Windows…'
    [System.Windows.Forms.Application]::DoEvents()
    $mount = Mount-DiskImage -ImagePath $IsoPath -PassThru
    $espMounted = $false
    $guid = $null
    try {
        $volume = $mount | Get-Volume
        if (-not $volume.DriveLetter) { throw 'Impossible de lire le contenu de l’ISO.' }
        $bootSource = "$($volume.DriveLetter):\EFI\GOS\GOSBOOT.EFI"
        if (-not (Test-Path -LiteralPath $bootSource)) { throw 'Cette ISO ne contient pas le chargeur UEFI GOS attendu.' }
        Run-External 'mountvol.exe' @($EspLetter, '/S')
        $espMounted = $true
        $target = Join-Path $EspLetter 'EFI\GOS'
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        Copy-Item -LiteralPath $bootSource -Destination (Join-Path $target 'GOSBOOT.EFI') -Force
        $backup = Join-Path $WorkDir ("GOS-BCD-backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bcd')
        Run-External 'bcdedit.exe' @('/export', $backup)
        $created = & bcdedit.exe /create /d 'GOS' /application BOOTAPP 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Windows n’a pas pu créer l’entrée GOS : $created" }
        $match = [regex]::Match(($created -join [Environment]::NewLine), '\{[0-9a-fA-F-]{36}\}')
        if (-not $match.Success) { throw 'Identifiant de démarrage GOS introuvable.' }
        $guid = $match.Value
        try {
            Run-External 'bcdedit.exe' @('/set', $guid, 'device', "partition=$EspLetter")
            Run-External 'bcdedit.exe' @('/set', $guid, 'path', '\EFI\GOS\GOSBOOT.EFI')
            Run-External 'bcdedit.exe' @('/displayorder', $guid, '/addlast')
            Run-External 'bcdedit.exe' @('/timeout', '10')
        } catch {
            & bcdedit.exe /delete $guid /cleanup | Out-Null
            throw
        }
        $StatusLabel.Text = 'GOS est prêt. Redémarre le PC et choisis GOS.'
        $ProgressBar.Style = 'Continuous'
        $ProgressBar.Value = 100
        [System.Windows.Forms.MessageBox]::Show(
            "GOS a été ajouté au menu de démarrage." + [Environment]::NewLine + [Environment]::NewLine +
            "Au redémarrage, choisis GOS. Une fois sur le bureau GOS, clique sur « Installer GOS » pour lancer l’installation à côté de Windows." + [Environment]::NewLine + [Environment]::NewLine +
            "Aucune partition Windows n’a été redimensionnée ni formatée.",
            'GOS Setup — prêt', 'OK', 'Information') | Out-Null
    } finally {
        Dismount-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue
        if ($espMounted) { & mountvol.exe $EspLetter /D | Out-Null }
    }
}
function Remove-GosBoot {
    $all = & bcdedit.exe /enum all /v 2>&1
    $blocks = ($all -join [Environment]::NewLine) -split "(?m)^\s*\r?\n"
    $guid = $null
    foreach ($block in $blocks) {
        if ($block -match '(?im)^description\s+GOS\s*$' -and
            $block -match '(?im)^identifier\s+(\{[0-9a-f-]{36}\})\s*$') { $guid = $Matches[1]; break }
    }
    if (-not $guid) { throw 'Aucune entrée GOS trouvée.' }
    $confirm = [System.Windows.Forms.MessageBox]::Show(
        'Retirer uniquement l’entrée GOS du menu de démarrage ? Les fichiers Windows et les partitions ne seront pas touchés.',
        'Retirer le démarrage Live', 'YesNo', 'Warning')
    if ($confirm -ne 'Yes') { return }
    Run-External 'bcdedit.exe' @('/displayorder', $guid, '/remove')
    Run-External 'bcdedit.exe' @('/delete', $guid, '/cleanup')
    [System.Windows.Forms.MessageBox]::Show('L’entrée de démarrage Live a été retirée.','GOS Setup') | Out-Null
}

if (-not (Test-Admin)) {
    $args = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
    Start-Process powershell.exe -Verb RunAs -ArgumentList $args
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
$desc = New-Object Windows.Forms.Label
$desc.Text = "GOS Setup vérifie le PC, télécharge GOS et ajoute son démarrage au menu Windows. Windows reste en place : aucune partition n’est modifiée par cette étape."
$desc.Location = New-Object Drawing.Point(30, 82)
$desc.Size = New-Object Drawing.Size(540, 70)
$form.Controls.Add($desc)
$warning = New-Object Windows.Forms.Label
$warning.Text = "Version de test : UEFI requis, si Secure Boot est activé, le programme s'arrête : ne le désactive pas pour ce test. BitLocker ne doit pas protéger le disque système. L’installation de GOS se fera ensuite depuis la session Live. Ne lance ce test que sur le Lenovo de test."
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
$install = New-Object Windows.Forms.Button
$install.Text = 'Vérifier et préparer GOS'
$install.Location = New-Object Drawing.Point(285, 335)
$install.Size = New-Object Drawing.Size(180, 34)
$install.BackColor = [Drawing.Color]::FromArgb(67, 136, 237)
$install.ForeColor = [Drawing.Color]::White
$install.FlatStyle = 'Flat'
$install.Add_Click({
    try {
        $install.Enabled = $false
        $status.Text = 'Vérification de la compatibilité…'
        [Windows.Forms.Application]::DoEvents()
        Test-Compatibility
        $confirm = [Windows.Forms.MessageBox]::Show(
            'GOS Setup va télécharger environ 2,3 Go puis ajouter une entrée au démarrage UEFI. Il ne réduit et ne formate aucune partition. Continuer ?',
            'Confirmer la préparation', 'YesNo', 'Warning')
        if ($confirm -ne 'Yes') { $status.Text = 'Opération annulée.'; return }
        Install-GosBoot $progress $status
    } catch { Show-Error $_.Exception.Message; $status.Text = 'Échec — aucune installation de GOS terminée.' }
    finally { $install.Enabled = $true }
})
$form.Controls.Add($install)
$remove = New-Object Windows.Forms.Button
$remove.Text = 'Retirer l’entrée Live'
$remove.Location = New-Object Drawing.Point(475, 335)
$remove.Size = New-Object Drawing.Size(95, 34)
$remove.BackColor = [Drawing.Color]::FromArgb(52, 68, 93)
$remove.ForeColor = [Drawing.Color]::White
$remove.FlatStyle = 'Flat'
$remove.Add_Click({ try { Remove-GosBoot } catch { Show-Error $_.Exception.Message } })
$form.Controls.Add($remove)
$form.Add_Shown({
    try { Test-Compatibility; $status.Text = 'Compatibilité de base détectée.' }
    catch { $status.Text = 'Compatibilité non confirmée : ' + $_.Exception.Message; $install.Enabled = $false }
})
[void]$form.ShowDialog()
) { throw 'Une entrée GOS existe déjà dans le menu. Utilise « Retirer GOS » avant de recommencer.' }
    if (Get-PSDrive -Name Z -ErrorAction SilentlyContinue) { throw 'La lettre Z: est déjà utilisée. Libère-la puis relance GOS Setup.' }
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
        param($sender, $event)
        $ProgressBar.Value = [Math]::Max(0, [Math]::Min(100, $event.ProgressPercentage))
        [System.Windows.Forms.Application]::DoEvents()
    })
    try {
        $task = $client.DownloadFileTaskAsync([Uri]$url, $Destination)
        while (-not $task.IsCompleted) {
            [System.Windows.Forms.Application]::DoEvents()
            Start-Sleep -Milliseconds 100
        }
        $task.GetAwaiter().GetResult()
    } finally {
        $client.Dispose()
    }
}
function Install-GosBoot($ProgressBar, $StatusLabel) {
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    $partA = "$IsoPath.part-aa"
    $partB = "$IsoPath.part-ab"
    Download-Asset 'GOS-V1-amd64.iso.part-aa' $partA $StatusLabel $ProgressBar
    Download-Asset 'GOS-V1-amd64.iso.part-ab' $partB $StatusLabel $ProgressBar
    Download-Asset 'GOS-V1-amd64.iso.sha256' "$IsoPath.sha256" $StatusLabel $ProgressBar

    $StatusLabel.Text = 'Assemblage et vérification de GOS…'
    [System.Windows.Forms.Application]::DoEvents()
    $out = [IO.File]::Open($IsoPath, [IO.FileMode]::Create, [IO.FileAccess]::Write)
    try {
        foreach ($part in @($partA, $partB)) {
            $input = [IO.File]::OpenRead($part)
            try { $input.CopyTo($out) } finally { $input.Dispose() }
        }
    } finally { $out.Dispose() }
    $expected = ((Get-Content "$IsoPath.sha256" -Raw).Trim() -split '\s+')[0].ToLowerInvariant()
    $actual = (Get-FileHash -LiteralPath $IsoPath -Algorithm SHA256).Hash.ToLowerInvariant()
    if ($actual -ne $expected) { throw 'La vérification de l’ISO a échoué. Le fichier téléchargé est incomplet ou altéré.' }
    Remove-Item -LiteralPath $partA, $partB, "$IsoPath.sha256" -Force -ErrorAction SilentlyContinue

    $StatusLabel.Text = 'Préparation du démarrage Windows…'
    [System.Windows.Forms.Application]::DoEvents()
    $mount = Mount-DiskImage -ImagePath $IsoPath -PassThru
    $espMounted = $false
    $guid = $null
    try {
        $volume = $mount | Get-Volume
        if (-not $volume.DriveLetter) { throw 'Impossible de lire le contenu de l’ISO.' }
        $bootSource = "$($volume.DriveLetter):\EFI\GOS\GOSBOOT.EFI"
        if (-not (Test-Path -LiteralPath $bootSource)) { throw 'Cette ISO ne contient pas le chargeur UEFI GOS attendu.' }
        Run-External 'mountvol.exe' @($EspLetter, '/S')
        $espMounted = $true
        $target = Join-Path $EspLetter 'EFI\GOS'
        New-Item -ItemType Directory -Force -Path $target | Out-Null
        Copy-Item -LiteralPath $bootSource -Destination (Join-Path $target 'GOSBOOT.EFI') -Force
        $backup = Join-Path $WorkDir ("GOS-BCD-backup-" + (Get-Date -Format 'yyyyMMdd-HHmmss') + '.bcd')
        Run-External 'bcdedit.exe' @('/export', $backup)
        $created = & bcdedit.exe /create /d 'GOS' /application BOOTAPP 2>&1
        if ($LASTEXITCODE -ne 0) { throw "Windows n’a pas pu créer l’entrée GOS : $created" }
        $match = [regex]::Match(($created -join [Environment]::NewLine), '\{[0-9a-fA-F-]{36}\}')
        if (-not $match.Success) { throw 'Identifiant de démarrage GOS introuvable.' }
        $guid = $match.Value
        try {
            Run-External 'bcdedit.exe' @('/set', $guid, 'device', "partition=$EspLetter")
            Run-External 'bcdedit.exe' @('/set', $guid, 'path', '\EFI\GOS\GOSBOOT.EFI')
            Run-External 'bcdedit.exe' @('/displayorder', $guid, '/addlast')
            Run-External 'bcdedit.exe' @('/timeout', '10')
        } catch {
            & bcdedit.exe /delete $guid /cleanup | Out-Null
            throw
        }
        $StatusLabel.Text = 'GOS est prêt. Redémarre le PC et choisis GOS.'
        $ProgressBar.Style = 'Continuous'
        $ProgressBar.Value = 100
        [System.Windows.Forms.MessageBox]::Show(
            "GOS a été ajouté au menu de démarrage." + [Environment]::NewLine + [Environment]::NewLine +
            "Au redémarrage, choisis GOS. Une fois sur le bureau GOS, clique sur « Installer GOS » pour lancer l’installation à côté de Windows." + [Environment]::NewLine + [Environment]::NewLine +
            "Aucune partition Windows n’a été redimensionnée ni formatée.",
            'GOS Setup — prêt', 'OK', 'Information') | Out-Null
    } finally {
        Dismount-DiskImage -ImagePath $IsoPath -ErrorAction SilentlyContinue
        if ($espMounted) { & mountvol.exe $EspLetter /D | Out-Null }
    }
}
function Remove-GosBoot {
    $all = & bcdedit.exe /enum all /v 2>&1
    $blocks = ($all -join [Environment]::NewLine) -split "(?m)^\s*\r?\n"
    $guid = $null
    foreach ($block in $blocks) {
        if ($block -match '(?im)^description\s+GOS\s*$' -and
            $block -match '(?im)^identifier\s+(\{[0-9a-f-]{36}\})\s*$') { $guid = $Matches[1]; break }
    }
    if (-not $guid) { throw 'Aucune entrée GOS trouvée.' }
    $confirm = [System.Windows.Forms.MessageBox]::Show(
        'Retirer uniquement l’entrée GOS du menu de démarrage ? Les fichiers Windows et les partitions ne seront pas touchés.',
        'Désinstaller le démarrage GOS', 'YesNo', 'Warning')
    if ($confirm -ne 'Yes') { return }
    Run-External 'bcdedit.exe' @('/displayorder', $guid, '/remove')
    Run-External 'bcdedit.exe' @('/delete', $guid, '/cleanup')
    [System.Windows.Forms.MessageBox]::Show('L’entrée GOS a été retirée.','GOS Setup') | Out-Null
}

if (-not (Test-Admin)) {
    $args = '-NoProfile -ExecutionPolicy Bypass -File "' + $PSCommandPath + '"'
    Start-Process powershell.exe -Verb RunAs -ArgumentList $args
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
$desc = New-Object Windows.Forms.Label
$desc.Text = "GOS Setup vérifie le PC, télécharge GOS et ajoute son démarrage au menu Windows. Windows reste en place : aucune partition n’est modifiée par cette étape."
$desc.Location = New-Object Drawing.Point(30, 82)
$desc.Size = New-Object Drawing.Size(540, 70)
$form.Controls.Add($desc)
$warning = New-Object Windows.Forms.Label
$warning.Text = "Version de test : UEFI requis, si Secure Boot est activé, le programme s'arrête : ne le désactive pas pour ce test. BitLocker ne doit pas protéger le disque système. L’installation de GOS se fera ensuite depuis la session Live. Ne lance ce test que sur le Lenovo de test."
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
$install = New-Object Windows.Forms.Button
$install.Text = 'Vérifier et préparer GOS'
$install.Location = New-Object Drawing.Point(285, 335)
$install.Size = New-Object Drawing.Size(180, 34)
$install.BackColor = [Drawing.Color]::FromArgb(67, 136, 237)
$install.ForeColor = [Drawing.Color]::White
$install.FlatStyle = 'Flat'
$install.Add_Click({
    try {
        $install.Enabled = $false
        $status.Text = 'Vérification de la compatibilité…'
        [Windows.Forms.Application]::DoEvents()
        Test-Compatibility
        $confirm = [Windows.Forms.MessageBox]::Show(
            'GOS Setup va télécharger environ 2,3 Go puis ajouter une entrée au démarrage UEFI. Il ne réduit et ne formate aucune partition. Continuer ?',
            'Confirmer la préparation', 'YesNo', 'Warning')
        if ($confirm -ne 'Yes') { $status.Text = 'Opération annulée.'; return }
        Install-GosBoot $progress $status
    } catch { Show-Error $_.Exception.Message; $status.Text = 'Échec — aucune installation de GOS terminée.' }
    finally { $install.Enabled = $true }
})
$form.Controls.Add($install)
$remove = New-Object Windows.Forms.Button
$remove.Text = 'Retirer GOS'
$remove.Location = New-Object Drawing.Point(475, 335)
$remove.Size = New-Object Drawing.Size(95, 34)
$remove.BackColor = [Drawing.Color]::FromArgb(52, 68, 93)
$remove.ForeColor = [Drawing.Color]::White
$remove.FlatStyle = 'Flat'
$remove.Add_Click({ try { Remove-GosBoot } catch { Show-Error $_.Exception.Message } })
$form.Controls.Add($remove)
$form.Add_Shown({
    try { Test-Compatibility; $status.Text = 'Compatibilité de base détectée.' }
    catch { $status.Text = 'Compatibilité non confirmée : ' + $_.Exception.Message; $install.Enabled = $false }
})
[void]$form.ShowDialog()
