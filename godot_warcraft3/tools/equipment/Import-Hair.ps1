#requires -Version 7.4
param(
    [string]$Inbox="$PSScriptRoot/../../.local/warrior-inbox",
    [string]$Lib='D:\download\BG3ModManager_Latest\_Lib',
    [switch]$Force
)
$ErrorActionPreference='Stop'
$file=Get-ChildItem -LiteralPath "$Inbox/Hair" -File -Filter 'SGT*Oaken Maiden*Jaheira Edit*.rar' -ErrorAction SilentlyContinue |
    Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
if (!$file) {return}
$folder="$PSScriptRoot/../../.local/motion/equipment/hair"
$rigPath="$PSScriptRoot/../../.local/motion/armor/outfits.json"
$sources=@("$PSScriptRoot/../EquipmentMesh.cs.txt","$PSScriptRoot/HairCards.cs.txt")
$version=(Get-FileHash -LiteralPath ($sources+@($PSCommandPath,$rigPath))).Hash -join ''
$key="$version|$($file.Name)|$($file.Length)|$($file.LastWriteTimeUtc.Ticks)"
$id=[Convert]::ToHexString([Security.Cryptography.SHA256]::HashData([Text.Encoding]::UTF8.GetBytes($key))).Substring(0,24)
$out="$folder/$id"
$catalog="$folder/catalog.json"
if (!$Force -and [IO.File]::Exists($catalog)) {
    $prev=Get-Content -LiteralPath $catalog -Raw | ConvertFrom-Json
    if ($prev.id -eq $id -and [IO.FileInfo]::new("$out/hair.meshbin").Length -eq $prev.mesh_size -and
        [IO.FileInfo]::new("$out/hair.cards").Length -eq $prev.cards_size) {return}
}
$env:PATH="$Lib;$env:PATH"
foreach ($dll in 'LSLib','SharpCompress') {[void][Reflection.Assembly]::LoadFrom("$Lib/$dll.dll")}
foreach ($src in $sources) {
    if (!([IO.Path]::GetFileNameWithoutExtension($src).Split('.')[0] -as [type])) {
        Add-Type -TypeDefinition ([IO.File]::ReadAllText($src)) -ReferencedAssemblies "$Lib/LSLib.dll","$Lib/OpenTK.Mathematics.dll","System.Collections","System.Linq","System.Runtime","System.IO","System.Console" -CompilerOptions '/nowarn:1701,1702'
    }
}
$rig=[string[]](Get-Content -Raw -LiteralPath $rigPath|ConvertFrom-Json).rig
[void][IO.Directory]::CreateDirectory($out)
$temp="$folder/$([guid]::NewGuid()).pak"
$fs=[IO.FileStream]::new($temp,[IO.FileMode]::CreateNew,[IO.FileAccess]::ReadWrite,[IO.FileShare]::Read,1048576,[IO.FileOptions]::DeleteOnClose)
try {
    $rar=[SharpCompress.Archives.Rar.RarArchive]::Open($file.FullName,[SharpCompress.Readers.ReaderOptions]::new())
    try {
        $entry=$rar.Entries|Where-Object Key -Match '^SGT_JaheiraEdit_[\w-]+\.pak$'|Select-Object -First 1
        if (!$entry -or $entry.Size -gt 256MB) {throw 'Unexpected SGT archive'}
        $inputStream=$entry.OpenEntryStream()
        try {$inputStream.CopyTo($fs)} finally {$inputStream.Dispose()}
    } finally {$rar.Dispose()}
    $fs.Position=0
    $package=[LSLib.LS.PackageReader]::new().Read($temp,$fs,$false)
    try {
        $asset=$package.Files | Where-Object Name -Match '^Generated/Public/[^/]+/HAIR_Jaheira_Fix1\.GR2$' | Select-Object -First 1
        if (!$asset) {throw 'Missing SGT hair mesh'}
        $stream=$asset.CreateContentReader()
        $buf=[IO.MemoryStream]::new()
        try {
            $stream.CopyTo($buf)
            $buf.Position=0
            $model=[LSLib.Granny.Model.Root]::new()
            [void][LSLib.Granny.GR2.GR2Reader]::new($buf).Read($model)
        } finally {$buf.Dispose();$stream.Dispose()}
    } finally {$package.Dispose()}
} finally {$fs.Dispose()}
[HairCards]::Write($model,"$out/hair.cards",$rig)
[EquipmentMesh]::Write($model,"$out/hair.meshbin")
$row=@{id=$id;mesh="hair/$id/hair.meshbin";cards="hair/$id/hair.cards";rig=$rig;source=$file.Name
    mesh_size=[IO.FileInfo]::new("$out/hair.meshbin").Length;cards_size=[IO.FileInfo]::new("$out/hair.cards").Length}
$tmp="$catalog.$([guid]::NewGuid())"
[IO.File]::WriteAllText($tmp,($row |ConvertTo-Json -Depth 4 -Compress))
[IO.File]::Move($tmp,$catalog,$true)
