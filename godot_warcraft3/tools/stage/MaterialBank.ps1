# Only read loose metadata handed to the project. No access to installed PAKs.
function Get-StageBank([string]$Source) {
    $bank=@{instances=@{}; textures=@{}; visuals=@{}; roots=@(); paths=@{}}
    $roots=@("$Source/effects","$Source/supplement",$Source,"$Source/mods/VFX_Library_SHV")
    foreach ($root in $roots) {
        if (!(Test-Path -LiteralPath $root -PathType Container)) {continue}
        $bank.roots+=$root
        # Preserve the original Public/Shared paths, including literal [PAK] folders.
        $public=Join-Path $root 'Public'
        if (!(Test-Path -LiteralPath $public)) {continue}
        foreach ($file in Get-ChildItem -LiteralPath $public -Recurse -File -Filter '*.lsf') {
            if ($file.FullName -notmatch '[\\/]Content[\\/]') {continue}
            try {
                $record=Read-StageRecord $file.FullName
                foreach ($region in @('TextureBank','MaterialBank','VisualBank')) {
                    $group=$record.Regions[$region]
                    if (!$group) {continue}
                    foreach ($node in $group.Children['Resource']) {
                        $a=$node.Attributes
                        $id=[string]$a['ID'].Value
                        if (!$id) {continue}
                        if ($region -eq 'TextureBank') {
                            $bank.textures[$id]=[string]$a['SourceFile'].Value
                        } elseif ($region -eq 'VisualBank') {
                            $defaultIds=@(foreach ($surface in $node.Children['Objects']) {
                                if ($surface.Attributes['LOD'].Value -eq 0 -and $surface.Attributes['MaterialID'].Value) {
                                    [string]$surface.Attributes['MaterialID'].Value
                                }
                            })
                            $bank.visuals[$id]=@($defaultIds|Sort-Object -Unique)
                        } else {
                            $bank.instances[$id]=$node
                            $bank.paths[$id]=[IO.Path]::GetRelativePath($root,$file.FullName).Replace('\','/')
                        }
                    }
                }
            } catch { $issues.Add("bank $($file.Name): $($_.Exception.Message)") }
        }
    }
    return $bank
}
function Find-StageAsset($Bank,[string]$Relative,[string]$Ext) {
    $relative=$Relative.Replace('\','/')
    if ($relative -notmatch '^(Generated/)?Public/' -or $relative.Contains('..') -or
        $relative.Contains(':') -or [IO.Path]::GetExtension($relative) -ne $Ext) {return ''}
    foreach ($root in $Bank.roots) {
        $path=Join-Path $root $relative
        if ([IO.File]::Exists($path)) {return [IO.Path]::GetFullPath($path).Replace('\','/')}
    }
    return ''
}
function Resolve-StageMaterial($Bank,[string]$Id,$Definition) {
    $node=$Bank.instances[$Id]
    $name=$Definition.name
    $sourcePath=$Definition.path
    if ($node) {
        $name=[string]$node.Attributes['Name'].Value
        $sourcePath=[string]$node.Attributes['SourceFile'].Value
    }
    $shader=Find-StageAsset $Bank $sourcePath '.lsf'
    $result=@{name=$name; instance=[bool]$node; shader=[bool]$shader; template=$sourcePath
        bank=$Bank.paths[$Id]; values=@{}; maps=@{}; unresolved=@(); virtual=@{}}
    if (!$node) {return $result}
    $layers=@()
    if ($shader) {
        try {
            $base=(Read-StageRecord $shader).Regions['Material']
            if ($base) {$layers+=$base} else {$result.shader=$false}
        } catch { $result.shader=$false; $issues.Add("material $Id $($_.Exception.Message)") }
    }
    $layers+=$node
    foreach ($layer in $layers) {
        foreach ($kind in @('Texture2DParameters','VirtualTextureParameters','ScalarParameters','VectorParameters','Vector2Parameters','Vector3Parameters')) {
            foreach ($entry in $layer.Children[$kind]) {
                $a=$entry.Attributes
                if ($layer -eq $node -and $a['Enabled'] -and !$a['Enabled'].Value) {continue}
                $key=[string]$a['ParameterName'].Value
                if (!$key) {continue}
                if ($kind -eq 'Texture2DParameters') {
                    $ref=[string]$a['ID'].Value
                    $relative=[string]$Bank.textures[$ref]
                    $result.maps[$key]=@{id=$ref; src=$relative; path=(Find-StageAsset $Bank $relative '.dds')}
                } elseif ($kind -eq 'VirtualTextureParameters') {
                    if ($a['Enabled'].Value) {$result.virtual[$key]=[string]$a['ID'].Value}
                } elseif ($a['Value']) {
                    $result.values[$key]=$a['Value'].Value
                }
            }
        }
    }
    foreach ($binding in $result.maps.Values) {
        if (!$binding.path) { $result.unresolved+=$binding.id }
    }
    return $result
}
