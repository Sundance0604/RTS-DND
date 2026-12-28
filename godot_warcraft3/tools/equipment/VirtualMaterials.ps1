# Virtual-texture adapter for local, user-supplied tilesets. Reading the
# FourCC directory is cheap. Page data is touched only for requested names.
function Get-DdsInfo([string]$Path) {
    $s=[IO.File]::OpenRead($Path)
    try {
        $r=[IO.BinaryReader]::new($s)
        if ($s.Length -lt 128 -or $r.ReadUInt32() -ne 0x20534444 -or $r.ReadUInt32() -ne 124) {throw "Invalid DDS header: $Path"}
        $s.Position=12
        $h=$r.ReadUInt32(); $w=$r.ReadUInt32()
        if ([Math]::Min($w,$h) -lt 1024 -or [Math]::Max($w,$h) -gt 16384) {throw "Unsupported resolution ${w}x$h"}
        $s.Position=84
        $fourcc=[Text.Encoding]::ASCII.GetString($r.ReadBytes(4))
        $start=128; $bytes=16
        switch ($fourcc) {
            'DXT1' { $bytes=8 }
            'DXT3' {}
            'DXT5' {}
            'ATI2' {}
            'BC5U' {}
            'DX10' {
                $s.Position=128; $fmt=$r.ReadUInt32(); $start=148
                if ($fmt -in 71,72) {$bytes=8}
                elseif ($fmt -notin 74,75,77,78,83,98,99) {throw "Unsupported DDS DXGI $fmt"}
            }
            default {
                $s.Position=80
                if (!($r.ReadUInt32() -band 64)) {throw "Unsupported DDS $fourcc"}
                $s.Position=88; $bits=$r.ReadUInt32()
                if ($bits -notin 24,32) {throw "Unsupported RGB $bits"}
                $bytes=0
            }
        }
        $size=if ($bytes) {[math]::Ceiling($w/4)*[math]::Ceiling($h/4)*$bytes} else {$w*$h*$bits/8}
        if ($s.Length -lt $start+$size) {throw "Truncated DDS: $Path"}
        return "${w}x$h"
    } finally {$s.Dispose()}
}

function Get-VirtualLayerOrder($TileSet) {
    $layers=@{}
    for ($i=0;$i -lt $TileSet.TileSetLayers.Count;$i++) {
        $kind=switch -Regex ([string]$TileSet.TileSetLayers[$i].DataType) {
            '_SRGB$' {'bm'; break}
            '_TANGENT$' {'nm'; break}
            '_LINEAR$' {'pm'; break}
            default {continue}
        }
        if (!$kind) {continue}
        if ($layers.ContainsKey($kind)) {throw "Ambiguous virtual texture layer: $kind"}
        $layers[$kind]=$i
    }
    if ($layers.Count -ne 3) {throw 'Expected sRGB, tangent normal and linear physical layers'}
    return $layers
}

function Open-VirtualMaterialSet([string]$Path) {
    $tile=[LSLib.VirtualTextures.VirtualTileSet]::new($Path)
    try {
        foreach ($page in $tile.PageFileInfos) {
            if ($page.FileName -notmatch '^[^/\\:]+\.gtp$') {throw "Invalid GTP name: $($page.FileName)"}
        }
        return @{tile=$tile;layers=Get-VirtualLayerOrder $tile;entries=$tile.FourCCMetadata.ExtractTextureMetadata()}
    } catch {$tile.Dispose();throw}
}

function Write-VirtualMaterial($Set,$Entry,[string]$Folder,[string]$Prefix) {
    if ([Math]::Min($Entry.Width,$Entry.Height) -lt 1024 -or [Math]::Max($Entry.Width,$Entry.Height) -gt 16384) {
        throw "Unsupported virtual texture size: $($Entry.Width)x$($Entry.Height)"
    }
    $maps=@{}
    $pages=@{}
    try {
        # Check only the top-level tiles this entry actually references.
        # A missing unrelated page should not invalidate the whole atlas.
        $header=$Set.tile.Header
        $tw=$header.TileWidth-2*$header.TileBorder
        $th=$header.TileHeight-2*$header.TileBorder
        if ($tw -le 0 -or $th -le 0) {throw 'Invalid tile dimensions'}
        $info=[LSLib.VirtualTextures.GTSFlatTileInfo]::new()
        foreach ($layer in $Set.layers.Values) {
            for ($y=[Math]::Floor($Entry.Y/$th);$y -lt ($Entry.Y+$Entry.Height)/$th;$y++) {
                for ($x=[Math]::Floor($Entry.X/$tw);$x -lt ($Entry.X+$Entry.Width)/$tw;$x++) {
                    if (!$Set.tile.GetTileInfo(0,$layer,$x,$y,[ref]$info)) {throw "Missing tile $layer/$x/$y"}
                    $idx=[int]$info.PageFileIndex
                    if ($pages.ContainsKey($idx)) {continue}
                    $file=$Set.tile.PageFileInfos[$idx].FileName
                    if (!$file -or ![IO.File]::Exists([IO.Path]::Combine($Set.tile.PagePath,$file))) {throw "Missing GTP: $file"}
                    $pages[$idx]=$Set.tile.GetOrLoadPageFile($idx)
                }
            }
        }
        foreach ($k in 'bm','nm','pm') {
            $im=$Set.tile.ExtractTexture(0,[int]$Set.layers[$k],$Entry)
            if (!$im -or $im.Width -ne $Entry.Width -or $im.Height -ne $Entry.Height) {throw "Incomplete layer $k"}
            $name="${Prefix}_$k.dds"
            $im.SaveDDS("$Folder/$name")
            # LSLib writes a nonzero linear size without DDSD_LINEARSIZE.
            # Godot rejects that combination even when the blocks are valid.
            $s=[IO.File]::Open("$Folder/$name",'Open','ReadWrite','None')
            try {
                $r=[IO.BinaryReader]::new($s)
                $s.Position=8
                $flags=$r.ReadUInt32()
                $s.Position=8
                $s.Write([BitConverter]::GetBytes([uint32]($flags -bor 0x80000)),0,4)
            } finally {$s.Dispose()}
            [void](Get-DdsInfo "$Folder/$name")
            $maps[$k]=$name
        }
        return $maps
    } finally {
        # This LSLib version clears its dictionary without closing the streams.
        foreach ($page in $pages.Values) {$page.Dispose()}
        $Set.tile.ReleasePageFiles()
    }
}
