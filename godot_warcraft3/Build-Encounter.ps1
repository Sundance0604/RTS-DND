param(
    [string]$GameDir = "D:\game\war3\Warcraft III 1.30",
    [string]$Godot = "D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe",
    [string]$CascDll,
    [switch]$SkipArt
)
$ErrorActionPreference = "Stop"
Push-Location $PSScriptRoot
$previousSources = $env:RestoreSources
try {
    if (!(Test-Path -LiteralPath $Godot -PathType Leaf)) { throw "Specify the Godot .NET console executable with -Godot." }
    $app = Join-Path $PSScriptRoot 'apps/game'
    $sdk = Join-Path (Split-Path $Godot) "GodotSharp/Tools/nupkgs"
    $env:RestoreSources = $sdk
    $work = Join-Path $PSScriptRoot '.local'
    New-Item -ItemType Directory -Path $work -Force | Out-Null
    dotnet build "$app/godot_warcraft3.csproj" --source $sdk -p:NuGetAudit=false
    if ($LASTEXITCODE) { throw 'C# build failed.' }
    & $Godot --headless --path $app --import --log-file "$work/import.log"
    if ($LASTEXITCODE) { throw 'Godot import failed.' }
    if (!$SkipArt) {
        $vendor = Join-Path $PSScriptRoot "tools/mpq-extract/vendor/stormlib"
        if ($CascDll) {
            New-Item -ItemType Directory -Path $vendor -Force | Out-Null
            Copy-Item -LiteralPath $CascDll -Destination "$vendor/CascLib.dll"
        }
        if (!(Test-Path -LiteralPath "$vendor/CascLib.dll")) { throw 'Provide a local x64 CascLib.dll with -CascDll.' }
        if (!(Test-Path -LiteralPath 'node_modules/koffi')) {
            npm.cmd ci --ignore-scripts --no-audit --no-fund
            if ($LASTEXITCODE) { throw 'npm install failed.' }
        }
        node tools/encounter-pack.mjs $GameDir $Godot
        if ($LASTEXITCODE) { throw 'Art pack build failed.' }
    }
    & $Godot --headless --path $app --log-file "$work/tests.log" --quit-after 360 --script res://encounter/tests/check.gd
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$work/tests.log" -Pattern "Assertions: \d+\s+Failures: 0") -or
        (Select-String -LiteralPath "$work/tests.log" -Pattern "^(SCRIPT ERROR|ERROR|FAIL:)")) { throw 'Encounter tests failed. Inspect .local/tests.log.' }
    & $Godot --headless --path $app --log-file "$work/nvn-tests.log" --quit-after 360 --script res://encounter/tests/nvn.gd
    if ($LASTEXITCODE -or !(Select-String -LiteralPath "$work/nvn-tests.log" -Pattern "NvN assertions: \d+\s+failures: 0\s+skills: 15") -or
        (Select-String -LiteralPath "$work/nvn-tests.log" -Pattern "^(SCRIPT ERROR|ERROR|FAIL:)")) { throw 'NvN tests failed. Inspect .local/nvn-tests.log.' }
} finally {
    $env:RestoreSources = $previousSources
    Pop-Location
}
