param([string]$Game = 'D:\game\war3\Warcraft III 1.30')
$ErrorActionPreference = 'Stop'
$work = Join-Path $PSScriptRoot '.build'
New-Item -ItemType Directory -Path $work -Force | Out-Null
$lib = Join-Path $Game 'JassHelper\sfmpq.dll'
if (-not (Test-Path -LiteralPath $lib)) { throw 'Specify the 1.30.4 folder with -Game.' }
Push-Location -LiteralPath $work
try {
    & "$env:windir\Microsoft.NET\Framework\v4.0.30319\csc.exe" /nologo /platform:x86 /out:Pack.exe ..\src\Pack.cs
    if ($LASTEXITCODE -ne 0) { throw 'C# build failed' }
    Copy-Item -LiteralPath '..\src\war3map.j' -Destination 'war3map.j'
    & '.\Pack.exe' $lib
    if ($LASTEXITCODE -ne 0) { throw 'Map build failed' }
    Copy-Item -LiteralPath 'D20Skirmish.w3x' -Destination '..\D20Skirmish.w3x'
} finally {
    Pop-Location
}
