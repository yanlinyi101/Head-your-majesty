param([string]$Godot = "godot")
$ErrorActionPreference = "Stop"
$root = (Resolve-Path -LiteralPath (Join-Path $PSScriptRoot '..')).Path
$version = (Select-String -LiteralPath (Join-Path $root 'project.godot') -Pattern '^config/version="([0-9.]+)"$').Matches[0].Groups[1].Value
$build = Join-Path $root "artifacts\steam-playtest-$version"
$windows = Join-Path $build 'windows'
$zip = Join-Path $build "HeadsOffParty-$version-win64.zip"
if (Test-Path -LiteralPath $zip) {
    throw "Build $version already exists. Increment config/version in project.godot before exporting another candidate."
}
New-Item -ItemType Directory -Path $windows -Force | Out-Null
Push-Location -LiteralPath $root
try {
    # Pre-register the extension before the first Godot 4.6.2 editor scan.
    if (-not (Test-Path -LiteralPath '.godot/extension_list.cfg')) {
        New-Item -ItemType Directory -Path '.godot' -Force | Out-Null
        Set-Content -LiteralPath '.godot/extension_list.cfg' -Value 'res://addons/godotsteam/godotsteam.gdextension' -Encoding ascii
    }
    & $Godot --headless --import *> (Join-Path $build 'import.log')
    if ($LASTEXITCODE -ne 0) { throw 'Import failed. See import.log.' }
    $exe = Join-Path $windows 'HeadsOffParty.exe'
    & $Godot --headless --export-release 'Windows Playtest' $exe *> (Join-Path $build 'export.log')
    if ($LASTEXITCODE -ne 0) { throw 'Export failed. See export.log.' }
    & $Godot --headless --script res://tools/write_engine_notices.gd -- (Join-Path $windows 'EngineNotices.txt')
    if ($LASTEXITCODE -ne 0) { throw 'Engine notices failed.' }
    Copy-Item -LiteralPath 'addons/godotsteam/license.md' -Destination (Join-Path $windows 'GodotSteam-LICENSE.md')
    $files = @('HeadsOffParty.exe', 'HeadsOffParty.pck', 'steam_api64.dll',
        'libgodotsteam.windows.template_release.x86_64.dll', 'GodotSteam-LICENSE.md', 'EngineNotices.txt')
    $paths = foreach ($file in $files) {
        $path = Join-Path $windows $file
        if ((Get-Item -LiteralPath $path).Length -le 0) { throw "Empty build file: $file" }
        $path
    }
    Compress-Archive -LiteralPath $paths -DestinationPath $zip -CompressionLevel Fastest
    Get-FileHash -Algorithm SHA256 -LiteralPath $zip,(Join-Path $windows 'HeadsOffParty.pck') |
        ForEach-Object { "$($_.Hash)  $(Split-Path -Leaf $_.Path)" } |
        Tee-Object -FilePath (Join-Path $build 'SHA256SUMS.txt')
} finally {
    Pop-Location
}
