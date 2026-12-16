param(
    [Parameter(Mandatory)][ValidateRange(1, 4294967295)][uint32]$PlaytestAppId,
    [Parameter(Mandatory)][ValidateRange(1, 4294967295)][uint32]$WindowsDepotId
)

$ErrorActionPreference = 'Stop'
$project = Join-Path $PSScriptRoot '..\project.godot'
$version = (Select-String -LiteralPath $project -Pattern '^config/version="([0-9.]+)"$').Matches[0].Groups[1].Value
$build = Join-Path $PSScriptRoot "..\artifacts\steam-playtest-$version"
$content = Join-Path $build 'windows'
$files = @(
    'HeadsOffParty.exe'
    'HeadsOffParty.pck'
    'libgodotsteam.windows.template_release.x86_64.dll'
    'steam_api64.dll'
    'GodotSteam-LICENSE.md'
    'EngineNotices.txt'
)

foreach ($entry in Get-ChildItem -LiteralPath $content -Force) {
    if ($entry.Name -cnotin $files -or $entry.PSIsContainer -or
        ($entry.Attributes -band [IO.FileAttributes]::ReparsePoint) -or $entry.Length -eq 0) {
        throw "Unexpected or invalid build entry: $($entry.Name)"
    }
}
$mappings = foreach ($file in $files) {
    if (-not (Test-Path -LiteralPath (Join-Path $content $file) -PathType Leaf)) {
        throw "Missing build file: $file"
    }
    '            "FileMapping" { "LocalPath" "' + $file + '" "DepotPath" "." }'
}

$directory = Join-Path $build 'steampipe'
New-Item -ItemType Directory -Path (Join-Path $directory 'output') -Force | Out-Null
foreach ($mode in 'preview', 'upload') {
    $preview = if ($mode -eq 'preview') { 1 } else { 0 }
    $vdf = @"
"AppBuild"
{
    "AppID" "$PlaytestAppId"
    "Desc" "Heads Off Party Playtest $version"
    "Preview" "$preview"
    "ContentRoot" "..\windows"
    "BuildOutput" ".\output"
    "Depots"
    {
        "$WindowsDepotId"
        {
$($mappings -join [Environment]::NewLine)
        }
    }
}
"@
    $path = Join-Path $directory "app_build_${PlaytestAppId}_$mode.vdf"
    Set-Content -LiteralPath $path -Value $vdf -Encoding ascii
    Write-Output "Prepared $path"
}
