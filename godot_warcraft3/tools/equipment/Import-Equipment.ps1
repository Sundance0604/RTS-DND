#requires -Version 7.4
param(
    [string]$Inbox = "$PSScriptRoot/../../.local/warrior-inbox",
    [string]$Lib = 'D:\download\BG3ModManager_Latest\_Lib',
    [switch]$Force
)
$ErrorActionPreference = 'Stop'
$cache = "$PSScriptRoot/../../.local/motion/equipment"
[void][IO.Directory]::CreateDirectory($cache)
$writerSource = "$PSScriptRoot/../EquipmentMesh.cs.txt"
$skinWriter = "$PSScriptRoot/ArmorSkin.cs.txt"
$version = (Get-FileHash $PSCommandPath).Hash + (Get-FileHash $writerSource).Hash + (Get-FileHash $skinWriter).Hash
function Get-Key([string]$s) {
    [Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($s))).Substring(0,24)
}
function Initialize-Importer {
    if ('EquipmentMesh' -as [type]) {return}
    $env:PATH="$Lib;$env:PATH"
    [void][Reflection.Assembly]::LoadFrom("$Lib/LSLib.dll")
    Add-Type -TypeDefinition ([IO.File]::ReadAllText($writerSource)) -ReferencedAssemblies "$Lib/LSLib.dll","$Lib/OpenTK.Mathematics.dll","System.Collections","System.Runtime","System.IO" -CompilerOptions '/nowarn:1701,1702'
}
function Read-Content($entry) {
    $stream=$entry.CreateContentReader()
    $mem=[IO.MemoryStream]::new()
    try { $stream.CopyTo($mem); $mem.Position=0; return $mem }
    finally { $stream.Dispose() }
}
function Read-Banks($pak) {
    $textures=@{}; $materials=@{}; $visuals=@{}
    foreach($e in $pak.Files) {
        if ($e.Name -notmatch '/Content/.+\.lsf$') { continue }
        $stream=Read-Content $e
        try {
            $r=[LSLib.LS.ResourceUtils]::LoadResource($stream,[LSLib.LS.Enums.ResourceFormat]::LSF,[LSLib.LS.ResourceLoadParameters]::new())
            foreach($bank in $r.Regions.Values) {
                foreach($node in $bank.Children['Resource']) {
                    $attr=$node.Attributes
                    switch ($bank.Name) {
                        'TextureBank' { $textures[$attr['ID'].Value]=$attr['SourceFile'].Value }
                        'MaterialBank' {
                            $params=@{label=$attr['Name'].Value}
                            foreach($t in $node.Children['Texture2DParameters']) {
                                if (!$t.Attributes['Enabled'].Value) {continue}
                                $params[$t.Attributes['ParameterName'].Value]=$t.Attributes['ID'].Value
                            }
                            $materials[$attr['ID'].Value]=$params
                        }
                        'VisualBank' {
                            $source=$attr['SourceFile'].Value
                            if (!$source) {continue}
                            $objects=@(foreach($o in $node.Children['Objects']){
                                if (!$o.Attributes['LOD'].Value) { $o.Attributes['MaterialID'].Value }
                            })
                            $visuals[$source]+=@(@{name=$attr['Name'].Value;ids=$objects})
                        }
                    }
                }
            }
        } catch { $issues.Add($e.Name+' '+$_.Exception.Message) }
        finally { $stream.Dispose() }
    }
    return @{visuals=$visuals;materials=$materials;textures=$textures}
}
function Save-Texture($entry) {
    $key=(Get-Key ($packName+'|'+$entry.Name))+'.dds'
    if (!$written.ContainsKey($key)) {
        $stream=$entry.CreateContentReader()
        try {
            $output=[IO.File]::Create("$out/$key")
            try { $stream.CopyTo($output) } finally { $output.Dispose() }
        } finally { $stream.Dispose() }
        $written[$key]=$true
    }
    return "$id/$key"
}
function Get-Maps($material,[string]$stem) {
    $maps=@{}
    foreach($pair in @(@('basecolor','bm'),@('normalmap','nm'),@('physicalmap','pm'),@('MSKColor','msk'))) {
        $tag=$pair[1]; $entry=$null
        if ($material -and $material[$pair[0]]) {
            $ref=$banks.textures[$material[$pair[0]]]
            if ($ref) { $entry=$files[$ref] }
        }
        if (!$entry) { $entry=$byName[$stem+"_$tag.dds"] }
        if ($entry) { $maps[$tag]=Save-Texture $entry }
    }
    return $maps
}
function Import-Myrmidon([string]$bodyType) {
    if (!('ArmorSkin' -as [type])) {
        Add-Type -TypeDefinition ([IO.File]::ReadAllText($skinWriter)) -ReferencedAssemblies "$Lib/LSLib.dll","$Lib/OpenTK.Mathematics.dll","System.Collections","System.Runtime","System.IO" -CompilerOptions '/nowarn:1701,1702'
    }
    foreach ($element in 'AIR','FIRE','WATER') {
        foreach ($slot in 'outfit','head') {
            try {
                $pieces=if ($slot -eq 'head') { 'HELMET' } else { 'BODY','GLOVES','BOOTS' }
                $combined=$null
                $surfaces=@()
                foreach ($piece in $pieces) {
                    $stem=$bodyType+"_GR2_"+$element+"_MYR_"+$piece
                    # HUM_M water A has no weighted vertices. B is the skinned variant.
                    if ($element -eq 'WATER' -and $piece -eq 'BODY') { $stem+=if ($bodyType -eq 'HUM_M') {'_B'} else {'_A'} }
                    $entry=$files.Values | Where-Object Name -like "*/$stem.GR2" | Select-Object -First 1
                    if (!$entry) {throw "Missing $stem"}
                    $visual=$banks.visuals[$entry.Name][0]
                    $material=$banks.materials[$visual.ids[0]]
                    if ($material.label -notlike "bububull_MYRMIDON_$element*") {throw "Unexpected material on $stem"}
                    $maps=Get-Maps $material $stem
                    if (!$maps.bm -or !$maps.nm -or !$maps.pm) {throw "Incomplete maps on $stem"}
                    $stream=Read-Content $entry
                    try {
                        $model=[LSLib.Granny.Model.Root]::new()
                        [LSLib.Granny.GR2.GR2Reader]::new($stream).Read($model)
                    } finally { $stream.Dispose() }
                    # Surface zero is the locally textured high-detail shell. Remaining
                    # surfaces reference external clothes/hair or repeat another LOD.
                    $shell=$model.Meshes[0]
                    if ($shell.Name -notlike "MYRMIDON_$element*") {throw "Unexpected shell on $stem"}
                    if (!$combined) {
                        $combined=$model
                        $combined.Meshes.Clear()
                    }
                    $combined.Meshes.Add($shell)
                    $surfaces+=$maps
                }
                $key=Get-Key ($packName+'|'+$bodyType+'|'+$element+'|'+$slot)
                [EquipmentMesh]::Write($combined,"$out/$key.meshbin")
                $row=[ordered]@{name="Myrmidon_$element";slot=$slot;mesh="$id/$key.meshbin";maps=$surfaces;body=$bodyType}
                if ($slot -eq 'outfit') {
                    $row.rig=[string[]]$combined.Skeletons[0].Bones.Name
                    [ArmorSkin]::Write($combined,"$out/$key.skinbin",$row.rig)
                    $row.skin="$id/$key.skinbin"
                }
                $items.Add($row)
            } catch { $issues.Add("$element $slot "+$_.Exception.Message) }
        }
    }
}
function Import-Package($pak) {
    $banks=Read-Banks $pak
    $files=@{}; $byName=@{}
    foreach($e in $pak.Files) {
        $files[$e.Name]=$e
        if($e.Name -match '\.dds$' -and $e.Name -notmatch '/GUI/') { $byName[[IO.Path]::GetFileName($e.Name)]=$e }
    }
    if ($byName.ContainsKey('bububull_MYRMIDON_Air_BM.DDS')) {
        Import-Myrmidon HUM_F
        Import-Myrmidon HUM_M
        return
    }
    foreach($e in $pak.Files) {
        if ($e.Name -notmatch '\.gr2$' -or $files.ContainsKey("Generated/"+$e.Name)) {continue}
        $stem=[IO.Path]::GetFileNameWithoutExtension($e.Name)
        if ($stem -match '^HUM_F_ARM_' -and $stem -notmatch 'helm|headwear|hat|mask') {continue}
        if ($stem -match '^[A-Z]{3}_(F|M|FS|MS)_' -and $stem -notmatch '^HUM_F_') {continue}
        if ($stem -match '^LOOT_|Show_Hair|Nobushi_Hair|_ORN(_|$)') {continue}
        $slot=switch -Regex ($stem+' '+$packName) {
            'shield|buckler' {'shield';break}
            'helmet|helm|headwear|_hat_|_mask_' {'head';break}
            'wand|staff' {'wand';break}
            'axe' {'axe';break}
            'dagger|shortsword' {'dagger';break}
            'blade|sword|scimitar|rapier|wpn_' {'blade';break}
        }
        if (!$slot) {continue}
        try {
            $mem=Read-Content $e
            try {
                $model=[LSLib.Granny.Model.Root]::new()
                [LSLib.Granny.GR2.GR2Reader]::new($mem).Read($model)
            } finally { $mem.Dispose() }
            if (!$model.Meshes.Count) {throw 'No meshes'}
            $mesh=(Get-Key ($packName+'|'+$e.Name))+'.meshbin'
            [EquipmentMesh]::Write($model,"$out/$mesh")
            $looks=$banks.visuals[$e.Name]
            if (!$looks) { $looks=@(@{name=$stem;ids=@()}) }
            $seen=@{}
            foreach($look in $looks) {
                $label=$look.name
                $surfaces=@(for($j=0;$j -lt $model.Meshes.Count;$j++) {
                    $material=$null
                    if ($j -lt $look.ids.Count -and $look.ids[$j]) { $material=$banks.materials[$look.ids[$j]] }
                    if ($j -eq 0 -and $material.label -match '_(Gold|Silver)$') { $label+='_'+$Matches[1] }
                    Get-Maps $material ($stem -replace '_NV','' -replace 'Shortsword','Daggers')
                })
                $signature=ConvertTo-Json -InputObject $surfaces -Compress -Depth 5
                if ($seen[$signature]) {continue}
                $seen[$signature]=$true
                if (!$surfaces[0].bm -and !$surfaces[0].msk) { $label+='_Plain' }
                $items.Add([ordered]@{slot=$slot;name=$label;mesh="$id/$mesh";maps=$surfaces})
            }
        } catch { $issues.Add($stem+' '+$_.Exception.Message) }
    }
}
# Read only PAK entries. Never extract archive paths or launch any mod executables.
function Import-Archive($file) {
    if ($file.Extension -eq '.pak') { $names=@('direct') }
    else {
        $names=@(& tar.exe -tf $file.FullName | Where-Object {$_ -match '^[\w ./()+-]+\.pak$'})
        if ($LASTEXITCODE -ne 0 -or !$names.Count) {throw 'Cannot find readable PAK entries'}
    }
    foreach($packName in $names) {
        $path=$file.FullName
        $temp="$out/$([guid]::NewGuid()).pak"
        try {
            if ($packName -ne 'direct') {
                $path=$temp
                $proc=[Diagnostics.Process]::new()
                $proc.StartInfo.FileName='tar.exe'
                $proc.StartInfo.UseShellExecute=$false
                $proc.StartInfo.RedirectStandardOutput=$true
                foreach($a in '-xOf',$file.FullName,'--',$packName){$proc.StartInfo.ArgumentList.Add($a)}
                [void]$proc.Start()
                $fs=[IO.File]::Create($path)
                try { $proc.StandardOutput.BaseStream.CopyTo($fs) } finally { $fs.Dispose() }
                $proc.WaitForExit()
                if($proc.ExitCode){throw 'PAK extraction failed'}
                $proc.Dispose()
            }
            $pak=[LSLib.LS.PackageReader]::new().Read($path,$false)
            try { Import-Package $pak } finally { $pak.Dispose() }
        } finally { if ([IO.File]::Exists($temp)) { [IO.File]::Delete($temp) } }
    }
}
function Save-Index($data,$path) {
    $json=ConvertTo-Json -Depth 9 -InputObject $data -Compress
    $tmp=$path+'.'+[guid]::NewGuid()
    [IO.File]::WriteAllText($tmp,$json)
    [IO.File]::Move($tmp,$path,$true)
}
$all=@(); $hits=0; $failed=0; $built=0
$roots=@('Weapons','Armor','Helmets','Shields') | ForEach-Object {if (Test-Path -LiteralPath "$Inbox/$_") {"$Inbox/$_"}}
if (!$roots) {throw "Equipment inbox missing: $Inbox"}
$archives=@(Get-ChildItem -LiteralPath $roots -Recurse -File | Where-Object {
    $_.Extension -match '^\.(rar|zip|pak|7z)$' -and $_.Name -notmatch '^Sindae Texture Pak-'
} | Sort-Object FullName)
foreach($file in $archives) {
    $id=Get-Key ($version+'|'+$file.FullName+'|'+$file.Length+'|'+$file.LastWriteTimeUtc.Ticks)
    $out="$cache/$id"
    $index="$out/index.json"
    try {
        $record=$null
        if (!$Force -and (Test-Path -LiteralPath $index)) {
            $record=Get-Content -LiteralPath $index -Raw | ConvertFrom-Json -AsHashtable
            foreach($key in $record.files.Keys) {
                $check=[IO.FileInfo]::new("$out/$key")
                if(!$check.Exists -or $check.Length -ne $record.files[$key]) { $record=$null;break }
            }
        }
        if ($null -eq $record) {
            Initialize-Importer
            [void][IO.Directory]::CreateDirectory($out)
            $items=[Collections.Generic.List[object]]::new()
            $issues=[Collections.Generic.List[string]]::new()
            $written=@{}
            Import-Archive $file
            if (!$items.Count -and !$issues.Count) { Write-Host "Skipped package without supported equipment for this body type." }
            $sizes=@{}
            foreach($asset in (Get-ChildItem -LiteralPath $out -File -Exclude index.json)) { $sizes[$asset.Name]=$asset.Length }
            $record=@{source=$file.Name;items=$items;issues=$issues;files=$sizes}
            Save-Index $record $index
            $built++
        } else { $hits++ }
        $all+=@($record.items)
        if ($record.issues.Count) { Write-Warning "$($record.issues.Count) import warnings in $index" }
        Write-Host "$($record.items.Count)  $($file.Name)"
    } catch {
        $failed++
        Write-Warning "$($file.Name) $($_.Exception.Message) $($_.ScriptStackTrace)"
    }
}
if (!$failed -or $all.Count) { Save-Index $all "$cache/catalog.json" }
Write-Host "Equipment: $($all.Count) choices, $built rebuilt, $hits cached, $failed failed."
if ($failed) {throw 'Some packs failed. See warnings above.'}
