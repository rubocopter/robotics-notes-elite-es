function Get-SteamGames([string]$appId) {
    $libraries = @(
        (Get-ItemPropertyValue -Path 'HKCU:\Software\Valve\Steam' -Name SteamPath -ErrorAction SilentlyContinue)
        (Get-ItemPropertyValue -Path 'HKLM:\SOFTWARE\WOW6432Node\Valve\Steam' -Name InstallPath -ErrorAction SilentlyContinue)
        (Join-Path ([Environment]::GetEnvironmentVariable('ProgramFiles(x86)')) 'Steam')
    ) | Where-Object { $_ -and [IO.Directory]::Exists($_) } | Select-Object -Unique
    $extra = foreach ($library in $libraries) {
        $vdf = Join-Path $library 'steamapps/libraryfolders.vdf'
        if ([IO.File]::Exists($vdf)) {
            try {
                foreach ($match in [regex]::Matches([IO.File]::ReadAllText($vdf), '(?m)^\s*"path"\s+"([^"]+)"')) {
                    $match.Groups[1].Value.Replace('\\', '\')
                }
            } catch [IO.IOException], [UnauthorizedAccessException] {
                continue
            }
        }
    }
    $found = [Collections.Generic.HashSet[string]]::new([StringComparer]::OrdinalIgnoreCase)
    foreach ($library in @($libraries) + @($extra) | Where-Object { $_ } | Select-Object -Unique) {
        $acf = Join-Path $library "steamapps/appmanifest_$appId.acf"
        if (-not [IO.File]::Exists($acf)) { continue }
        try {
            $appManifest = [IO.File]::ReadAllText($acf)
        } catch [IO.IOException], [UnauthorizedAccessException] {
            continue
        }
        $folder = [regex]::Match($appManifest, '(?m)^\s*"installdir"\s+"([^"]+)"').Groups[1].Value
        if ($folder -and [IO.Path]::GetFileName($folder) -ceq $folder) {
            $candidate = Join-Path $library "steamapps/common/$folder"
            if ([IO.File]::Exists((Join-Path $candidate 'Game.exe'))) {
                $fullPath = [IO.Path]::GetFullPath($candidate).TrimEnd('\')
                if ($found.Add($fullPath)) { $fullPath }
            }
        }
    }
}
