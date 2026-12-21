# GOS Setup - preparation de GOS pour lancement en machine virtuelle Windows.
# Telecharge et verifie l-ISO, puis installe les commandes gos on/off/status.
# Aucun redemarrage, changement de BCD ou acces aux disques de l-hote.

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
    if (-not [Environment]::Is64BitOperatingSystem) {
        throw 'GOS en machine virtuelle exige Windows 64 bits.'
    }
    $computer = Get-CimInstance Win32_ComputerSystem -ErrorAction Stop
    $ramGB = [math]::Round($computer.TotalPhysicalMemory / 1GB, 1)
    if ($ramGB -lt 4) {
        throw 'Il faut au moins 4 Go de memoire vive pour tester GOS dans une fenetre.'
    }
    $volume = Get-CimInstance Win32_LogicalDisk -Filter "DeviceID='$env:SystemDrive'" -ErrorAction Stop
    if ([int64]$volume.FreeSpace -lt 6GB) {
        throw 'Il faut au moins 6 Go libres sur le disque Windows pour preparer GOS.'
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

function Prepare-GosVM($ProgressBar, $StatusLabel) {
    New-Item -ItemType Directory -Force -Path $WorkDir | Out-Null
    $partA = "$IsoPath.part-aa"
    $partB = "$IsoPath.part-ab"
    $checksumPath = "$IsoPath.sha256"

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

    $StatusLabel.Text = 'Installation des commandes GOS...'
    [System.Windows.Forms.Application]::DoEvents()
    Install-GosCommands

    $StatusLabel.Text = 'Installation de QEMU (necessaire au lancement automatique)...'
    [System.Windows.Forms.Application]::DoEvents()
    Invoke-GosControl 'install'

    $StatusLabel.Text = 'Configuration du demarrage automatique...'
    [System.Windows.Forms.Application]::DoEvents()
    if ($AutoStartCheck.Checked) { Invoke-GosControl 'autostart-on' } else { Invoke-GosControl 'autostart-off' }

    $StatusLabel.Text = 'GOS est pret a etre lance dans une fenetre Windows.'
    $ProgressBar.Style = 'Continuous'
    $ProgressBar.Value = 100
    [System.Windows.Forms.MessageBox]::Show(
        "GOS est pret. Tu peux utiliser les commandes :" + [Environment]::NewLine + [Environment]::NewLine +
        "gos on     : ouvrir GOS dans une fenetre" + [Environment]::NewLine +
        "gos off    : fermer GOS" + [Environment]::NewLine +
        "gos status : verifier son etat" + [Environment]::NewLine +
        "gos autostart-off : desactiver le lancement automatique" + [Environment]::NewLine +
        "gos autostart-on : le reactiver" + [Environment]::NewLine + [Environment]::NewLine +
        "QEMU est installe pendant cette preparation. GOS se lancera automatiquement a l'ouverture de ta session Windows si l'option est cochee. Aucun redemarrage de Windows, aucune modification du menu de demarrage et aucun acces aux disques Windows depuis GOS.",
        'GOS Setup - pret', 'OK', 'Information'
    ) | Out-Null
}

function Invoke-GosControl([string]$Action) {
    $controlPath = Join-Path (Join-Path $env:ProgramFiles 'GOS') 'GOS-Control.ps1'
    $powershell = Join-Path $PSHOME 'powershell.exe'
    $arguments = @('-NoLogo','-NoProfile','-ExecutionPolicy','Bypass','-File',('"' + $controlPath + '"'),$Action)
    $process = Start-Process -FilePath $powershell -ArgumentList $arguments -Wait -PassThru -NoNewWindow
    if ($process.ExitCode -ne 0) {
        throw "La configuration GOS ($Action) a echoue (code $($process.ExitCode))."
    }
}

function Install-GosCommands {
    $installDirectory = Join-Path $env:ProgramFiles 'GOS'
    $controlSource = Join-Path $PSScriptRoot 'GOS-Control.ps1'
    $commandSource = Join-Path $PSScriptRoot 'gos.cmd'
    if (-not (Test-Path -LiteralPath $controlSource) -or -not (Test-Path -LiteralPath $commandSource)) {
        throw 'Les fichiers de commandes GOS sont absents du programme. Telecharge la derniere version de GOS Setup.'
    }

    New-Item -ItemType Directory -Force -Path $installDirectory | Out-Null
    Copy-Item -LiteralPath $controlSource -Destination (Join-Path $installDirectory 'GOS-Control.ps1') -Force
    Copy-Item -LiteralPath $commandSource -Destination (Join-Path $installDirectory 'gos.cmd') -Force

    $machinePath = [Environment]::GetEnvironmentVariable('Path', 'Machine')
    $normalizedTarget = $installDirectory.TrimEnd('\')
    $pathExists = @($machinePath -split ';' | Where-Object { $_.Trim().TrimEnd('\') -ieq $normalizedTarget }).Count -gt 0
    if (-not $pathExists) {
        $newPath = if ([string]::IsNullOrWhiteSpace($machinePath)) { $installDirectory } else { $machinePath.TrimEnd(';') + ';' + $installDirectory }
        [Environment]::SetEnvironmentVariable('Path', $newPath, 'Machine')
    }
    if ($env:Path -notlike "*$installDirectory*") { $env:Path += ';' + $installDirectory }
}

# Journal local pour que toute erreur reste visible et exploitable.
$LogPath = Join-Path $env:TEMP 'GOS-Setup.log'
try {
    "[$(Get-Date -Format o)] Demarrage GOS Setup" | Set-Content -LiteralPath $LogPath -Encoding UTF8
} catch {}

if (-not (Test-Admin)) {
    try {
        # Toujours relancer le script PowerShell lui-meme avec elevation.
        # Le lanceur EXE n'est pas le processus courant : relancer powershell.exe
        # sans -File faisait apparaitre une fenetre vide qui se fermait aussitot.
        $powershellExe = Join-Path $PSHOME 'powershell.exe'
        $elevatedArguments = @(
            '-NoProfile'
            '-STA'
            '-ExecutionPolicy', 'Bypass'
            '-File', ('"' + $PSCommandPath + '"')
        )
        Start-Process -FilePath $powershellExe -Verb RunAs -WindowStyle Hidden -ArgumentList $elevatedArguments
    } catch {
        [System.Windows.Forms.MessageBox]::Show("GOS Setup n'a pas pu obtenir les droits administrateur." + [Environment]::NewLine + $_.Exception.Message, 'GOS Setup', 'OK', 'Error') | Out-Null
    }
    exit
}

$form = New-Object System.Windows.Forms.Form
$form.Text = 'GOS Setup - lancement sans redemarrage'
$form.Size = New-Object System.Drawing.Size(620, 450)
$form.StartPosition = 'CenterScreen'
$form.BackColor = [Drawing.Color]::FromArgb(16, 24, 39)
$form.ForeColor = [Drawing.Color]::White
$form.Font = New-Object Drawing.Font('Segoe UI', 10)

$title = New-Object Windows.Forms.Label
$title.Text = 'Tester GOS dans une fenetre Windows'
$title.Font = New-Object Drawing.Font('Segoe UI', 19, [Drawing.FontStyle]::Bold)
$title.Location = New-Object Drawing.Point(28, 22)
$title.Size = New-Object Drawing.Size(550, 42)
$form.Controls.Add($title)

$description = New-Object Windows.Forms.Label
$description.Text = 'GOS Setup prepare GOS pour le lancer dans une fenetre Windows. Aucun redemarrage, aucune modification du menu de demarrage et aucune partition touchee.'
$description.Location = New-Object Drawing.Point(30, 82)
$description.Size = New-Object Drawing.Size(540, 70)
$form.Controls.Add($description)

$warning = New-Object Windows.Forms.Label
$warning.Text = 'GOS fonctionne en session Live virtuelle. La session est temporaire ; aucun disque Windows n-est partage avec GOS. Le premier lancement installe QEMU une seule fois.'
$warning.Location = New-Object Drawing.Point(30, 165)
$warning.Size = New-Object Drawing.Size(540, 70)
$warning.ForeColor = [Drawing.Color]::FromArgb(255, 205, 120)
$form.Controls.Add($warning)

$AutoStartCheck = New-Object Windows.Forms.CheckBox
$AutoStartCheck.Text = 'Lancer GOS automatiquement a l ouverture de ma session Windows'
$AutoStartCheck.Location = New-Object Drawing.Point(30, 245)
$AutoStartCheck.Size = New-Object Drawing.Size(540, 28)
$AutoStartCheck.Checked = $true
$AutoStartCheck.ForeColor = [Drawing.Color]::White
$form.Controls.Add($AutoStartCheck)

$progress = New-Object Windows.Forms.ProgressBar
$progress.Location = New-Object Drawing.Point(30, 285)
$progress.Size = New-Object Drawing.Size(540, 20)
$progress.Style = 'Marquee'
$form.Controls.Add($progress)

$status = New-Object Windows.Forms.Label
$status.Text = 'Pret a preparer GOS sans redemarrer Windows.'
$status.Location = New-Object Drawing.Point(30, 312)
$status.Size = New-Object Drawing.Size(540, 30)
$form.Controls.Add($status)

$installButton = New-Object Windows.Forms.Button
$installButton.Text = 'Preparer GOS (sans redemarrage)'
$installButton.Location = New-Object Drawing.Point(285, 365)
$installButton.Size = New-Object Drawing.Size(250, 34)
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
            'GOS Setup va preparer GOS, installer QEMU et configurer les commandes. Si la case est cochee, GOS se lancera a chaque ouverture de ta session Windows. Aucun changement de partition ou de demarrage Windows ne sera effectue. Continuer ?',
            'Confirmer la preparation', 'YesNo', 'Information'
        )
        if ($answer -ne 'Yes') {
            $status.Text = 'Operation annulee.'
            return
        }

        Prepare-GosVM $progress $status
    } catch {
        Show-Error $_.Exception.Message
        $status.Text = 'Echec - aucune installation de GOS terminee.'
    } finally {
        $installButton.Enabled = $true
    }
})
$form.Controls.Add($installButton)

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
