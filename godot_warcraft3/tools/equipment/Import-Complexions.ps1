# Optional face sets use the shared equipment mesh writer and cache helpers.
function Write-FaceMap([byte[]]$bytes,[string]$name,[int]$minSize) {
    if ($bytes.Length -lt 148 -or [BitConverter]::ToUInt32($bytes,0) -ne 0x20534444 -or
        [BitConverter]::ToUInt32($bytes,4) -ne 124) {throw "Invalid DDS: $name"}
    $h=[BitConverter]::ToUInt32($bytes,12)
    $w=[BitConverter]::ToUInt32($bytes,16)
    $format=[Text.Encoding]::ASCII.GetString($bytes,84,4)
    if ($format -notin 'DXT5','DX10' -or $h -lt $minSize -or $w -lt $minSize -or
        $bytes.Length -lt 128+$h*$w) {throw "Incomplete or small $name"}
    [IO.File]::WriteAllBytes("$out/$name.dds",$bytes)
    return "complexions/$id/$name.dds"
}

function Read-FemaleSkin($source) {
    # Only the standard female UV set matches the BCB/HUM_F mesh. Never mix TIF maps.
    $maps=@{}
    $archive=[IO.Compression.ZipFile]::OpenRead($source.FullName)
    try {
        foreach ($key in 'clea','hmvy','nm') {
            $entries=@($archive.Entries | Where-Object {
                $_.FullName -like "*/unique_tav/BODY/NORMIES/FEMALE/UNIQUE_F_NKD_BODY_A_$key.DDS"
            })
            if ($entries.Count -ne 1 -or $entries[0].Length -gt 32MB) {throw "Invalid body channel $key"}
            $s=$entries[0].Open()
            $mem=[IO.MemoryStream]::new()
            try {
                $s.CopyTo($mem)
                $maps[$key]=Write-FaceMap $mem.ToArray() "HUM_F-$key" 4096
            } finally { $mem.Dispose(); $s.Dispose() }
        }
    } finally { $archive.Dispose() }
    return $maps
}

function Read-Overlay($source,$kind) {
    $paths=@(& tar.exe -tf $source.FullName)
    if ($LASTEXITCODE) {throw "Cannot list $($source.Name)"}
    $maps=@{}
    $targets=if ($kind -eq 'f7') {
        @{clea='HEL_F_NKD_Head_G_CLEA';hmvy='HEL_F_NKD_Head_G_HMVY';nm='HEL_F_NKD_Head_G_NM'}
    } else {
        # The 2x2 atlas gives twice the resolution per motif of the 4x4 layout.
        @{scales='SKIN_Shared_DraconicBloodline_BMA';relief='SKIN_Shared_DraconicBloodline_Wrinklemap_MSKA'}
    }
    foreach ($key in $targets.Keys) {
        $entry=@($paths | Where-Object {[IO.Path]::GetFileName($_) -eq ($targets[$key]+'.dds')})
        if ($entry.Count -ne 1 -or $entry[0] -notmatch '^[\w ./()-]+$') {throw "Missing or ambiguous $key"}
        $p=[Diagnostics.Process]::new()
        $s=[IO.MemoryStream]::new()
        try {
            $p.StartInfo.FileName='tar.exe'
            $p.StartInfo.UseShellExecute=$false
            $p.StartInfo.RedirectStandardOutput=$true
            foreach($arg in '-xOf',$source.FullName,'--',$entry[0]){$p.StartInfo.ArgumentList.Add($arg)}
            [void]$p.Start()
            $p.StandardOutput.BaseStream.CopyTo($s)
            $p.WaitForExit()
            if($p.ExitCode){throw "Failed to extract $key"}
            $maps[$key]=Write-FaceMap $s.ToArray() $key $(if ($kind -eq 'f7'){2048}else{4096})
        } finally { $s.Dispose();$p.Dispose() }
    }
    return $maps
}

function Read-HeartHeads($pack) {
    if (!('ArmorSkin' -as [type])) {
        Add-Type -TypeDefinition ([IO.File]::ReadAllText($skinWriter)) -ReferencedAssemblies "$Lib/LSLib.dll","$Lib/OpenTK.Mathematics.dll","System.Collections","System.Runtime","System.IO" -CompilerOptions '/nowarn:1701,1702'
    }
    $files=@{}
    foreach ($entry in $pack.Files){$files[$entry.Name]=$entry}
    foreach ($entry in $pack.Files) {
        # Use only BT1 half-elf heads with their own complete skin channels.
        if ($entry.Name -notmatch '^(.+/HW_F_Head_([a-z]+))_HEL\.GR2$') {continue}
        $stem=$Matches[1]+'_'
        $label=$Matches[2]
        $keys='clea','hmvy','nm'
        if (@($keys | Where-Object { !$files[$stem+$_+'.dds'] }).Count) {continue}
        try {
            $mem=Read-Content $entry
            try {
                $model=[LSLib.Granny.Model.Root]::new()
                [LSLib.Granny.GR2.GR2Reader]::new($mem).Read($model)
            } finally { $mem.Dispose() }
            for ($i=$model.Meshes.Count-1;$i -ge 0;$i--) {
                if ($model.Meshes[$i].Name -match 'Tearline|Eyelashes|Eyeshadow|Scalp|_LOD\d') {$model.Meshes.RemoveAt($i)}
            }
            if ($model.Meshes.Count -ne 4 -or $model.Meshes[0].Name -notlike '*_HEL_Mesh' -or
                $model.Meshes[2].Name -notlike '*_Eyes_Mesh') {throw 'Unsupported head layout'}
            $bones=[string[]]$model.Skeletons[0].Bones.Name
            if ($bones -notcontains 'Head_M' -or $bones -notcontains 'Neck_M') {throw 'Missing head or neck weights'}
            $maps=@{}
            foreach ($key in $keys) {
                $mem=Read-Content $files[$stem+$key+'.dds']
                try { $maps[$key]=Write-FaceMap $mem.ToArray() "$label-$key" 2048 }
                finally { $mem.Dispose() }
            }
            [EquipmentMesh]::Write($model,"$out/$label.meshbin")
            [ArmorSkin]::Write($model,"$out/$label.skinbin",$bones)
            $prefix="complexions/$id/$label"
            @{name=$label;slot='head';face="$prefix.meshbin";skin="$prefix.skinbin";rig=$bones;channels=$maps;body='HUM_F';family='Hearts'}
        } catch {Write-Warning "$label $($_.Exception.Message)"}
    }
}

function Import-Complexions {
    $folder="$cache/complexions"
    [void][IO.Directory]::CreateDirectory($folder)
    $rev=(Get-FileHash "$PSScriptRoot/Import-Complexions.ps1").Hash+(Get-FileHash $writerSource).Hash+(Get-FileHash $skinWriter).Hash
    $sources=Get-ChildItem "$Inbox/Body" -File -ErrorAction SilentlyContinue | Sort-Object LastWriteTimeUtc -Descending
    $catalog=@{}
    $globs=@{hearts='HW_HeadEdits*5989*.zip';f7='HElf F7 skin edit*3095*.7z';dragon='Edited Draconic Face Scales*14041*.7z';abs='ABSolutely-18726*.zip'}
    $globs.female_body='UTav FEMALES SOFTER*18726*.zip'
    foreach ($kind in $globs.Keys) {
        $source=$sources | Where-Object Name -like $globs[$kind] | Select-Object -First 1
        if (!$source) {continue}
        $id=Get-Key ($rev+'|'+$source.FullName+'|'+$source.Length+'|'+$source.LastWriteTimeUtc.Ticks)
        $out="$folder/$id"
        $index="$out/index.json"
        try {
            $record=$null
            if (!$Force -and [IO.File]::Exists($index)) {
                $record=Get-Content -Raw -LiteralPath $index | ConvertFrom-Json -AsHashtable
                foreach ($key in $record.sizes.Keys) {
                    $info=[IO.FileInfo]::new("$out/$key")
                    if (!$info.Exists -or $info.Length -ne $record.sizes[$key]) { $record=$null;break }
                }
            }
            if (!$record) {
                [void][IO.Directory]::CreateDirectory($out)
                $record=@{source=$source.Name;sizes=@{}}
                if ($kind -eq 'female_body') {
                    $record.maps=Read-FemaleSkin $source
                } elseif ($kind -in 'dragon','f7') {
                    $record.maps=Read-Overlay $source $kind
                } else {
                    Initialize-Importer
                    $temp="$out/$([guid]::NewGuid()).pak"
                    $pack=$null
                    try {
                        $z=[IO.Compression.ZipFile]::OpenRead($source.FullName)
                        try {
                            $name=if ($kind -eq 'abs') {'ABSolutely.pak'} else {'HW_HeadEdits.pak'}
                            [IO.Compression.ZipFileExtensions]::ExtractToFile($z.GetEntry($name),$temp)
                        } finally { $z.Dispose() }
                        $pack=[LSLib.LS.PackageReader]::new().Read($temp,$false)
                        if ($kind -eq 'hearts') {
                            $record.faces=@(Read-HeartHeads $pack)
                            if (!$record.faces.Count) {throw 'No complete Hearts meshes and material sets'}
                        } else {
                            $record.skipped=if ($pack.Files.Name -match '\.(dds|gtp|gts)$') {'Unsupported body texture layout'} else {'Material references only, no body textures'}
                        }
                    } finally {
                        if ($pack) {$pack.Dispose()}
                        if ([IO.File]::Exists($temp)) {[IO.File]::Delete($temp)}
                    }
                }
                foreach ($asset in Get-ChildItem -LiteralPath $out -File -Exclude index.json) { $record.sizes[$asset.Name]=$asset.Length }
                Save-Index $record $index
            }
            if ($record.skipped) {Write-Host "$kind skipped: $($record.skipped)";continue}
            if ($record.faces) { $catalog.faces=$record.faces;Write-Host "Hearts: $($record.faces.Count) textured heads." }
            if ($record.maps) { $catalog[$kind]=$record.maps;Write-Host "$kind texture set ready." }
        } catch {Write-Warning "$kind $($_.Exception.Message) $($_.ScriptStackTrace)"}
    }
    Save-Index $catalog "$folder/catalog.json"
}
