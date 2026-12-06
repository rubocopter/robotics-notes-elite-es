[CmdletBinding()]
param(
    [Parameter(Mandatory = $true)]
    [ValidateSet('Instalar', 'Desinstalar')]
    [string]$Accion,
    [string]$Juego,
    [string]$Paquete,
    [string]$EstadoLocal = (Join-Path $env:LOCALAPPDATA 'Onitaku/RNESteamES/Instalador')
)

Set-StrictMode -Version 2
$ErrorActionPreference = 'Stop'
$appId = '1111380'
$cozVersion = '1.1.0'
$targetPattern = '\Alanguagebarrier/(?:enscript/[A-Za-z0-9_][A-Za-z0-9_-]*\.msb|c0data/[A-Za-z0-9_][A-Za-z0-9_-]*\.png|patchdef\.json|c0data\.cls)\z'
$cachePattern = '\Alanguagebarrier/fonts/(?:fontData\.bin|(?:font|outline)_[0-9]+\.dds)\z'
$hashPattern = '\A[0-9a-f]{64}\z'
$utf8 = [Text.UTF8Encoding]::new($false)

function Test-ReparsePoint($path) {
    return (([IO.File]::GetAttributes($path) -band [IO.FileAttributes]::ReparsePoint) -ne 0)
}

function Join-LocalPath($root, $relative, [switch]$AllowReadLink) {
    if ($relative -isnot [string] -or $relative -notmatch '\A[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*(?:/[A-Za-z0-9_-]+(?:\.[A-Za-z0-9_-]+)*)*\z') {
        throw "Ruta relativa incorrecta: $relative"
    }
    $parts = $relative.Split('/')
    $current = $root
    for ($index = 0; $index -lt $parts.Length; $index++) {
        $current = Join-Path $current $parts[$index]
        if ((Test-Path -LiteralPath $current) -and (Test-ReparsePoint $current) -and
            -not ($AllowReadLink -and $index -eq ($parts.Length - 1) -and [IO.File]::Exists($current))) {
            throw "Enlace o punto de montaje inesperado: $current"
        }
    }
    return $current
}

function Get-SteamGames {
    $libraries = @(
        (Get-ItemPropertyValue -Path 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction SilentlyContinue)
        (Get-ItemPropertyValue -Path 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -Name InstallPath -ErrorAction SilentlyContinue)
        (Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Steam')
    ) | Where-Object { $_ -and [IO.Directory]::Exists($_) } | Select-Object -Unique
    $extra = foreach ($library in $libraries) {
        $vdf = Join-Path $library 'steamapps/libraryfolders.vdf'
        if ([IO.File]::Exists($vdf)) {
            foreach ($match in [regex]::Matches([IO.File]::ReadAllText($vdf), '(?m)^\s*"path"\s+"([^"]+)"')) {
                $match.Groups[1].Value.Replace('\\', '\')
            }
        }
    }
    foreach ($library in @($libraries) + @($extra) | Where-Object { $_ } | Select-Object -Unique) {
        $acf = Join-Path $library "steamapps/appmanifest_$appId.acf"
        if (-not [IO.File]::Exists($acf)) { continue }
        $appManifest = [IO.File]::ReadAllText($acf)
        $folder = [regex]::Match($appManifest, '(?m)^\s*"installdir"\s+"([^"]+)"').Groups[1].Value
        if ($folder -and [IO.Path]::GetFileName($folder) -ceq $folder) {
            $candidate = Join-Path $library "steamapps/common/$folder"
            if ([IO.File]::Exists((Join-Path $candidate 'Game.exe'))) {
                [IO.Path]::GetFullPath($candidate).TrimEnd('\')
            }
        }
    }
}

function Get-GamePath($manual) {
    if (-not $manual) {
        $detected = @(Get-SteamGames | Select-Object -Unique)
        if ($detected.Count -eq 1) {
            $manual = $detected[0]
            Write-Host "Instalacion de Steam: $manual"
        } else {
            if ($detected.Count) { $detected | Write-Host }
            $manual = Read-Host 'Carpeta del juego (la que contiene Game.exe)'
        }
    }
    if (-not $manual) { throw 'Falta la carpeta del juego.' }
    $root = [IO.Path]::GetFullPath($manual.Trim().Trim('"')).TrimEnd('\')
    if (-not [IO.File]::Exists((Join-Path $root 'Game.exe')) -or (Test-ReparsePoint $root)) {
        throw 'Selecciona la carpeta real de ROBOTICS;NOTES ELITE en Steam.'
    }
    foreach ($process in @(Get-Process -Name Game, LauncherC0 -ErrorAction SilentlyContinue)) {
        if ($process.Path -and $process.Path.StartsWith($root + '\', [StringComparison]::OrdinalIgnoreCase)) {
            throw 'Cierra el juego y su lanzador antes de continuar.'
        }
    }
    return $root
}

function Get-Hash($file) {
    if ([IO.File]::Exists($file)) {
        $stream = [IO.File]::OpenRead($file)
        $sha = [Security.Cryptography.SHA256]::Create()
        try { return [BitConverter]::ToString($sha.ComputeHash($stream)).Replace('-', '').ToLowerInvariant() }
        finally {
            $sha.Dispose()
            $stream.Dispose()
        }
    }
    if (Test-Path -LiteralPath $file) { throw "Se esperaba un archivo: $file" }
    return $null
}

function Assert-Hash($file, $expected) {
    if ((Get-Hash $file) -ne $expected) { throw "SHA-256 inesperado: $file" }
}

function Read-Json($path) {
    return [IO.File]::ReadAllText($path, $utf8) | ConvertFrom-Json
}

function Move-Atomic($source, $destination) {
    if ([IO.File]::Exists($destination)) {
        [IO.File]::Replace($source, $destination, [NullString]::Value)
    } else {
        [IO.File]::Move($source, $destination)
    }
}

function Write-JsonAtomic($path, $data) {
    $temporary = $path + '.new'
    try {
        $json = ConvertTo-Json -InputObject $data -Depth 10
        $bytes = $utf8.GetBytes($json)
        $handle = [IO.File]::Open($temporary, [IO.FileMode]::Create, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $handle.Write($bytes, 0, $bytes.Length)
            $handle.Flush($true)
        } finally { $handle.Dispose() }
        Move-Atomic $temporary $path
    } finally { [IO.File]::Delete($temporary) }
}

function Get-Blob($hash) {
    if ($hash -isnot [string] -or $hash -notmatch $hashPattern) { throw 'SHA-256 no valido en el estado.' }
    return Join-LocalPath $stateDir "originales/$hash"
}

function Copy-Durable($source, $destination) {
    $incoming = [IO.File]::OpenRead($source)
    try {
        $outgoing = [IO.File]::Open($destination, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write, [IO.FileShare]::None)
        try {
            $incoming.CopyTo($outgoing)
            $outgoing.Flush($true)
        } finally { $outgoing.Dispose() }
    } finally { $incoming.Dispose() }
}

function Save-Blob($path, $hash) {
    if (-not $hash) { return }
    $blob = Get-Blob $hash
    if (-not [IO.File]::Exists($blob)) {
        $temporary = $blob + '.new'
        try {
            [IO.File]::Delete($temporary)
            Copy-Durable $path $temporary
            Assert-Hash $temporary $hash
            Move-Atomic $temporary $blob
        } finally { [IO.File]::Delete($temporary) }
    }
    Assert-Hash $blob $hash
}

function Set-GameFile($relative, $old, $new, $id) {
    if ($relative -isnot [string] -or ($relative -notmatch $targetPattern -and $relative -notmatch $cachePattern)) {
        throw "Destino no admitido: $relative"
    }
    if ($old -eq $new) { return }
    $file = Join-LocalPath $gameRoot $relative
    $temporary = "$file.rne-$id.tmp"
    $displaced = "$file.rne-$id.bak"
    try {
        if ($new) {
            [void][IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file))
            Copy-Durable (Get-Blob $new) $temporary
            Assert-Hash $temporary $new
        }
        Assert-Hash $file $old
        if (-not $new) {
            [IO.File]::Move($file, $displaced)
        } elseif ($old) {
            [IO.File]::Replace($temporary, $file, $displaced)
        } else {
            [IO.File]::Move($temporary, $file)
        }
        if ($old) {
            if ((Get-Hash $displaced) -ne $old) {
                if ((Get-Hash $file) -eq $new) { Move-Atomic $displaced $file }
                throw "El archivo cambio justo antes de aplicar la traduccion: $file"
            }
            [IO.File]::Delete($displaced)
        }
    } finally { [IO.File]::Delete($temporary) }
}

function Undo-Pending {
    if (-not [IO.File]::Exists($pendingFile)) { return }
    $pending = Read-Json $pendingFile
    if ($pending.id -notmatch '\A[a-f0-9]{32}\z') { throw 'Identificador de restauracion incorrecto.' }
    $completed = [IO.File]::Exists($stateFile) -and (Read-Json $stateFile).id -eq $pending.id
    $mutations = @($pending.changes)
    [array]::Reverse($mutations)
    $problems = [Collections.Generic.List[string]]::new()
    foreach ($change in $mutations) {
        try {
            if ($change.path -isnot [string] -or ($change.path -notmatch $targetPattern -and $change.path -notmatch $cachePattern)) {
                throw 'Destino incorrecto en el registro.'
            }
            $file = Join-LocalPath $gameRoot $change.path
            $current = Get-Hash $file
            $id = $pending.id
            $displaced = "$file.rne-$id.bak"
            $rollbackCopy = "$file.rne-$id-restore.bak"
            [IO.File]::Delete("$file.rne-$id.tmp")
            [IO.File]::Delete("$file.rne-$id-restore.tmp")
            if ([IO.File]::Exists($displaced) -and (Get-Hash $displaced) -ne $change.before) {
                if (-not $completed -and $current -eq $change.after) { Move-Atomic $displaced $file }
                throw "Cambio externo conservado durante la instalacion: $file"
            }
            if ([IO.File]::Exists($rollbackCopy) -and (Get-Hash $rollbackCopy) -ne $change.after) {
                if (-not $completed -and $current -eq $change.before) { Move-Atomic $rollbackCopy $file }
                throw "Cambio externo conservado durante la restauracion: $file"
            }
            if ($completed) {
                if ($change.path -match $targetPattern) { Assert-Hash $file $change.after }
            } elseif ($current -ne $change.before) {
                if ($current -ne $change.after) { throw "El archivo se modifico durante la operacion: $file. Se conserva el respaldo." }
                [IO.File]::Delete($rollbackCopy)
                Set-GameFile $change.path $current $change.before "$id-restore"
            }
            [IO.File]::Delete($displaced)
            [IO.File]::Delete($rollbackCopy)
        } catch { $problems.Add($_.Exception.Message) }
    }
    if ($problems.Count) { throw ($problems -join [Environment]::NewLine) }
    [IO.File]::Delete($pendingFile)
}

function Complete-Transaction($next, $changes) {
    if (-not [IO.File]::Exists($ownerFile)) { Write-JsonAtomic $ownerFile @{identity = $identity; state = $stateDir} }
    Write-JsonAtomic $pendingFile @{id = $next.id; changes = @($changes.ToArray())}
    try {
        foreach ($change in $changes) {
            Set-GameFile $change.path $change.before $change.after $next.id
        }
        Write-JsonAtomic $stateFile $next
    } catch {
        $problem = $_
        try { Undo-Pending } catch { Write-Warning "Restauracion pendiente: $_" }
        throw $problem
    }
    Undo-Pending
}

function Register-Change($changes, $relative, $before, $after) {
    if ($before -ne $after) {
        Save-Blob (Join-LocalPath $gameRoot $relative) $before
        if ($after) { Assert-Hash (Get-Blob $after) $after }
        [void]$changes.Add(@{path = $relative; before = $before; after = $after})
    }
}

function Get-CacheHashes {
    $hashes = @{}
    $folder = Join-LocalPath $gameRoot 'languagebarrier/fonts'
    if ([IO.Directory]::Exists($folder)) {
        foreach ($name in [IO.Directory]::EnumerateFiles($folder)) {
            $relative = 'languagebarrier/fonts/' + [IO.Path]::GetFileName($name)
            if ($relative -match $cachePattern) {
                $hashes[$relative] = Get-Hash (Join-LocalPath $gameRoot $relative)
            }
        }
    }
    return $hashes
}

function Get-ManagedFiles($state) {
    $files = @{}
    foreach ($entry in @($state.files)) {
        if (-not $entry -or $entry.path -isnot [string] -or $entry.path -notmatch $targetPattern -or $files.ContainsKey($entry.path)) {
            throw 'El estado del instalador es incorrecto.'
        }
        Assert-Hash (Join-LocalPath $gameRoot $entry.path) $entry.installed
        if ($entry.original) { Assert-Hash (Get-Blob $entry.original) $entry.original }
        $files[$entry.path] = $entry
    }
    return $files
}

function Export-Range($source, $offset, $size, $destination) {
    if ($null -eq $offset -or $null -eq $size -or $offset -lt 0 -or $size -le 0 -or $size -gt 128MB) {
        throw 'Rango CPK incorrecto.'
    }
    $inputFile = [IO.File]::OpenRead($source)
    try {
        if ($offset -gt ($inputFile.Length - $size)) { throw "Rango fuera de $source" }
        $inputFile.Position = $offset
        $output = [IO.File]::Create($destination)
        try {
            $buffer = [byte[]]::new(65536)
            $remaining = $size
            while ($remaining -gt 0) {
                $read = $inputFile.Read($buffer, 0, [int][Math]::Min($remaining, $buffer.Length))
                if (-not $read) { throw "Lectura CPK incompleta: $source" }
                $output.Write($buffer, 0, $read)
                $remaining -= $read
            }
        } finally { $output.Dispose() }
    } finally { $inputFile.Dispose() }
}

function Get-DeltaSource($entry, $baseline) {
    if ($entry.base.path -eq $entry.path -and $null -eq $entry.base.offset -and $null -eq $entry.base.size) {
        if ($baseline -ne $entry.base.sha256) { throw "Base incorrecta: $($entry.path)" }
        return Get-Blob $baseline
    }
    if ($entry.kind -ne 'png' -or $baseline -or $entry.base.path -notin @('bg.cpk', 'system.cpk')) {
        throw "Origen no admitido: $($entry.base.path)"
    }
    $slice = Join-Path $scratch 'base'
    Export-Range (Join-LocalPath $gameRoot $entry.base.path -AllowReadLink) $entry.base.offset $entry.base.size $slice
    return $slice
}

function Install-Distribution($state, $managed, $changes, $next) {
    $manifestPath = Join-LocalPath $packageRoot 'manifest.json'
    $manifestHash = Get-Hash $manifestPath
    if (-not $manifestHash) { throw 'Falta manifest.json. Extrae primero el ZIP descargado desde GitHub Releases.' }
    $manifest = Read-Json $manifestPath
    if ($manifest.schema -ne 1 -or $manifest.steamAppId -ne $appId -or $manifest.coz -ne $cozVersion -or
        $manifest.version -notmatch '\A[0-9]+\.[0-9]+\.[0-9]+(?:-[A-Za-z0-9.-]+)?\z' -or
        -not $manifest.checks -or -not $manifest.files) {
        throw 'El paquete no corresponde a esta version del instalador.'
    }
    foreach ($check in $manifest.checks) {
        if ($check.path -notin @('languagebarrier/versioninfo.json', 'languagebarrier/fonts/noto.ttc') -or
            $check.sha256 -notmatch $hashPattern) { throw 'Requisito de CoZ incorrecto.' }
        Assert-Hash (Join-LocalPath $gameRoot $check.path) $check.sha256
    }
    if ($state.installed -and $state.manifest -eq $manifestHash) {
        Write-Host 'Esta version ya esta instalada y sus archivos se han verificado.'
        return
    }

    Add-Type -AssemblyName WindowsBase, PresentationCore
    $codec = Join-Path $PSScriptRoot 'Codec.cs'
    Add-Type -Path $codec -ReferencedAssemblies WindowsBase, PresentationCore, System.Xaml, System

    $paths = @{}
    $planned = [Collections.Generic.List[object]]::new()
    $number = 0
    foreach ($entry in $manifest.files) {
        if ($entry.path -isnot [string] -or $entry.path -notmatch $targetPattern -or $paths.ContainsKey($entry.path) -or
            $entry.kind -isnot [string] -or $entry.kind -notin @('binary', 'png') -or ($entry.kind -eq 'png') -ne ($entry.path -match '\.png\z') -or
            $entry.delta -isnot [string] -or $entry.delta -notmatch '\Apayload/[0-9]+\.gz\z' -or
            $entry.base.path -isnot [string] -or $entry.resultSha256 -isnot [string] -or
            $entry.base.sha256 -isnot [string] -or $entry.deltaSha256 -isnot [string] -or
            $entry.resultSha256 -notmatch $hashPattern -or $entry.base.sha256 -notmatch $hashPattern -or
            $entry.deltaSha256 -notmatch $hashPattern -or ($null -ne $entry.expectedBefore -and $entry.expectedBefore -notmatch $hashPattern)) {
            throw 'Entrada incorrecta o duplicada en el manifiesto.'
        }
        $paths[$entry.path] = $true
        $target = Join-LocalPath $gameRoot $entry.path
        $installed = Get-Hash $target
        $original = $installed
        if ($managed.ContainsKey($entry.path)) { $original = $managed[$entry.path].original }
        if ($original -ne $entry.expectedBefore) { throw "Base de CoZ modificada o incompatible: $($entry.path)" }
        if ($original -and -not $managed.ContainsKey($entry.path)) { Save-Blob $target $original }
        $delta = Join-LocalPath $packageRoot $entry.delta
        Assert-Hash $delta $entry.deltaSha256

        $source = Get-DeltaSource $entry $original
        Assert-Hash $source $entry.base.sha256
        $output = Join-Path $scratch 'salida'
        [RneDistribution.Codec]::Apply($source, $delta, $output, $entry.kind, $entry.resultSha256)
        $result = Get-Hash $output
        Save-Blob $output $result
        Register-Change $changes $entry.path $installed $result
        [void]$planned.Add(@{path = $entry.path; original = $original; installed = $result})
        [IO.File]::Delete($output)
        $number++
        Write-Progress -Activity 'Reconstruyendo la traduccion' -Status "$number de $($manifest.files.Count)" -PercentComplete (100 * $number / $manifest.files.Count)
    }
    Write-Progress -Activity 'Reconstruyendo la traduccion' -Completed

    foreach ($key in $managed.Keys) {
        if (-not $paths.ContainsKey($key)) {
            Register-Change $changes $key $managed[$key].installed $managed[$key].original
        }
    }

    $currentCache = Get-CacheHashes
    if ($state.installed) {
        $next.cache = @($state.cache)
    } else {
        $next.cache = @(foreach ($key in $currentCache.Keys) {
            Save-Blob (Join-LocalPath $gameRoot $key) $currentCache[$key]
            @{path = $key; hash = $currentCache[$key]}
        })
    }
    foreach ($key in $currentCache.Keys) { Register-Change $changes $key $currentCache[$key] $null }
    $next.installed = $true
    $next.version = $manifest.version
    $next.manifest = $manifestHash
    $next.files = $planned.ToArray()
    Complete-Transaction $next $changes
    Write-Host "Traduccion $($next.version) instalada. Inicia el juego desde Steam."
}

function Restore-Distribution($state, $managed, $changes, $next) {
    if (-not $state.installed) {
        Write-Host 'El instalador no tiene una traduccion registrada para esta carpeta.'
        return
    }
    foreach ($key in $managed.Keys) {
        Register-Change $changes $key $managed[$key].installed $managed[$key].original
    }
    $currentCache = Get-CacheHashes
    foreach ($item in @($state.cache)) {
        if ($item.path -isnot [string] -or $item.path -notmatch $cachePattern) { throw 'Ruta de cache incorrecta en el respaldo.' }
        Register-Change $changes $item.path $currentCache[$item.path] $item.hash
        $currentCache.Remove($item.path)
    }
    foreach ($key in $currentCache.Keys) { Register-Change $changes $key $currentCache[$key] $null }
    Complete-Transaction $next $changes
    Write-Host 'Instalacion anterior restaurada. El respaldo sigue disponible.'
}

function Get-GameIdentity($directory) {
    Add-Type -TypeDefinition @'
using System;
using System.ComponentModel;
using System.Runtime.InteropServices;
using Microsoft.Win32.SafeHandles;

namespace RneDistribution
{
    public static class WindowsDirectory
    {
        [StructLayout(LayoutKind.Sequential)]
        private struct FileInformation
        {
            public uint Attributes;
            public System.Runtime.InteropServices.ComTypes.FILETIME Created, Accessed, Written;
            public uint Volume, SizeHigh, SizeLow, Links, IndexHigh, IndexLow;
        }

        [DllImport("kernel32.dll", CharSet = CharSet.Unicode, SetLastError = true)]
        private static extern SafeFileHandle CreateFile(string path, uint access, uint share,
            IntPtr security, uint disposition, uint flags, IntPtr template);

        [DllImport("kernel32.dll", SetLastError = true)]
        private static extern bool GetFileInformationByHandle(SafeFileHandle handle, out FileInformation information);

        public static string Identity(string path)
        {
            const uint shareReadWriteDelete = 7, openExisting = 3, backupSemantics = 0x02000000;
            using (SafeFileHandle handle = CreateFile(path, 0, shareReadWriteDelete,
                IntPtr.Zero, openExisting, backupSemantics, IntPtr.Zero))
            {
                FileInformation info;
                if (handle.IsInvalid || !GetFileInformationByHandle(handle, out info))
                    throw new Win32Exception(Marshal.GetLastWin32Error());
                return String.Format("{0:x8}{1:x8}{2:x8}", info.Volume, info.IndexHigh, info.IndexLow);
            }
        }
    }
}
'@
    return [RneDistribution.WindowsDirectory]::Identity($directory)
}

try {
    $gameRoot = Get-GamePath $Juego
    if (-not $Paquete) { $Paquete = Split-Path -Parent $PSScriptRoot }
    $packageRoot = [IO.Path]::GetFullPath($Paquete).TrimEnd('\')
    $stateRoot = [IO.Path]::GetFullPath($EstadoLocal).TrimEnd('\')
    if ($stateRoot -eq $gameRoot -or $stateRoot.StartsWith($gameRoot + '\', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'El respaldo debe estar fuera de la carpeta del juego.'
    }
    $identity = Get-GameIdentity $gameRoot
    $gameLock = Join-LocalPath $gameRoot 'RNE-ES-instalador.lock'
    $lock = [IO.FileStream]::new($gameLock, [IO.FileMode]::OpenOrCreate, [IO.FileAccess]::ReadWrite,
        [IO.FileShare]::None, 4096, [IO.FileOptions]::DeleteOnClose)
    try {
        [void][IO.Directory]::CreateDirectory($stateRoot)
        if (Test-ReparsePoint $stateRoot) { throw 'Selecciona una carpeta real para el respaldo.' }
        $stateDir = Join-LocalPath $stateRoot $identity
        $ownerFile = Join-LocalPath $gameRoot 'RNE-ES-estado.json'
        if ([IO.File]::Exists($ownerFile)) {
            $owner = Read-Json $ownerFile
            if ($owner.identity -ne $identity) { throw 'El estado del instalador corresponde a otra copia fisica del juego.' }
            if ($owner.state -ne $stateDir) { throw "Esta instalacion usa otro respaldo: $($owner.state)" }
            if (-not [IO.Directory]::Exists($stateDir)) { throw "Falta el respaldo de esta instalacion: $stateDir" }
        }
        [void][IO.Directory]::CreateDirectory($stateDir)
        $stateFile = Join-LocalPath $stateDir 'estado.json'
        $pendingFile = Join-LocalPath $stateDir 'pendiente.json'
        [void][IO.Directory]::CreateDirectory((Join-LocalPath $stateDir 'originales'))
        Undo-Pending
        $state = if ([IO.File]::Exists($stateFile)) { Read-Json $stateFile } else { @{installed = $false; files = @()} }
        $managed = Get-ManagedFiles $state
        $changes = [Collections.Generic.List[object]]::new()
        $next = @{id = [guid]::NewGuid().ToString('N'); installed = $false; files = @()}
        $scratch = Join-LocalPath $stateDir 'temporal'
        [void][IO.Directory]::CreateDirectory($scratch)
        try {
            if ($Accion -eq 'Instalar') { Install-Distribution $state $managed $changes $next }
            else {
                Restore-Distribution $state $managed $changes $next
                [IO.File]::Delete($ownerFile)
            }
        } finally {
            [IO.File]::Delete((Join-LocalPath $scratch 'salida'))
            [IO.File]::Delete((Join-LocalPath $scratch 'base'))
        }
    } finally { $lock.Dispose() }
} catch {
    [Console]::Error.WriteLine($_.Exception.Message)
    exit 1
}
