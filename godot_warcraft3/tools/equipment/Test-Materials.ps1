#requires -Version 7.4
# Build a synthetic fixture in a private directory, never using installed game assets.
param([string]$Lib='D:\download\BG3ModManager_Latest\_Lib',[string]$Godot)
$ErrorActionPreference='Stop'
$env:Path="$Lib;$env:Path"
[void][Reflection.Assembly]::LoadFrom("$Lib/LSLib.dll")
. "$PSScriptRoot/VirtualMaterials.ps1"
$work="$PSScriptRoot/../../.local/motion/test-materials/$([guid]::NewGuid())"
$textures="$work/Textures"
[void][IO.Directory]::CreateDirectory($textures)
[void][IO.Directory]::CreateDirectory("$work/armor/ABC")
$cfg=[LSLib.VirtualTextures.TileSetConfiguration]::new()
$cfg.Layers=[Collections.Generic.List[LSLib.VirtualTextures.BuildLayer]]::new()
$cfg.GTSName='Synthetic'
$cfg.Compression=[LSLib.VirtualTextures.TileCompressionPreference]::LZ4
$paths=[Collections.Generic.List[string]]::new()
$expected=@{}
foreach ($type in 'R8G8B8A8_LINEAR','X8Y8Z0_TANGENT','R8G8B8A8_SRGB') {
    $layer=[LSLib.VirtualTextures.BuildLayer]::new()
    $layer.Name=$type
    $layer.DataType=[LSLib.VirtualTextures.GTSDataType]$type
    $cfg.Layers.Add($layer)
    $im=[LSLib.VirtualTextures.BC5Image]::new(1024,1024)
    [Random]::new($paths.Count+43).NextBytes($im.Data)
    $channel=@('pm','nm','bm')[$paths.Count]
    $expected[$channel]=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData($im.Data))
    $path="$work/$channel.dds"
    $im.SaveDDS($path)
    # Input to the tile builder needs a mip chain. Lower levels use zero blocks.
    $bytes=[IO.File]::ReadAllBytes($path)
    [BitConverter]::GetBytes([int]11).CopyTo($bytes,28)
    [BitConverter]::GetBytes([int]0xA1007).CopyTo($bytes,8)
    [BitConverter]::GetBytes([int]0x401008).CopyTo($bytes,108)
    [Array]::Resize([ref]$bytes,1398256)
    [IO.File]::WriteAllBytes($path,$bytes)
    $paths.Add($path)
}
$builder=[LSLib.VirtualTextures.TileSetBuilder]::new($cfg)
$builder.AddTexture('SampleTile',$paths)
$builder.Build($textures)
$stem='HUM_F_ARM_Test_Body'
@{$stem='SampleTile'} | ConvertTo-Json | Set-Content "$textures/aliases.json"
@{id='ABC';sets=@(@{name='Test';kind='metal';parts=@('Test_Body')})} |
    ConvertTo-Json -Depth 6 | Set-Content "$work/armor/outfits.json"
$writer=[IO.BinaryWriter]::new([IO.File]::Create("$work/armor/ABC/Test_Body.skinbin"))
try {
    $name=[Text.Encoding]::UTF8.GetBytes($stem+'_Mesh')
    $writer.Write(1); $writer.Write($name.Length); $writer.Write($name)
    $writer.Write(3); $writer.Write([byte[]]::new(96))
} finally {$writer.Dispose()}
function Assert-Mode([string]$Mode) {
    & "$PSScriptRoot/Import-Materials.ps1" -Inbox $work -Cache $work -Lib $Lib
    $index=Get-Content "$work/materials/catalog.json" -Raw|ConvertFrom-Json -AsHashtable
    $rec=$index.surfaces[$stem]
    if ($rec.mode -ne $Mode) {throw "Expected $Mode got $($rec.mode)"}
    if ($Mode -eq 'virtual') {
        foreach ($key in $expected.Keys) {
            $output=[IO.File]::ReadAllBytes("$work/materials/$($index.id)/$($rec.maps[$key])")
            $sha=[Security.Cryptography.SHA256]::Create()
            try {$hash=[Convert]::ToHexString($sha.ComputeHash($output,128,$output.Length-128))} finally {$sha.Dispose()}
            if ($expected[$key] -ne $hash) {throw "Reassembled $key does not match input"}
        }
    }
}
Assert-Mode virtual
Assert-Mode virtual
$catalog=Get-Content "$work/materials/catalog.json" -Raw |ConvertFrom-Json -AsHashtable
$converted="$work/materials/$($catalog.id)"
$testFile="$converted/$($catalog.surfaces[$stem].maps.bm)"
[IO.File]::WriteAllBytes($testFile,[byte[]]::new(10))
Assert-Mode virtual
if ($Godot) {
    & $Godot --headless --path "$PSScriptRoot/../../apps/game" --quit-after 30 --script res://motion/check_materials.gd -- $converted
    if ($LASTEXITCODE) {throw 'Godot could not read the converted DDS layers'}
}
foreach($key in $expected.Keys) {Copy-Item -LiteralPath "$work/$key.dds" -Destination "$textures/SampleTile_$key.dds"}
Assert-Mode dds
$bytes=[IO.File]::ReadAllBytes("$work/bm.dds")
[BitConverter]::GetBytes([int]512).CopyTo($bytes,12)
[IO.File]::WriteAllBytes("$textures/SampleTile_bm.dds",$bytes)
Assert-Mode virtual
Rename-Item -LiteralPath "$textures/Synthetic.gtp" -NewName 'Synthetic.unavailable'
Assert-Mode missing
Write-Host 'Pass: virtual round trip, cache reuse and repair, DDS priority, low-resolution rejection and missing GTP.'
