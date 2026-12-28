#requires -Version 7.4
param(
    [string]$Inbox="$PSScriptRoot/.local/warrior-inbox",
    [string]$Cache="$PSScriptRoot/.local/motion",
    [string]$Lib='D:\download\BG3ModManager_Latest\_Lib',
    [switch]$Force
)
$ErrorActionPreference='Stop'
. "$PSScriptRoot/tools/VirtualMaterials.ps1"
$armor=Get-Content "$Cache/armor/outfits.json" -Raw |ConvertFrom-Json -AsHashtable
if (!$armor.sets.Count) {return}
$root="$Cache/materials"
$catalog="$root/catalog.json"
$inputs="$Inbox/Textures"
$loose=@(Get-ChildItem -LiteralPath $inputs -File -Recurse -ErrorAction SilentlyContinue |
    Where-Object Extension -in '.dds','.gtp','.gts','.json' | Sort-Object FullName)
$pack=Get-ChildItem -LiteralPath "$Inbox/Armor" -File -Filter 'Sindae Texture Pak*.zip' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
function Get-ResourceKey([string]$Text) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($Text))).Substring(0,24)
}
$baker="$PSScriptRoot/tools/ArmorDetail.cs.txt"
$rev=(Get-FileHash -LiteralPath $PSCommandPath,"$PSScriptRoot/tools/VirtualMaterials.ps1","$Cache/armor/outfits.json",$baker).Hash -join ''
$inputStamps=foreach ($f in ($loose+@($pack))) {if ($f) {"$($f.FullName)|$($f.Length)|$($f.LastWriteTimeUtc.Ticks)"}}
$id=Get-ResourceKey ($rev+'|'+($inputStamps -join '|'))
$out="$root/$id"
if (!$Force -and [IO.File]::Exists($catalog)) {
    $old=Get-Content -LiteralPath $catalog -Raw|ConvertFrom-Json -AsHashtable
    if ($old.id -eq $id -and !$old.errors.Count -and [IO.File]::Exists("$out/report.csv")) {
        $ok=$true
        foreach ($f in $old.sizes.Keys) {
            $info=[IO.FileInfo]::new("$out/$f")
            if (!$info.Exists -or $info.Length -ne $old.sizes[$f]) {$ok=$false;break}
        }
        if ($ok) {Write-Host "Materials: $($old.summary) (cached)";return}
    }
}
[void][IO.Directory]::CreateDirectory($out)
$env:PATH="$Lib;$env:PATH"
[void][Reflection.Assembly]::LoadFrom("$Lib/LSLib.dll")
$issues=[Collections.Generic.List[string]]::new()
$virtual=@{}; $dds=@{}; $opened=@(); $surfaces=@{}; $parts=@{}
$aliases=@{}
if (Test-Path -LiteralPath "$inputs/aliases.json") {
    $aliases=Get-Content -LiteralPath "$inputs/aliases.json" -Raw |ConvertFrom-Json -AsHashtable
}
function Add-Unique($Index,[string]$Key,$Value) {
    if ($Index.ContainsKey($Key)) {
        $Index[$Key]=$null
        $issues.Add("Ambiguous texture: $Key")
    } else {$Index[$Key]=$Value}
}
function Read-Surfaces([string]$Part) {
    $s=[IO.File]::OpenRead("$Cache/armor/$($armor.id)/$Part.skinbin")
    try {
        $r=[IO.BinaryReader]::new($s)
        $count=$r.ReadInt32()
        if ($count -lt 1 -or $count -gt 128) {throw "Invalid surfaces: $Part"}
        for($i=0;$i -lt $count;$i++) {
            $len=$r.ReadInt32()
            if ($len -lt 1 -or $len -gt 1024) {throw "Invalid label: $Part"}
            $stem=[Text.Encoding]::UTF8.GetString($r.ReadBytes($len)) -creplace '_Mesh$',''
            $n=$r.ReadInt32()
            if ($n -lt 3 -or $s.Position+$n*32L -gt $s.Length) {throw "Invalid skin: $Part"}
            $s.Position+=$n*32L
            $stem
        }
    } finally {$s.Dispose()}
}
function Get-Finish([string]$Stem,[string]$Default) {
    if ($Stem -notmatch '^HUM_F_ARM_') {return 'liner'}
    if ($Stem -match 'Decor|Buckle|Trim|Acces|Bracer|Gorget') {return 'trim'}
    if ($Stem -match 'PlateMail.+Pants|HalfPlate_EndGame_Footwear|HalfPlate_EndGame_Pants') {return 'metal'}
    if ($Stem -match 'PlateMail.+Sleeves') {return 'mail'}
    if ($Stem -match 'Belt|Footwear|Boot|Pants') {return 'leather'}
    if ($Stem -match 'Tabard|Skirt(?!_Plate)|Sleeve|Fur|Apron|WaistStrip|Collar') {return 'fabric'}
    if ($Stem -match 'Chain|RingMail') {return 'mail'}
    return $Default
}

# Each template uses a complete set of tileable detail maps. Only the
# shader's variant path tiles them, never an original armour UV layout.
function Import-DetailMaps {
    $result=@{}
    if (!$pack) {return $result}
    $wanted=@{Velvet_BM_KEL='velvet_bm';Velvet_NM_KEL='velvet_nm';Velvet_PM_KEL='velvet_pm'
        ClothFuzzy_BM_KEL='cloth_bm';ClothFuzzy_NM_KEL='cloth_nm';ClothFuzzy_PM_KEL='cloth_pm'
        UndertakerLeather_BM_KEL='hide_bm';SmoothVelvet_PM_KEL='smooth_pm'}
    $zip=[IO.Compression.ZipFile]::OpenRead($pack.FullName)
    $tmp=[IO.FileStream]::new("$out/$([guid]::NewGuid()).pak",'CreateNew','ReadWrite','Read',1048576,'DeleteOnClose')
    try {
        $inputStream=$zip.GetEntry('SindaeTexturePak.pak').Open()
        try {$inputStream.CopyTo($tmp)} finally {$inputStream.Dispose()}
        $tmp.Position=0
        $p=[LSLib.LS.PackageReader]::new().Read($tmp.Name,$tmp,$false)
        try {
            foreach($e in $p.Files) {
                $k=$wanted[[IO.Path]::GetFileNameWithoutExtension($e.Name)]
                if (!$k -or !$e.Name.EndsWith('.dds',[StringComparison]::OrdinalIgnoreCase)) {continue}
                $s=$e.CreateContentReader()
                try {
                    $dest=[IO.File]::Create("$out/$k.dds")
                    try {$s.CopyTo($dest)} finally {$dest.Dispose()}
                } finally {$s.Dispose()}
                if ((Get-DdsInfo "$out/$k.dds") -eq '2048x2048') {$result[$k]="$k.dds"}
            }
        } finally {$p.Dispose()}
    } finally {$tmp.Dispose();$zip.Dispose()}
    return $result
}
function Resolve-Surface([string]$Stem,[string]$Kind) {
    if ($Kind -eq 'liner') {return @{mode='liner';kind=$Kind}}
    $name=if ($aliases.ContainsKey($Stem)) {[string]$aliases[$Stem]} else {$Stem}
    $prefix=Get-ResourceKey $name
    $reason='no matching DDS triplet or virtual texture'
    if ($dds["${name}_bm"] -or $dds["${name}_nm"] -or $dds["${name}_pm"]) {
        try {
            $maps=@{}
            foreach ($channel in 'bm','nm','pm','msk') {
                $src=$dds["${name}_$channel"]
                if (!$src -and $channel -eq 'msk') {continue}
                if (!$src) {throw "Missing or ambiguous $channel"}
                [void](Get-DdsInfo $src)
                $maps[$channel]="${prefix}_$channel.dds"
                [IO.File]::Copy($src,"$out/$($maps[$channel])",$true)
            }
            return @{mode='dds';kind=$Kind;maps=$maps;resource=$name}
        } catch {$reason=$_.Exception.Message;$issues.Add("$Stem DDS: $reason")}
    }
    $v=$virtual[$name]
    if ($v) {
        try {
            $maps=Write-VirtualMaterial $v.set $v.entry $out $prefix
            return @{mode='virtual';kind=$Kind;maps=$maps;resource=$name}
        } catch {$reason=$_.Exception.Message;$issues.Add("$Stem GTS: $reason")}
    }
    $channels=switch ($Kind) {
        'fabric' {'velvet_bm','velvet_nm','velvet_pm'}
        'leather' {'hide_bm','cloth_nm','cloth_pm'}
        'mail' {'cloth_bm','cloth_nm','cloth_pm'}
        default {'velvet_bm','velvet_nm','smooth_pm'}
    }
    if ($AllowPreview -and @($channels|Where-Object {!$detail[$_]}).Count -eq 0) {
        return @{mode='preview';kind=$Kind;maps=@{bm=$detail[$channels[0]];nm=$detail[$channels[1]];pm=$detail[$channels[2]]};reason=$reason}
    }
    return @{mode='missing';kind=$Kind;reason=$reason}
}
$allowPreview=$true
if ([IO.File]::Exists("$inputs/settings.json")) {
    $options=Get-Content -LiteralPath "$inputs/settings.json" -Raw |ConvertFrom-Json -AsHashtable
    if ($options.ContainsKey('allowPreview')) {
        if ($options.allowPreview -isnot [bool]) {throw 'allowPreview must be true or false'}
        $allowPreview=$options.allowPreview
    }
}
$detail=@{}
try {
    if ($allowPreview) {try {$detail=Import-DetailMaps} catch {$issues.Add("Detail library: $($_.Exception.Message)")}}
    foreach ($f in $loose) {
        if ($f.Extension -eq '.dds') {Add-Unique $dds $f.BaseName $f.FullName}
        if ($f.Extension -ne '.gts') {continue}
        try {
            $set=Open-VirtualMaterialSet $f.FullName
            $opened+=$set
            foreach ($entry in $set.entries) {Add-Unique $virtual $entry.Name @{set=$set;entry=$entry}}
        } catch {$issues.Add("$($f.Name): $($_.Exception.Message)")}
    }
    $report=foreach ($row in $armor.sets) {
        $counts=@{dds=0;virtual=0;preview=0;liner=0;missing=0}
        foreach($part in $row.parts) {
            if (!$parts.ContainsKey($part)) {$parts[$part]=@(Read-Surfaces $part)}
            foreach ($stem in $parts[$part]) {
                if (!$surfaces.ContainsKey($stem)) {
                    $surfaces[$stem]=Resolve-Surface $stem (Get-Finish $stem $row.kind)
                }
                $record=$surfaces[$stem]
                $counts[$record.mode]++
            }
        }
        $mode=if ($counts.missing) {'blocked'} elseif ($counts.preview) {'preview'} else {'matched'}
        [pscustomobject]@{name=$row.name;mode=$mode;dds=$counts.dds;virtual=$counts.virtual;preview=$counts.preview;liner=$counts.liner;missing=$counts.missing}
    }
} finally {foreach ($item in $opened) {$item.tile.Dispose()}}
$report|Export-Csv -LiteralPath "$out/report.csv" -Encoding utf8BOM
if ($allowPreview -and $detail.Count) {
    if (!('ArmorDetail' -as [type])) {Add-Type -TypeDefinition ([IO.File]::ReadAllText($baker))}
    foreach ($part in $parts.Keys) {
        if ($parts[$part] | Where-Object {$surfaces[$_].mode -eq 'preview'}) {
            [ArmorDetail]::Bake("$Cache/armor/$($armor.id)/$part.meshbin","$out/$part.detail")
        }
    }
}
$sizes=@{}
foreach($f in Get-ChildItem -LiteralPath $out -File) {$sizes[$f.Name]=$f.Length}
$summary=(@('matched','preview','blocked')|ForEach-Object {$k=$_;"$(@($report|Where-Object mode -eq $k).Count) $k"}) -join ', '
$data=@{version=1;id=$id;armor=$armor.id;surfaces=$surfaces;summary=$summary;sizes=$sizes;errors=$issues.ToArray()}
$tmp="$catalog.$([guid]::NewGuid())"
[IO.File]::WriteAllText($tmp,($data|ConvertTo-Json -Depth 8 -Compress))
[IO.File]::Move($tmp,$catalog,$true)
foreach($issue in $issues) {Write-Warning $issue}
Write-Host "Materials: $summary"
