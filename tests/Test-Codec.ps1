$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

if ($PSVersionTable.PSEdition -ne 'Desktop' -or
    $PSVersionTable.PSVersion.Major -ne 5 -or $PSVersionTable.PSVersion.Minor -ne 1) {
    throw 'Run this test with Windows PowerShell 5.1.'
}

$codec = Join-Path (Split-Path -Parent $PSScriptRoot) 'installer\Codec.cs'
if (-not (Test-Path -LiteralPath $codec -PathType Leaf)) {
    throw "Codec implementation is missing: $codec"
}
Add-Type -AssemblyName WindowsBase, PresentationCore
Add-Type -Path $codec -ReferencedAssemblies WindowsBase, PresentationCore, System.Xaml, System

function Get-Sha256([byte[]] $Bytes) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try { return [BitConverter]::ToString($sha.ComputeHash($Bytes)).Replace('-', '') }
    finally { $sha.Dispose() }
}

function Assert-Equal($Expected, $Actual, [string] $Label) {
    if ($Expected -ne $Actual) {
        throw "$Label expected '$Expected', got '$Actual'."
    }
}

function Write-Delta([scriptblock] $Body) {
    $file = [IO.File]::Create($delta)
    try {
        $gzip = [IO.Compression.GZipStream]::new($file, [IO.Compression.CompressionMode]::Compress)
        $writer = [IO.BinaryWriter]::new($gzip)
        try { & $Body $writer }
        finally { $writer.Dispose() }
    }
    finally { $file.Dispose() }
}

function Write-BinaryHeader([IO.BinaryWriter] $Writer, [int] $Length) {
    $Writer.Write([Text.Encoding]::ASCII.GetBytes('RNEDIFF1'))
    $Writer.Write($Length)
}

function Write-Record([IO.BinaryWriter] $Writer, [byte[]] $Diff, [byte[]] $Extra, [int] $Seek) {
    $Writer.Write($Diff.Length)
    $Writer.Write($Extra.Length)
    $Writer.Write($Seek)
    $Writer.Write($Diff)
    $Writer.Write($Extra)
}

function Get-BigEndian([uint32] $Value) {
    $bytes = [BitConverter]::GetBytes($Value)
    [Array]::Reverse($bytes)
    return ,$bytes
}

function New-PngChunk([string] $Type, [byte[]] $Data) {
    $payload = [Text.Encoding]::ASCII.GetBytes($Type) + $Data
    $crc = [uint32]::MaxValue
    foreach ($value in $payload) {
        $crc = $crc -bxor $value
        for ($bit = 0; $bit -lt 8; $bit++) {
            $low = $crc -band 1
            $crc = $crc -shr 1
            if ($low) { $crc = $crc -bxor [uint32]3988292384 }
        }
    }
    return ,[byte[]]((Get-BigEndian $Data.Length) + $payload + (Get-BigEndian ($crc -bxor [uint32]::MaxValue)))
}

function New-StoredZlib([byte[]] $Bytes) {
    $a = 1
    $b = 0
    foreach ($value in $Bytes) {
        $a = ($a + $value) % 65521
        $b = ($b + $a) % 65521
    }
    $blockSize = [BitConverter]::GetBytes([uint16]$Bytes.Length)
    $inverted = [BitConverter]::GetBytes([uint16](65535 - $Bytes.Length))
    return ,[byte[]](@(0x78, 0x01, 0x01) + $blockSize + $inverted + $Bytes +
        (Get-BigEndian (($b -shl 16) -bor $a)))
}

function Write-PixelDelta {
    param(
        [int] $Width = 3, [int] $Height = 1, [int] $Changed = 1,
        [byte[]] $Metadata = @(), [byte[]] $Mask = @(0x40),
        [byte[]] $Pixels = @(4, 17, 222, 129), [byte[]] $Trailing = @()
    )
    Write-Delta {
        param($writer)
        $writer.Write([Text.Encoding]::ASCII.GetBytes('RNEPIX01'))
        $writer.Write($Width)
        $writer.Write($Height)
        $writer.Write($Changed)
        $writer.Write($Metadata.Length)
        $writer.Write($Metadata)
        $writer.Write($Mask)
        $writer.Write($Pixels)
        $writer.Write($Trailing)
    }
}

function Assert-Rejected([string] $Kind, [string] $Hash, [string] $Label, [string] $ErrorPattern = '') {
    $sentinel = [byte[]]@(12, 34, 56)
    [IO.File]::WriteAllBytes($output, $sentinel)
    $rejected = $false
    try { [RneDistribution.Codec]::Apply($source, $delta, $output, $Kind, $Hash) }
    catch [Management.Automation.MethodInvocationException] {
        if ($ErrorPattern -and $_.Exception.InnerException.Message -notmatch $ErrorPattern) { throw }
        $rejected = $true
    }
    if (-not $rejected) { throw "$Label was accepted." }
    Assert-Equal (Get-Sha256 $sentinel) (Get-Sha256 ([IO.File]::ReadAllBytes($output))) "$Label output"
}

$temp = Join-Path ([IO.Path]::GetTempPath()) ('rne-codec-' + [Guid]::NewGuid().ToString('N'))
[void][IO.Directory]::CreateDirectory($temp)
try {
    $source = Join-Path $temp 'source.bin'
    $delta = Join-Path $temp 'delta.gz'
    $output = Join-Path $temp 'output.bin'
    [IO.File]::WriteAllBytes($source, [byte[]]@(1, 250, 10, 20, 255))
    $binaryExpected = Get-Sha256 ([byte[]]@(0, 1, 170, 7, 8, 3, 3, 1, 3, 4, 187))
    Write-Delta {
        param($writer)
        Write-BinaryHeader $writer 11
        Write-Record $writer @(255, 7) @(170) -4
        Write-Record $writer @(7, 8, 2, 9) @() 5
        Write-Record $writer @() @() -3
        Write-Record $writer @(2, 3, 4) @(187) 0
    }
    [RneDistribution.Codec]::Apply($source, $delta, $output, 'binary', $binaryExpected.ToLowerInvariant())
    Assert-Equal $binaryExpected (Get-Sha256 ([IO.File]::ReadAllBytes($output))) 'Binary reconstruction'
    $emptyHash = Get-Sha256 ([byte[]]@())
    Assert-Rejected 'binary' $emptyHash 'Binary hash mismatch'
    $gzipBytes = [IO.File]::ReadAllBytes($delta)
    [IO.File]::WriteAllBytes($delta, [byte[]]($gzipBytes[0..($gzipBytes.Length - 5)]))
    Assert-Rejected 'binary' $binaryExpected 'Truncated gzip footer'
    $footer = $gzipBytes[($gzipBytes.Length - 8)..($gzipBytes.Length - 1)]
    [IO.File]::WriteAllBytes($delta, [byte[]]($gzipBytes + $footer))
    Assert-Rejected 'binary' $binaryExpected 'Trailing gzip bytes with a duplicate footer' 'after the gzip member'
    [IO.File]::WriteAllBytes($delta, [byte[]]($gzipBytes + $gzipBytes))
    Assert-Rejected 'binary' $binaryExpected 'Concatenated gzip members'
    Assert-Rejected 'unknown' $binaryExpected 'Unknown codec'

    Write-Delta { param($writer) Write-BinaryHeader $writer 0 }
    [RneDistribution.Codec]::Apply($source, $delta, $output, 'binary', $emptyHash)
    Assert-Equal 0 (Get-Item -LiteralPath $output).Length 'Empty binary target'

    Write-Delta { param($writer) Write-BinaryHeader $writer 1; Write-Record $writer @() @() 0 }
    Assert-Rejected 'binary' $binaryExpected 'Binary record without progress' 'no seek adjustment'
    Write-Delta { param($writer) Write-BinaryHeader $writer 1; Write-Record $writer @(0) @(0) 0 }
    Assert-Rejected 'binary' $binaryExpected 'Binary record beyond target' 'target bounds'
    Write-Delta {
        param($writer)
        Write-BinaryHeader $writer 1
        $writer.Write(-1)
        $writer.Write(1)
        $writer.Write(0)
    }
    Assert-Rejected 'binary' $binaryExpected 'Negative binary count' 'target bounds'
    Write-Delta {
        param($writer)
        Write-BinaryHeader $writer 2
        $writer.Write(0)
        $writer.Write(2)
        $writer.Write(0)
        $writer.Write([byte]5)
    }
    Assert-Rejected 'binary' $binaryExpected 'Truncated literal data' 'Unexpected end'
    Write-Delta { param($writer) Write-BinaryHeader $writer 0; $writer.Write([byte]9) }
    Assert-Rejected 'binary' $emptyHash 'Trailing binary data' 'after the end of the delta'

    $largeSource = [byte[]]::new(65536)
    $largeSource[0] = 255
    $largeSource[65535] = 7
    [IO.File]::WriteAllBytes($source, $largeSource)
    $largeDiff = [byte[]](@(1) * 65538)
    $largeExtra = [byte[]]::new(65537)
    [Random]::new(427).NextBytes($largeExtra)
    $largeExpected = [byte[]]($largeDiff + $largeExtra)
    $largeExpected[1] = 0
    $largeExpected[65536] = 8
    $largeHash = Get-Sha256 $largeExpected
    Write-Delta {
        param($writer)
        Write-BinaryHeader $writer $largeExpected.Length
        Write-Record $writer @() @() -1
        Write-Record $writer $largeDiff $largeExtra 0
    }
    [RneDistribution.Codec]::Apply($source, $delta, $output, 'binary', $largeHash)
    Assert-Equal $largeHash (Get-Sha256 ([IO.File]::ReadAllBytes($output))) 'Binary record crossing buffer boundaries'

    $source = Join-Path $temp 'source.png'
    $output = Join-Path $temp 'output.png'
    # Bgra32 includes partial alpha and nonzero RGB beneath fully transparent alpha.
    $bgra = [byte[]]@(91, 73, 35, 40, 100, 90, 80, 255, 22, 21, 20, 0)
    $bitmap = [Windows.Media.Imaging.BitmapSource]::Create(
        3, 1, 96, 96, [Windows.Media.PixelFormats]::Bgra32, $null, $bgra, 12)
    $encoder = [Windows.Media.Imaging.PngBitmapEncoder]::new()
    $encoder.Frames.Add([Windows.Media.Imaging.BitmapFrame]::Create($bitmap))
    $encoded = [IO.MemoryStream]::new()
    try {
        $encoder.Save($encoded)
        $basePng = $encoded.ToArray()
    }
    finally { $encoded.Dispose() }

    $gamma = New-PngChunk 'gAMA' (Get-BigEndian 90000)
    $physical = New-PngChunk 'pHYs' ([byte[]]((Get-BigEndian 3780) + (Get-BigEndian 3780) + 1))
    $metadata = [byte[]]($gamma + $physical)
    # An irrelevant oversized zTXt chunk with an invalid compressed payload.
    $textPayload = [byte[]]::new(1MB + 1)
    $textPayload[0] = 65
    $rawText = [byte[]]((Get-BigEndian $textPayload.Length) +
        [Text.Encoding]::ASCII.GetBytes('zTXt') + $textPayload + @(0, 0, 0, 0))
    [IO.File]::WriteAllBytes($source, [byte[]]($basePng[0..32] + $gamma + $rawText + $basePng[33..($basePng.Length - 1)]))
    $baseHash = Get-Sha256 ([byte[]]@(35, 73, 91, 40, 80, 90, 100, 255, 20, 21, 22, 0))
    $rasterExpected = Get-Sha256 ([byte[]]@(35, 73, 91, 40, 4, 17, 222, 129, 20, 21, 22, 0))
    Assert-Equal $baseHash ([RneDistribution.Codec]::RasterHash($source)) 'Source straight RGBA'
    Write-PixelDelta -Metadata $metadata
    [RneDistribution.Codec]::Apply($source, $delta, $output, 'png', $rasterExpected)
    Assert-Equal $rasterExpected ([RneDistribution.Codec]::RasterHash($output)) 'Reopened PNG straight RGBA'
    $patched = [IO.File]::ReadAllBytes($output)
    Assert-Equal 8 $patched[24] 'PNG bit depth'
    Assert-Equal 6 $patched[25] 'PNG color type'
    Assert-Equal ([BitConverter]::ToString($metadata)) (
        [BitConverter]::ToString($patched, 33, $metadata.Length)) 'Raw PNG metadata after IHDR'
    Assert-Equal 'IDAT' ([Text.Encoding]::ASCII.GetString($patched, 37 + $metadata.Length, 4)) 'First chunk after metadata'
    Assert-Rejected 'png' $baseHash 'Raster hash mismatch'

    Write-PixelDelta -Changed 0 -Mask 0 -Pixels @()
    [RneDistribution.Codec]::Apply($source, $delta, $output, 'png', $baseHash)
    Assert-Equal $baseHash ([RneDistribution.Codec]::RasterHash($output)) 'Unchanged PNG'
    Write-PixelDelta -Width 4
    Assert-Rejected 'png' $rasterExpected 'PNG dimensions mismatch'
    Write-PixelDelta -Width 2147483647 -Height 2147483647
    Assert-Rejected 'png' $rasterExpected 'PNG dimensions overflow'
    Write-PixelDelta -Changed 2
    Assert-Rejected 'png' $rasterExpected 'PNG changed count mismatch'
    Write-PixelDelta -Pixels @(4, 17, 222)
    Assert-Rejected 'png' $rasterExpected 'Truncated PNG RGBA data'
    Write-PixelDelta -Trailing @(7)
    Assert-Rejected 'png' $rasterExpected 'Trailing PNG delta data'
    Write-PixelDelta -Metadata (New-PngChunk 'tEXt' @(65, 0, 66))
    Assert-Rejected 'png' $rasterExpected 'Unlisted PNG metadata'
    Write-PixelDelta -Metadata (New-PngChunk 'gAMA' @(1))
    Assert-Rejected 'png' $rasterExpected 'Invalid PNG metadata length'
    Write-PixelDelta -Metadata ([byte[]]::new(1MB + 1))
    Assert-Rejected 'png' $rasterExpected 'Oversized PNG metadata'
    $gamma[$gamma.Length - 1] = $gamma[$gamma.Length - 1] -bxor 1
    Write-PixelDelta -Metadata $gamma
    Assert-Rejected 'png' $rasterExpected 'Invalid PNG metadata CRC'

    # Build an indexed 5x2 PNG with tRNS and a single uncompressed DEFLATE block.
    $zlib = New-StoredZlib @(0, 0, 1, 2, 0, 1, 0, 2, 1, 0, 2, 1)
    $ihdr = New-PngChunk 'IHDR' ([byte[]]((Get-BigEndian 5) + (Get-BigEndian 2) + @(8, 3, 0, 0, 0)))
    $plte = New-PngChunk 'PLTE' @(10, 20, 30, 40, 50, 60, 70, 80, 90)
    $trns = New-PngChunk 'tRNS' @(0, 123, 255)
    $idat = New-PngChunk 'IDAT' $zlib
    $iend = New-PngChunk 'IEND' @()
    [IO.File]::WriteAllBytes($source, [byte[]]($basePng[0..7] + $ihdr + $plte + $trns + $idat + $iend))
    $transparent = @(10, 20, 30, 0)
    $partial = @(40, 50, 60, 123)
    $opaque = @(70, 80, 90, 255)
    $indexedHash = Get-Sha256 ([byte[]]($transparent + $partial + $opaque + $transparent + $partial +
        $opaque + $partial + $transparent + $opaque + $partial))
    Assert-Equal $indexedHash ([RneDistribution.Codec]::RasterHash($source)) 'Indexed PNG straight RGBA'
    $newPixels = @(5, 6, 7, 0, 8, 9, 10, 99, 11, 12, 13, 255)
    $patchedIndexedHash = Get-Sha256 ([byte[]]($newPixels[0..3] + $partial + $opaque + $transparent + $partial +
        $opaque + $partial + $transparent + $newPixels[4..11]))
    Write-PixelDelta -Width 5 -Height 2 -Changed 3 -Mask @(0x80, 0xc0) -Pixels $newPixels
    [RneDistribution.Codec]::Apply($source, $delta, $output, 'png', $patchedIndexedHash)
    Assert-Equal $patchedIndexedHash ([RneDistribution.Codec]::RasterHash($output)) 'PNG changes across mask bytes and rows'

    $ihdr = New-PngChunk 'IHDR' ([byte[]]((Get-BigEndian 2) + (Get-BigEndian 1) + @(8, 2, 0, 0, 0)))
    $trns = New-PngChunk 'tRNS' @(0, 10, 0, 20, 0, 30)
    $idat = New-PngChunk 'IDAT' (New-StoredZlib @(0, 10, 20, 30, 40, 50, 60))
    [IO.File]::WriteAllBytes($source, [byte[]]($basePng[0..7] + $ihdr + $trns + $idat + $iend))
    $truecolorHash = Get-Sha256 ([byte[]]@(10, 20, 30, 0, 40, 50, 60, 255))
    Assert-Equal $truecolorHash ([RneDistribution.Codec]::RasterHash($source)) 'Truecolor PNG with tRNS'
    $trns = New-PngChunk 'tRNS' @(10)
    [IO.File]::WriteAllBytes($source, [byte[]]($basePng[0..7] + $ihdr + $trns + $idat + $iend))
    Write-PixelDelta -Width 2 -Changed 0 -Mask 0 -Pixels @()
    $opaqueHash = Get-Sha256 ([byte[]]@(10, 20, 30, 255, 40, 50, 60, 255))
    Assert-Rejected 'png' $opaqueHash 'Invalid truecolor tRNS length' 'Invalid PNG tRNS chunk'

    $grayFixtures = @(
        @{ Depth = 4; Key = @(0, 5); Scanline = @(0, 0x53); PixelBytes = @(85, 85, 85, 0, 51, 51, 51, 255) }
        @{ Depth = 8; Key = @(0, 33); Scanline = @(0, 33, 66); PixelBytes = @(33, 33, 33, 0, 66, 66, 66, 255) }
        @{ Depth = 16; Key = @(33, 33); Scanline = @(0, 33, 33, 33, 32); PixelBytes = @(33, 33, 33, 0, 33, 33, 33, 255) }
    )
    foreach ($fixture in $grayFixtures) {
        $ihdr = New-PngChunk 'IHDR' ([byte[]]((Get-BigEndian 2) + (Get-BigEndian 1) + @($fixture.Depth, 0, 0, 0, 0)))
        $trns = New-PngChunk 'tRNS' $fixture.Key
        $idat = New-PngChunk 'IDAT' (New-StoredZlib $fixture.Scanline)
        [IO.File]::WriteAllBytes($source, [byte[]]($basePng[0..7] + $ihdr + $trns + $idat + $iend))
        Assert-Equal (Get-Sha256 $fixture.PixelBytes) ([RneDistribution.Codec]::RasterHash($source)) (
            "Grayscale PNG with tRNS at depth $($fixture.Depth)")
    }

    Assert-Equal 5 ([IO.Directory]::GetFiles($temp).Length) 'Fixture file count after success and rejection'
    Write-Output "Codec integration tests passed on Windows PowerShell $($PSVersionTable.PSVersion)."
}
finally {
    foreach ($fixture in [IO.Directory]::GetFiles($temp)) { [IO.File]::Delete($fixture) }
    [IO.Directory]::Delete($temp)
}
