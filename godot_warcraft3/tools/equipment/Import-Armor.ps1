# Run after the rigid equipment importer. Reuse its GR2 writer, input and cache helpers.
#requires -Version 7.4
param(
    [string]$Inbox = "$PSScriptRoot/../../.local/warrior-inbox",
    [string]$Lib = 'D:\download\BG3ModManager_Latest\_Lib',
    [switch]$Force
)
. "$PSScriptRoot/Import-Equipment.ps1" -Inbox $Inbox -Lib $Lib -Force:$Force
$armorCache="$PSScriptRoot/../../.local/motion/armor"
[void][IO.Directory]::CreateDirectory($armorCache)
$skinWriter="$PSScriptRoot/ArmorSkin.cs.txt"
$revision=(Get-FileHash $PSCommandPath).Hash+(Get-FileHash $skinWriter).Hash+(Get-FileHash $writerSource).Hash
$packages=@(Get-ChildItem -LiteralPath "$Inbox/Body","$Inbox/Armor" -File -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '^BCBPak([-.].*)?\.(zip|pak)$' -or $_.Name -eq 'BCBPak.pak' } |
    Sort-Object LastWriteTimeUtc -Descending)
if (!$packages.Count) {
    Save-Index @{} "$armorCache/outfits.json"
    return
}
# The base character uses HUM_F. HUM_FS belongs to a different rest pose.
$zip=$packages[0]
$id=Get-Key ($revision+'|'+$zip.FullName+'|'+$zip.Length+'|'+$zip.LastWriteTimeUtc.Ticks)
$out="$armorCache/$id"
$index="$armorCache/outfits.json"
if (!$Force -and [IO.File]::Exists($index)) {
    $existing=Get-Content -Raw -LiteralPath $index | ConvertFrom-Json -AsHashtable
    if ($existing.id -eq $id) {
        $valid=$true
        foreach ($key in $existing.sizes.Keys) {
            $info=[IO.FileInfo]::new("$out/$key")
            if (!$info.Exists -or $info.Length -ne $existing.sizes[$key]) { $valid=$false; break }
        }
        if ($valid) { Write-Host "Armor: $($existing.sets.Count) cached outfits."; return }
    }
}
Initialize-Importer
if (!('ArmorSkin' -as [type])) {
    Add-Type -TypeDefinition ([IO.File]::ReadAllText($skinWriter)) -ReferencedAssemblies "$Lib/LSLib.dll","$Lib/OpenTK.Mathematics.dll","System.Collections","System.Runtime","System.IO" -CompilerOptions '/nowarn:1701,1702'
}
function Read-ArmorModel($entry) {
    $mem=Read-Content $entry
    try {
        $model=[LSLib.Granny.Model.Root]::new()
        [LSLib.Granny.GR2.GR2Reader]::new($mem).Read($model)
        return $model
    } finally { $mem.Dispose() }
}
[void][IO.Directory]::CreateDirectory($out)
$path=$zip.FullName
$tmp="$out/$([guid]::NewGuid()).pak"
$package=$null
try {
    if ($zip.Extension -eq '.zip') {
        $archive=[IO.Compression.ZipFile]::OpenRead($path)
        try {
            [IO.Compression.ZipFileExtensions]::ExtractToFile($archive.GetEntry('BCBPak.pak'),$tmp)
        } finally { $archive.Dispose() }
        $path=$tmp
    }
    $package=[LSLib.LS.PackageReader]::new().Read($path,$false)
    $base=$package.Files | Where-Object Name -like '*/Humans/_Female/Resources/HUM_F_NKD_Body_A.GR2' | Select-Object -First 1
    $rig=[string[]](Read-ArmorModel $base).Skeletons[0].Bones.Name
    if ($rig.Count -ne 82) {throw 'Unexpected HUM_F base skeleton'}
    $parts=@{}; $sets=@(); $warnings=@(); $sizes=@{}
    # Standard wearable families only. Ignore props, named character costumes and bare-body meshes.
    $families='^(Breastplate|ChainMail|ChainShirt|DrowLeather|Elven_ChainShirt|HalfPlate|Leather|Padded|PlateMail|RingMail|Robe|Scalemail|Splint|StuddedLeather|Hide|Bandit|Adventurer|Monk|Magic_Monk)(_|$)'
    foreach ($entry in $package.Files) {
        if ($entry.Name -notmatch '/Humans/_Female/Resources/HUM_F_ARM_([a-z0-9_]+)\.GR2$') {continue}
        $part=$Matches[1]
        if ($part -notmatch $families -or $part -notmatch '_(Body|Pants|Skirt|Footwear)$' -or
            $part -match 'Lorroakan|Umberlee|Shadowheart|Shar_|_KEL|Scantily') {continue}
        try {
            $model=Read-ArmorModel $entry
            if (!$model.Meshes.Count) {throw 'No geometry'}
            [ArmorSkin]::Write($model,"$out/$part.skinbin",$rig)
            [EquipmentMesh]::Write($model,"$out/$part.meshbin")
            foreach($ext in 'skinbin','meshbin') {
                $sizes["$part.$ext"]=[IO.FileInfo]::new("$out/$part.$ext").Length
            }
            $parts[$part]=$part
        } catch { $warnings+="$part $($_.Exception.Message)" }
    }
    foreach($body in ($parts.Keys -like '*_Body' | Sort-Object)) {
        $style=$body -replace '_Body$',''
        $group=$style -replace '_[0-9]+$',''
        $list=@($body)
        foreach($suffix in 'Pants','Skirt','Footwear') {
            $options=@(($style+'_'+$suffix), ($group+'_'+$suffix))
            if ($suffix -eq 'Footwear') { $options+='HalfPlate_EndGame_Footwear' }
            foreach($pick in $options) {if($parts[$pick]) { $list+=$parts[$pick];break }}
        }
        $kind=switch -Regex ($style) {
            '^(Robe|Monk|Magic_Monk|Padded)' {'fabric';break}
            'Leather|Hide|Bandit|Adventurer' {'leather';break}
            default {'metal'}
        }
        $sets+=@{name=$style;parts=$list;kind=$kind}
    }
    if (!$sets.Count) {throw "No supported outfits. $($warnings[0])"}
    Save-Index @{id=$id;source=$zip.Name;sets=$sets;rig=$rig;sizes=$sizes;warnings=$warnings} $index
    Write-Host "Armor: $($sets.Count) outfits, $($parts.Count) parts, $($warnings.Count) skipped."
} finally {
    if ($package) { $package.Dispose() }
    if ([IO.File]::Exists($tmp)) { [IO.File]::Delete($tmp) }
}
