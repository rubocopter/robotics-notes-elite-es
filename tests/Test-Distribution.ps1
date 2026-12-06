$ErrorActionPreference = 'Stop'
$installer = Join-Path $PSScriptRoot '../installer/Distribucion.ps1'
if (-not (Test-Path -LiteralPath $installer)) { throw 'Falta el instalador.' }
$temporary = Join-Path ([IO.Path]::GetTempPath()) ('rne-tests-' + [guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temporary)

function Assert-Equal($actual, $expected) {
    if ($actual -cne $expected) { throw "Esperado '$expected', devuelto '$actual'." }
}

function Write-Text($path, $value) {
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($path))
    [IO.File]::WriteAllText($path, $value)
}

function Hash-Text($value) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash([Text.Encoding]::UTF8.GetBytes($value))).Replace('-', '').ToLowerInvariant() }
    finally { $sha.Dispose() }
}

function Write-Package($version, $replacement, $expectedResult) {
    $payload = Join-Path $package 'payload/0001.gz'
    [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($payload))
    $file = [IO.File]::Create($payload)
    $gzip = [IO.Compression.GZipStream]::new($file, [IO.Compression.CompressionMode]::Compress)
    $writer = [IO.BinaryWriter]::new($gzip)
    try {
        $bytes = [Text.Encoding]::UTF8.GetBytes($replacement)
        $writer.Write([Text.Encoding]::ASCII.GetBytes('RNEDIFF1'))
        $writer.Write([int]$bytes.Length)
        $writer.Write([int]0)
        $writer.Write([int]$bytes.Length)
        $writer.Write([int]0)
        $writer.Write($bytes)
    } finally { $writer.Dispose() }
    @{
        schema = 1
        version = $version
        steamAppId = '1111380'
        coz = '1.1.0'
        checks = @(@{path = 'languagebarrier/versioninfo.json'; sha256 = (Hash-Text 'CoZ test')})
        files = @(@{
            path = 'languagebarrier/enscript/fixture.msb'
            kind = 'binary'
            delta = 'payload/0001.gz'
            deltaSha256 = (Get-FileHash -LiteralPath $payload).Hash.ToLowerInvariant()
            base = @{path = 'languagebarrier/enscript/fixture.msb'; sha256 = (Hash-Text 'Original'); offset = $null; size = $null}
            expectedBefore = (Hash-Text 'Original')
            resultSha256 = (Hash-Text $expectedResult)
        })
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $package 'manifest.json') -Encoding UTF8
}

function Run-Installer($action, [switch]$ExpectFailure) {
    $ErrorActionPreference = 'Continue'
    $result = & (Join-Path $package "$action.cmd") -Juego $game -EstadoLocal $state 2>&1
    if (($LASTEXITCODE -ne 0) -ne $ExpectFailure.IsPresent) { throw "Salida inesperada ($LASTEXITCODE): $result" }
    if ($ExpectFailure) { Write-Host "Rechazo esperado: $result" }
}

try {
    $game = Join-Path $temporary 'Biblioteca Steam (test)'
    $package = Join-Path $temporary 'package'
    $state = Join-Path $temporary 'state'
    $target = Join-Path $game 'languagebarrier/enscript/fixture.msb'
    $cache = Join-Path $game 'languagebarrier/fonts/fontData.bin'
    $gameLock = Join-Path $game 'RNE-ES-instalador.lock'
    $checkout = Split-Path -Parent $PSScriptRoot
    foreach ($relative in @('Instalar.cmd', 'Desinstalar.cmd', 'installer/Distribucion.ps1', 'installer/Codec.cs', 'installer/Steam.ps1')) {
        $destination = Join-Path $package $relative
        [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($destination))
        [IO.File]::Copy((Join-Path $checkout $relative), $destination)
    }
    Write-Text (Join-Path $game 'Game.exe') ''
    Write-Text (Join-Path $game 'languagebarrier/versioninfo.json') 'CoZ test'
    Write-Text $target 'Original'
    Write-Text $cache 'Old cache'
    Write-Package '1.0.0-rc.1' 'Primera' 'Invalid fingerprint'
    Run-Installer Instalar -ExpectFailure
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Original'
    Assert-Equal ([IO.File]::ReadAllText($cache)) 'Old cache'
    Write-Package '1.0.0-rc.1' 'Primera' 'Primera'
    $lockedCache = [IO.File]::Open($cache, [IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try { Run-Installer Instalar -ExpectFailure }
    finally { $lockedCache.Dispose() }
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Original'
    Assert-Equal ([IO.File]::ReadAllText($cache)) 'Old cache'
    $activeInstaller = [IO.File]::Open($gameLock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite, [IO.FileShare]::None)
    try { Run-Installer Instalar -ExpectFailure }
    finally { $activeInstaller.Dispose() }
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Original'
    Run-Installer Instalar
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Primera'
    $originalState = $state
    try {
        $state = Join-Path $temporary 'other-state'
        Run-Installer Desinstalar -ExpectFailure
    } finally { $state = $originalState }
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Primera'
    Assert-Equal (Test-Path -LiteralPath $cache) $false
    Write-Text $cache 'New cache'
    Run-Installer Instalar
    Assert-Equal ([IO.File]::ReadAllText($cache)) 'New cache'
    Write-Package '1.0.0-rc.2' 'Segunda' 'Segunda'
    Write-Text $target 'Third party edit'
    Run-Installer Instalar -ExpectFailure
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Third party edit'
    Write-Text $target 'Primera'
    Run-Installer Instalar
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Segunda'
    Assert-Equal (Test-Path -LiteralPath $cache) $false
    Write-Text (Join-Path $game 'languagebarrier/fonts/font_99.dds') 'Generated'
    Run-Installer Desinstalar
    Run-Installer Desinstalar
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Original'
    Assert-Equal ([IO.File]::ReadAllText($cache)) 'Old cache'
    Assert-Equal (Test-Path -LiteralPath (Join-Path $game 'languagebarrier/fonts/font_99.dds')) $false

    $stateDir = Get-ChildItem -LiteralPath $state -Directory | Select-Object -First 1
    $other = Join-Path $game 'languagebarrier/enscript/fixture2.msb'
    Write-Text $target 'Interrupted write'
    Write-Text $other 'External change'
    $journal = Join-Path $stateDir.FullName 'pendiente.json'
    @{
        id = [guid]::NewGuid().ToString('N')
        changes = @(
            @{path = 'languagebarrier/enscript/fixture.msb'; before = (Hash-Text 'Original'); after = (Hash-Text 'Interrupted write')}
            @{path = 'languagebarrier/enscript/fixture2.msb'; before = (Hash-Text 'Original'); after = (Hash-Text 'Interrupted write')}
        )
    } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $journal -Encoding UTF8
    Run-Installer Desinstalar -ExpectFailure
    Assert-Equal ([IO.File]::ReadAllText($target)) 'Original'
    Assert-Equal ([IO.File]::ReadAllText($other)) 'External change'
    Assert-Equal (Test-Path -LiteralPath $journal) $true
    Write-Text $other 'Original'
    Run-Installer Desinstalar
    Assert-Equal (Test-Path -LiteralPath $journal) $false
    Write-Host 'Install, verify, reinstall, update and restore: OK'
} finally {
    [IO.Directory]::Delete($temporary, $true)
}
