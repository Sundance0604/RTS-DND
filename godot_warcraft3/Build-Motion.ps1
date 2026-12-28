# Local-only asset build. No mod meshes, skins or baked rigs are versioned.
param(
    [string]$Zip = "D:\game\Baldur's Gate 3\BCBPak-2351-3-16a-1777497532.zip",
    [string]$Lib = "D:\download\BG3ModManager_Latest\_Lib",
    [string]$Engine = "D:\software\godot\Godot_v4.7.2-stable_mono_win64\Godot_v4.7.2-stable_mono_win64_console.exe",
    [string]$TextureZip = "D:\game\Baldur's Gate 3\Sindae Texture Pak-9716-1-15-1777494737.zip"
)
$ErrorActionPreference = 'Stop'
$cache = Join-Path $PSScriptRoot '.local\motion'
[void][IO.Directory]::CreateDirectory($cache)
$env:PATH = "$Lib;$env:PATH"
[void][Reflection.Assembly]::LoadFrom((Join-Path $Lib 'LSLib.dll'))

function Copy-MotionTextures {
    $tempPak = Join-Path $cache ([guid]::NewGuid().ToString('N')+'.pak')
    $archive = [IO.Compression.ZipFile]::OpenRead($TextureZip)
    $outDir = Join-Path $cache 'ElfPally'
    [void][IO.Directory]::CreateDirectory($outDir)
    try {
        $entry = $archive.GetEntry('SindaeTexturePak.pak')
        if (!$entry) { throw 'Missing SindaeTexturePak.pak' }
        [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$tempPak)
        $textures = [LSLib.LS.PackageReader]::new().Read($tempPak,$false)
        foreach ($group in 'ElfPally','ElfPallyArms','ElfPallyLegs') {
            foreach ($suffix in 'BM','NM','PM','MSK') {
                $name = $group+'_'+$suffix+'.dds'
                $match = @($textures.Files | Where-Object Name -like "*/Imported/$name")
                if ($match.Count -ne 1) { throw "Missing or ambiguous $name" }
                $stream = $match[0].CreateContentReader()
                try {
                    $output = [IO.File]::Create((Join-Path $outDir $name))
                    try { $stream.CopyTo($output) } finally { $output.Dispose() }
                } finally { $stream.Dispose() }
            }
        }
    } finally {
        if ($textures) { $textures.Dispose() }
        $archive.Dispose()
        if ([IO.File]::Exists($tempPak)) { [IO.File]::Delete($tempPak) }
    }
}

function Read-MotionModel([string]$key) {
    $entry = @($pak.Files | Where-Object Name -like "*/$key.GR2")
    if ($entry.Count -gt 1) {
        $entry = @($entry | Where-Object Name -like '*/Humans/_Female/Resources/*')
    }
    if ($entry.Count -ne 1) { throw "Expected one $key mesh" }
    $mem = [IO.MemoryStream]::new()
    $source = $entry[0].CreateContentReader()
    try {
        $source.CopyTo($mem)
        $mem.Position = 0
        $reader = [LSLib.Granny.GR2.GR2Reader]::new($mem)
        $model = [LSLib.Granny.Model.Root]::new()
        $reader.Read($model)
        return $model
    } finally {
        $source.Dispose()
        $mem.Dispose()
    }
}

function Write-MotionString([string]$value) {
    $data = [Text.Encoding]::UTF8.GetBytes($value)
    $writer.Write($data.Length)
    $writer.Write($data)
}

function Write-MotionBuffer([Array]$values) {
    $buf = [byte[]]::new([Buffer]::ByteLength($values))
    [Buffer]::BlockCopy($values,0,$buf,0,$buf.Length)
    $writer.Write($buf)
}

function Write-MotionPart($mesh, [string]$part) {
    Write-MotionString $part
    $binding = @($mesh.BoneBindings | ForEach-Object {
        if (!$indices.ContainsKey($_.BoneName)) { throw "Unknown joint $($_.BoneName)" }
        $indices[$_.BoneName]
    })
    $verts = $mesh.PrimaryVertexData.Vertices
    $count = $verts.Count
    $pos = [float[]]::new(3*$count)
    $norm = [float[]]::new(3*$count)
    $uv = [float[]]::new(2*$count)
    $color = [float[]]::new(4*$count)
    $tangent = [float[]]::new(4*$count)
    $bone = [int[]]::new(4*$count)
    $weight = [float[]]::new(4*$count)
    $writer.Write([int]$count)
    for ($i=0; $i -lt $count; $i++) {
        $v = $verts[$i]
        $pos[3*$i]=$v.Position.X
        $pos[3*$i+1]=$v.Position.Y
        $pos[3*$i+2]=$v.Position.Z
        $norm[3*$i]=$v.Normal.X
        $norm[3*$i+1]=$v.Normal.Y
        $norm[3*$i+2]=$v.Normal.Z
        $uv[2*$i]=$v.TextureCoordinates0.X
        $uv[2*$i+1]=$v.TextureCoordinates0.Y
        $color[4*$i]=$v.Color0.X
        $color[4*$i+1]=$v.Color0.Y
        $color[4*$i+2]=$v.Color0.Z
        $color[4*$i+3]=$v.Color0.W
        $tangent[4*$i]=$v.Tangent.X
        $tangent[4*$i+1]=$v.Tangent.Y
        $tangent[4*$i+2]=$v.Tangent.Z
        $cross = [OpenTK.Mathematics.Vector3]::Cross($v.Normal,$v.Tangent)
        $tangent[4*$i+3] = if ([OpenTK.Mathematics.Vector3]::Dot($cross,$v.Binormal) -lt 0) { -1 } else { 1 }
        $total=0
        for ($k=0; $k -lt 4; $k++) {
            $w = $v.BoneWeights[$k]
            if ($w -gt 0) {
                $bone[4*$i+$k] = $binding[$v.BoneIndices[$k]]
                $weight[4*$i+$k] = $w
                $total += $w
            }
        }
        if ($total -eq 0) {throw "Missing weights $part $i"}
        for ($k=0; $k -lt 4; $k++) { $weight[4*$i+$k] /= $total }
    }
    Write-MotionBuffer $pos
    Write-MotionBuffer $norm
    Write-MotionBuffer $uv
    Write-MotionBuffer $color
    Write-MotionBuffer $tangent
    Write-MotionBuffer $bone
    Write-MotionBuffer $weight
    $tri = $mesh.PrimaryTopology.Indices16
    if (!$tri.Count) { $tri=$mesh.PrimaryTopology.Indices }
    $writer.Write([int]$tri.Count)
    Write-MotionBuffer ([int[]]$tri)
    Write-Output "$part   $count vertices"
}

Copy-MotionTextures
$staging = Join-Path $cache ([guid]::NewGuid().ToString('N')+'.pak')
$archive = [IO.Compression.ZipFile]::OpenRead($Zip)
try {
    $entry = $archive.GetEntry('BCBPak.pak')
    if (!$entry) { throw "BCBPak.pak missing in ZIP" }
    [IO.Compression.ZipFileExtensions]::ExtractToFile($entry,$staging)
    $pak = [LSLib.LS.PackageReader]::new().Read($staging,$false)
    $body = Read-MotionModel 'HUM_F_NKD_Body_A'
    $bones = $body.Skeletons[0].Bones
    if ($bones.Count -ne 82) { throw "Unexpected body rig" }
    $parts = [ordered]@{liner=$body.Meshes[0]}
    $requests = @(
        @('ARM_ElfPally_BCB_KEL','^model_4$','ElfPally'),
        @('ARM_ElfPally_ArmsLegs_BCB_KEL','^model_5$','ElfPallyArms'),
        @('ARM_ElfPally_ArmsLegs_BCB_KEL','^model_6$','ElfPallyLegs'),
        @('CLT_BattleNunHood_KEL','Shar_Hood_B_Mesh$','hood')
    )
    foreach ($spec in $requests) {
        $model = Read-MotionModel ("HUM_F_"+$spec[0])
        $meshes = @($model.Meshes | Where-Object Name -match $spec[1])
        if ($meshes.Count -ne 1) {throw "Mesh not found or ambiguous: $spec"}
        $parts[$spec[2]]=$meshes[0]
    }
    $writer = [IO.BinaryWriter]::new([IO.File]::Create((Join-Path $cache 'elfpally.bin')))
    $indices = @{}
    $writer.Write([int]$bones.Count)
    foreach ($b in $bones) {
        $indices[$b.Name]=$indices.Count
        Write-MotionString $b.Name
        $writer.Write([int]$b.ParentIndex)
        Write-MotionBuffer ([float[]]$b.InverseWorldTransform)
    }
    $writer.Write([int]$parts.Count)
    foreach ($name in $parts.Keys) { Write-MotionPart $parts[$name] $name }
} finally {
    if ($writer) {$writer.Dispose()}
    if ($pak) {$pak.Dispose()}
    $archive.Dispose()
    if ([IO.File]::Exists($staging)) { [IO.File]::Delete($staging) }
}
& $Engine --headless --path "$PSScriptRoot\apps\game" --script res://motion/bake.gd
if ($LASTEXITCODE -ne 0) { throw 'Animation bake failed' }
