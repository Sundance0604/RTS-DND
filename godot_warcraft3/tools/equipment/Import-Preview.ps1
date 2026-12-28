#requires -Version 7.4
# Build previews incrementally. Each previous importer may return on a cache hit.
param(
    [string]$Inbox = "$PSScriptRoot/../../.local/warrior-inbox",
    [string]$Lib = 'D:\download\BG3ModManager_Latest\_Lib',
    [switch]$Force
)
. "$PSScriptRoot/Import-Armor.ps1" -Inbox $Inbox -Lib $Lib -Force:$Force
try { & "$PSScriptRoot/Import-Materials.ps1" -Inbox $Inbox -Lib $Lib -Force:$Force }
catch { Write-Warning "Material import failed. Keeping previous catalog. $_" }
. "$PSScriptRoot/Import-Himbo.ps1"
Import-Himbo
. "$PSScriptRoot/Import-Complexions.ps1"
Import-Complexions
try { & "$PSScriptRoot/Import-Hair.ps1" -Inbox $Inbox -Lib $Lib -Force:$Force }
catch { Write-Warning "Hair import failed. Keeping existing preview. $_" }
$folder="$PSScriptRoot/../../.local/motion/equipment/faces"
[void][IO.Directory]::CreateDirectory($folder)
$manifest="$folder/catalog.json"
$source=Get-ChildItem -LiteralPath "$Inbox/Body" -File -ErrorAction SilentlyContinue |
    Where-Object Name -like 'SAFT Heads Vanilla Atlas*.zip' | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
if (!$source) {
    if (Test-Path -LiteralPath $manifest) { Save-Index @{} $manifest }
    return
}
$hash=(Get-FileHash $PSCommandPath).Hash+(Get-FileHash $skinWriter).Hash+(Get-FileHash $writerSource).Hash
$id=Get-Key ($hash+'|'+$source.FullName+'|'+$source.Length+'|'+$source.LastWriteTimeUtc.Ticks)
$out="$folder/$id"
if (!$Force -and [IO.File]::Exists($manifest)) {
    $record=Get-Content -Raw -LiteralPath $manifest | ConvertFrom-Json -AsHashtable
    if ($record.id -eq $id) {
        $valid=$true
        foreach ($key in $record.sizes.Keys) {
            $info=[IO.FileInfo]::new("$out/$key")
            if (!$info.Exists -or $info.Length -ne $record.sizes[$key]) { $valid=$false; break }
        }
        if ($valid) {Write-Host "SAFT: $($record.faces.Count) cached faces.";return}
    }
}
Initialize-Importer
if (!('ArmorSkin' -as [type])) {
    Add-Type -TypeDefinition ([IO.File]::ReadAllText($skinWriter)) -ReferencedAssemblies "$Lib/LSLib.dll","$Lib/OpenTK.Mathematics.dll","System.Collections","System.Runtime","System.IO" -CompilerOptions '/nowarn:1701,1702'
}
[void][IO.Directory]::CreateDirectory($out)
$temp="$out/$([guid]::NewGuid()).pak"
$pack=$null
try {
    $archive=[IO.Compression.ZipFile]::OpenRead($source.FullName)
    try {
        [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('SAFT_Heads.pak'),$temp)
    } finally { $archive.Dispose() }
    $pack=[LSLib.LS.PackageReader]::new().Read($temp,$false)
    $faces=@()
    foreach ($entry in $pack.Files) {
        if ($entry.Name -notmatch '/(?:TIF_F|HFL_M)_Head_(Elfling\d+(Alt)?|Halfling\d+Masc)\.GR2$') {continue}
        $name=$Matches[1]
        $male=$name -like 'Halfling*'
        $prefix="faces/$id/$name"
        try {
            $mem=Read-Content $entry
            try {
                $model=[LSLib.Granny.Model.Root]::new()
                [LSLib.Granny.GR2.GR2Reader]::new($mem).Read($model)
            } finally { $mem.Dispose() }
            # Keep the actual eyes, ears and closed mouth. The untextured cards
            # used for the lash and scalp overlays require separate atlas data.
            for ($i=$model.Meshes.Count-1; $i -ge 0; $i--) {
                if ($model.Meshes[$i].Name -match 'Tearline|Eyelashes|Eyeshadow|Scalp') { $model.Meshes.RemoveAt($i) }
            }
            if ($model.Meshes.Count -ne 4 -or $model.Meshes[2].Name -notmatch '_Eyes_Mesh$') {throw 'Unsupported head layout'}
            $bones=[string[]]$model.Skeletons[0].Bones.Name
            $maps=@{}
            foreach ($tag in 'BM','CLEA','HMVY','MSK','NM') {
                if ($male -and $tag -eq 'BM') {continue}
                $path=($entry.Name -replace '\.GR2$','')+'_'+$tag+'.DDS'
                $tex=$pack.Files | Where-Object Name -eq $path | Select-Object -First 1
                if (!$tex -and $male -and $tag -eq 'MSK') {continue}
                if (!$tex) {throw "Missing $tag"}
                $mem=Read-Content $tex
                try {
                    $bytes=$mem.ToArray()
                    if ([BitConverter]::ToUInt32($bytes,12) -lt 1024 -or [BitConverter]::ToUInt32($bytes,16) -lt 1024) {throw "Small $tag"}
                    [IO.File]::WriteAllBytes("$out/$name-$tag.dds",$bytes)
                } finally { $mem.Dispose() }
                $maps[$tag.ToLowerInvariant()]="$prefix-$tag.dds"
            }
            [EquipmentMesh]::Write($model,"$out/$name.meshbin")
            [ArmorSkin]::Write($model,"$out/$name.skinbin",$bones)
            $faces+=@{name=$name;slot='head';face="$prefix.meshbin";skin="$prefix.skinbin";rig=$bones;channels=$maps;body=$(if ($male){'HUM_M'}else{'HUM_F'})}
        } catch { Write-Warning "$name $($_.Exception.Message)" }
    }
    if (!$faces.Count) {throw 'No complete SAFT face sets'}
    $sizes=@{}
    foreach ($asset in Get-ChildItem -LiteralPath $out -File -Exclude *.pak) { $sizes[$asset.Name]=$asset.Length }
    Save-Index @{id=$id;source=$source.Name;faces=$faces;sizes=$sizes} $manifest
    Write-Host "SAFT: $($faces.Count) face sets imported."
} finally {
    if ($pack) {$pack.Dispose()}
    if ([IO.File]::Exists($temp)) {[IO.File]::Delete($temp)}
}
