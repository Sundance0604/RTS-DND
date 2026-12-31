param([string]$Source = "$PSScriptRoot/../IslandLab/Content", [string]$UE = $env:UE_ROOT)
$ErrorActionPreference = 'Stop'
$names = '__ExternalActors__','__ExternalObjects__','FirstPerson','Characters','Input','LevelPrototyping',
         'MWLandscapeAutoMaterial','Frostholm','ocean_material'
if (!(Test-Path -LiteralPath "$Source/FirstPerson/Lvl_FirstPerson.umap")) { throw 'Missing island map' }
$actors = '__ExternalActors__/FirstPerson/Lvl_FirstPerson'
$owner = '3/NQ/C8TU4MY3LS7QNB4YUKYWE6.uasset'
# These external actors belong to the specific editor snapshot, never to the runtime scene.
$brushes = 'E/GC/J7VXDK2TOA87HRQJ72DXH9.uasset','A/EE/8S82IICEAX7UVK8YR1LIRM.uasset',
           '9/4F/8VIN3DTS7WRPR90QKQUFN3.uasset','B/W5/P8QA1U13W2FPOGVAGNRJXW.uasset',
           'D/M1/MBEX2FVAZD61CSPVF12APC.uasset'
$backup = "$PSScriptRoot/Saved/IslandEditor"
$baked = "$backup/Runtime/$([IO.Path]::GetFileName($owner))"
$root = "$PSScriptRoot/Content/$actors"
$specialAssets = @($owner) + $brushes | ForEach-Object { [IO.Path]::GetFileName($_) }
$installed = (Test-Path -LiteralPath "$root/$owner") -and (Test-Path -LiteralPath $baked) -and
             ((Get-FileHash -LiteralPath "$root/$owner").Hash -eq (Get-FileHash -LiteralPath $baked).Hash)
if (!(Test-Path -LiteralPath "$Source/$actors/$owner")) { throw 'Unexpected island snapshot' }
$files = foreach ($name in $names) {
    $base = (Resolve-Path -LiteralPath "$Source/$name").Path
    foreach ($item in Get-ChildItem -LiteralPath $base -Recurse -File) {
        $target = "$PSScriptRoot/Content/$name" + $item.FullName.Substring($base.Length)
        if ($installed -and $item.Name -in $specialAssets) {
            continue
        }
        if (Test-Path -LiteralPath $target) {
            if ((Get-FileHash -LiteralPath $target).Hash -ne (Get-FileHash -LiteralPath $item.FullName).Hash) {
                throw "Existing asset differs, no files copied: $target"
            }
        } else {
            [pscustomobject]@{Source=$item.FullName;Target=$target}
        }
    }
}
foreach ($file in $files) {
    [IO.Directory]::CreateDirectory([IO.Path]::GetDirectoryName($file.Target)) | Out-Null
    [IO.File]::Copy($file.Source, $file.Target, $false)
    if ((Get-FileHash -LiteralPath $file.Target).Hash -ne (Get-FileHash -LiteralPath $file.Source).Hash) {
        throw "Asset verification failed: $($file.Target)"
    }
}
Write-Host "Verified $($names.Count) island folders, copied $(@($files).Count) new files."
if ($installed) { return }
if (!$UE) {
    $UE = (Get-ItemProperty 'HKLM:\SOFTWARE\EpicGames\Unreal Engine\5.8' -ErrorAction SilentlyContinue).InstalledDirectory
    if (!$UE) { $UE = 'D:\software\epic\download\UE_5.8' }
}
& "$PSScriptRoot/Play.ps1" -BuildOnly -UE $UE
$editor = "$UE/Engine/Binaries/Win64/UnrealEditor-Cmd.exe"
$log = "$PSScriptRoot/Saved/Logs/island-import.log"
$proc = Start-Process $editor -WindowStyle Hidden -PassThru -Wait -ArgumentList @(
    ('"' + $PSScriptRoot + '/NvnArena.uproject"'),'-run=NvnIsland','-NullRHI','-Unattended','-NoSound',
    '-NoP4','-NoSplash','-NoLiveCoding','-DisablePlugins=AndroidFileServer',('"-abslog=' + $log + '"'))
if ($proc.ExitCode -ne 0 -or !(Test-Path -LiteralPath $baked)) { throw "Island export failed. See $log" }
$archive = Join-Path $backup ([guid]::NewGuid().ToString())
New-Item -ItemType Directory -Path $archive | Out-Null
foreach ($rel in @($owner) + $brushes) {
    $path = "$root/$rel"
    if ((Get-FileHash -LiteralPath $path).Hash -ne (Get-FileHash -LiteralPath "$Source/$actors/$rel").Hash) {
        throw "Imported asset changed: $path"
    }
}
foreach ($rel in $brushes) {
    Move-Item -LiteralPath "$root/$rel" -Destination $archive
}
Copy-Item -LiteralPath "$root/$owner" -Destination $archive
Copy-Item -LiteralPath $baked -Destination "$root/$owner"
Write-Host "Prepared the runtime landscape. Original imports: $archive"
