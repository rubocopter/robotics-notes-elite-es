[CmdletBinding()]
param(
    [ValidateSet('Instalar', 'Desinstalar')]
    [string]$Accion = 'Instalar'
)

Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms, System.Drawing
[Windows.Forms.Application]::EnableVisualStyles()

. (Join-Path $PSScriptRoot 'Steam.ps1')
$package = Split-Path -Parent $PSScriptRoot
$engine = Join-Path $PSScriptRoot 'Distribucion.ps1'
$manifest = Join-Path $package 'manifest.json'
$installing = $Accion -eq 'Instalar'
$script:worker = $null
$version = ''
try {
    if ([IO.File]::Exists($manifest)) {
        $version = (Get-Content -LiteralPath $manifest -Raw -Encoding UTF8 | ConvertFrom-Json).version
    }
} catch {
    $version = ''
}

$ink = [Drawing.Color]::FromArgb(19, 34, 49)
$muted = [Drawing.Color]::FromArgb(57, 78, 96)
$teal = [Drawing.Color]::FromArgb(0, 98, 91)
$white = [Drawing.Color]::White

$form = [Windows.Forms.Form]::new()
$form.Text = "$Accion · ROBOTICS;NOTES ELITE en castellano"
$form.ClientSize = [Drawing.Size]::new(700, 438)
$form.AutoScaleDimensions = [Drawing.SizeF]::new(96, 96)
$form.AutoScaleMode = 'Dpi'
$form.StartPosition = 'CenterScreen'
$form.FormBorderStyle = 'FixedDialog'
$form.MaximizeBox = $false
$form.BackColor = [Drawing.Color]::FromArgb(246, 248, 250)
$form.ForeColor = $ink
$form.Font = [Drawing.Font]::new('Segoe UI', 10)

function Add-Label($parent, $message, $x, $y, $width, $height, $color) {
    $label = [Windows.Forms.Label]::new()
    $label.Text = $message
    $label.ForeColor = $color
    $label.SetBounds($x, $y, $width, $height)
    $parent.Controls.Add($label)
    return $label
}

function Add-Button($message, $x, $y, $width) {
    $button = [Windows.Forms.Button]::new()
    $button.Text = $message
    $button.SetBounds($x, $y, $width, 35)
    $form.Controls.Add($button)
    return $button
}

$header = [Windows.Forms.Panel]::new()
$header.BackColor = $ink
$header.SetBounds(0, 0, 700, 100)
$form.Controls.Add($header)
$heading = Add-Label $header 'ROBOTICS;NOTES ELITE' 27 17 646 41 $white
$heading.Font = [Drawing.Font]::new('Segoe UI Semibold', 22)
$subtitle = if ($version) { "Traducción al castellano · v$version" } else { 'Traducción al castellano' }
[void](Add-Label $header $subtitle 29 60 642 27 ([Drawing.Color]::FromArgb(189, 217, 229)))

[void](Add-Label $form 'Carpeta del juego' 28 120 642 25 $ink)
$folder = [Windows.Forms.ComboBox]::new()
$folder.AccessibleName = 'Carpeta de ROBOTICS;NOTES ELITE'
$folder.DropDownStyle = 'DropDown'
$folder.SetBounds(28, 148, 526, 32)
$form.Controls.Add($folder)
$browse = Add-Button 'Examinar…' 564 144 108
$steamStatus = Add-Label $form '' 28 182 645 30 $muted
$instruction = if ($installing) { 'Cierra el juego. La traducción se aplica sobre Committee of Zero 1.1.0.' }
    else { 'Cierra el juego para restaurar el respaldo guardado por el instalador.' }
[void](Add-Label $form $instruction 28 212 643 33 $muted)

$details = [Windows.Forms.TextBox]::new()
$details.AccessibleName = 'Resultado de la operación'
$details.Multiline = $true
$details.ReadOnly = $true
$details.ScrollBars = 'Vertical'
$details.BackColor = $white
$details.SetBounds(28, 257, 644, 99)
$details.Text = if ($installing -and -not $version) { 'Faltan los datos de la traducción. Extrae todo el ZIP de la release.' }
    else { 'Confirma la carpeta del juego para continuar.' }
$form.Controls.Add($details)

$progress = [Windows.Forms.ProgressBar]::new()
$progress.AccessibleName = 'Operación en curso'
$progress.Style = 'Marquee'
$progress.SetBounds(28, 363, 644, 7)
$progress.Visible = $false
$form.Controls.Add($progress)

$close = Add-Button 'Cerrar' 423 387 93
$action = Add-Button $Accion 528 387 144
$action.BackColor = $teal
$action.ForeColor = $white
$action.FlatStyle = 'Flat'
$action.FlatAppearance.BorderSize = 0
$action.Enabled = -not $installing -or [bool]$version
$form.CancelButton = $close

$detected = @(Get-SteamGames '1111380')
foreach ($candidate in $detected) {
    [void]$folder.Items.Add($candidate)
}
switch ($detected.Count) {
    0 { $steamStatus.Text = 'Selecciona la carpeta que contiene Game.exe.' }
    1 {
        $folder.SelectedIndex = 0
        $steamStatus.Text = 'Instalación detectada en Steam.'
    }
    default { $steamStatus.Text = 'Elige una de las instalaciones detectadas en Steam o pulsa Examinar.' }
}

$browse.add_Click({
    $dialog = [Windows.Forms.FolderBrowserDialog]::new()
    try {
        $dialog.Description = 'Selecciona la carpeta que contiene Game.exe.'
        $dialog.ShowNewFolderButton = $false
        if ([IO.Directory]::Exists($folder.Text)) { $dialog.SelectedPath = $folder.Text }
        if ($dialog.ShowDialog($form) -eq 'OK') { $folder.Text = $dialog.SelectedPath }
    } finally { $dialog.Dispose() }
})

$timer = [Windows.Forms.Timer]::new()
$timer.Interval = 200
$timer.add_Tick({
    if (-not $script:worker.Process.HasExited) { return }
    $timer.Stop()
    $process = $script:worker.Process
    try {
        $message = $script:worker.Output.GetAwaiter().GetResult().Trim()
        $errors = $script:worker.Errors.GetAwaiter().GetResult().Trim()
        if ($process.ExitCode -eq 0) {
            $details.Text = $message
        } else {
            $details.Text = (@('No se pudo completar la operación.', $errors, $message) |
                Where-Object { $_ }) -join [Environment]::NewLine
            if ($errors -match '(?i)denegad[oa]|access.+denied|unauthorized') {
                $details.AppendText([Environment]::NewLine +
                    'Si Windows protege la carpeta del juego, vuelve a abrir el lanzador como administrador.')
            }
        }
        $details.Select(0, 0)
    } catch {
        $details.Text = $_.Exception.Message
    } finally {
        $process.Dispose()
        $script:worker = $null
        $progress.Visible = $false
        $folder.Enabled = $browse.Enabled = $action.Enabled = $close.Enabled = $true
    }
})

$action.add_Click({
    try {
        $selected = $folder.Text.Trim().Trim('"')
        if (-not [IO.Path]::IsPathRooted($selected)) { throw 'Elige la carpeta del juego con Examinar.' }
        $game = [IO.Path]::GetFullPath($selected).TrimEnd('\')
        if (-not [IO.File]::Exists((Join-Path $game 'Game.exe'))) {
            throw 'En esta carpeta falta Game.exe. Selecciona la carpeta principal del juego.'
        }
        if ($installing -and -not [IO.File]::Exists((Join-Path $game 'languagebarrier/versioninfo.json'))) {
            throw 'Esta carpeta no contiene el parche Committee of Zero 1.1.0.'
        }

        $start = [Diagnostics.ProcessStartInfo]::new()
        $start.FileName = Join-Path $PSHOME 'powershell.exe'
        $quotedEngine = $engine.Replace("'", "''")
        $quotedGame = $game.Replace("'", "''")
        $command = '$ProgressPreference = ''SilentlyContinue''; [Console]::OutputEncoding = [Text.UTF8Encoding]::new(); & ''{0}'' -Accion {1} -Juego ''{2}''; exit $LASTEXITCODE' -f $quotedEngine, $Accion, $quotedGame
        $encoded = [Convert]::ToBase64String([Text.Encoding]::Unicode.GetBytes($command))
        $start.Arguments = "-NoProfile -NonInteractive -ExecutionPolicy Bypass -OutputFormat Text -EncodedCommand $encoded"
        $start.UseShellExecute = $false
        $start.CreateNoWindow = $true
        $start.RedirectStandardOutput = $true
        $start.RedirectStandardError = $true
        $start.StandardOutputEncoding = [Text.Encoding]::UTF8
        $start.StandardErrorEncoding = [Text.Encoding]::UTF8
        $process = [Diagnostics.Process]::Start($start)
        $script:worker = @{
            Process = $process
            Output = $process.StandardOutput.ReadToEndAsync()
            Errors = $process.StandardError.ReadToEndAsync()
        }
        $folder.Enabled = $browse.Enabled = $action.Enabled = $close.Enabled = $false
        $details.Text = if ($installing) { 'Verificando los archivos y aplicando la traducción…' }
            else { 'Verificando y restaurando los archivos anteriores…' }
        $progress.Visible = $true
        $timer.Start()
    } catch {
        $details.Text = $_.Exception.Message
    }
})

$close.add_Click({ $form.Close() })
$form.add_FormClosing({
    param($sender, $eventArgs)
    if ($script:worker) { $eventArgs.Cancel = $true }
})

try { [void]$form.ShowDialog() }
finally {
    $timer.Dispose()
    $form.Dispose()
}
