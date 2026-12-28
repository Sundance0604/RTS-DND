#requires -Version 7.4
# Package only standalone GLBs explicitly placed in the staging folder.
param(
    [switch]$Quiet,
    [string]$Source = "$PSScriptRoot\..\..\.local\warrior-inbox\Showcase-GLB",
    [string]$Output = 'D:\download'
)
$ErrorActionPreference = 'Stop'
$Source = [IO.Path]::GetFullPath($Source)
$Output = [IO.Path]::GetFullPath($Output)
$encounter = Join-Path $PSScriptRoot '../../apps/game/encounter'
$catalog = Get-Content -LiteralPath "$encounter/showcase/catalog.gd" -Raw
$balance = Get-Content -LiteralPath "$encounter/balance.gd" -Raw
$loadout = Get-Content -LiteralPath "$encounter/loadout.gd" -Raw

function Read-DemoArray([string]$Code, [string]$Key) {
    $match = [regex]::Match($Code, "(?ms)^const\s+$Key\s*:?=\s*(\[.*?\])")
    if (!$match.Success) { throw "找不到项目字段 $Key" }
    ConvertFrom-Json -InputObject $match.Groups[1].Value
}
$suits = @(Read-DemoArray $catalog SUITS)
$titles = @(Read-DemoArray $catalog TITLES)
$helmets = @(Read-DemoArray $catalog HELMS)
$skills = @(Read-DemoArray $balance SKILLS)
$enum = [regex]::Match($balance,'(?s)enum\s*\{\s*(HAMMER\b[^}]+)\}').Groups[1].Value
$ids = @($enum.Split(',') | ForEach-Object { $_.Trim() })
$casting = [regex]::Match($loadout,'(?ms)^const\s+CAST\s*=\s*\{(.*?)\}').Groups[1].Value
$implemented = @([regex]::Matches($casting,'\bB\.([A-Z_0-9]+)\s*:') | ForEach-Object { $_.Groups[1].Value })
if ($suits.Count -ne 3 -or $helmets.Count -ne 3 -or $titles.Count -ne 3 -or
    $skills.Count -ne $ids.Count -or !$implemented.Count) { throw '项目装备或技能表已变更，请检查字段。' }

$slots = [ordered]@{}
for ($i=0; $i -lt 3; $i++) {
    $slots["armor/$($suits[$i])"] = "护甲/$($titles[$i]).glb"
    $slots["helmet/$($suits[$i])"] = "头盔/$($helmets[$i]).glb"
}
$slots['arena'] = '场景/战场.glb'
for ($i=0; $i -lt $skills.Count; $i++) {
    if ($ids[$i] -cin $implemented) { $slots["fx/$($skills[$i])"] = "特效/$($skills[$i]).glb" }
}

function Confirm-DemoFolder([string]$Path) {
    $dir = [IO.Directory]::CreateDirectory($Path)
    if ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint) { throw "素材目录不能是链接 $Path" }
}
function Test-DemoGlb([IO.FileInfo]$File) {
    if ($File.Attributes -band [IO.FileAttributes]::ReparsePoint) { return '跳过链接' }
    if ($File.Length -lt 24 -or $File.Length -gt 192MB) { return '长度异常或超过 192 MiB' }
    $reader = [IO.BinaryReader]::new($File.OpenRead())
    try {
        if ($reader.ReadUInt32() -ne 0x46546c67 -or $reader.ReadUInt32() -ne 2 -or
            $reader.ReadUInt32() -ne $File.Length) { return 'GLB 2.0 文件头错误' }
        $n = $reader.ReadUInt32()
        if ($n -gt 16MB -or $n -gt ($File.Length-28) -or $reader.ReadUInt32() -ne 0x4e4f534a) { return 'GLB 目录无效' }
        $data = [Text.Encoding]::UTF8.GetString($reader.ReadBytes($n)) | ConvertFrom-Json -AsHashtable
        foreach ($entry in (@($data.images) + @($data.buffers))) {
            if ($null -ne $entry -and $entry.Contains('uri')) { return '请将贴图和缓冲区嵌入 GLB' }
        }
        $size = $reader.ReadUInt32()
        if (!$data.meshes.Count -or !$size -or $reader.ReadUInt32() -ne 0x004e4942 -or
            $size -ne ($File.Length-$reader.BaseStream.Position)) { return '缺网格或二进制块异常' }
        return '已收录'
    } finally { $reader.Dispose() }
}

Confirm-DemoFolder $Source
foreach ($folder in '护甲','头盔','场景','特效') { Confirm-DemoFolder (Join-Path $Source $folder) }
$selected = [ordered]@{}
$report = foreach ($slot in $slots.Keys) {
    $relative = $slots[$slot]
    $file = [IO.FileInfo]::new((Join-Path $Source $relative))
    $status = '未提供'
    if ($file.Exists) {
        try { $status = Test-DemoGlb $file } catch { $status = '无法读取或格式损坏' }
        if ($status -eq '已收录') { $selected[$slot] = $file }
    }
    [pscustomobject]@{ 文件名=$relative; 槽位=$slot; 检查=$status }
}
$checklist = Join-Path $Source '打包清单.csv'
$report | Export-Csv -LiteralPath $checklist -Encoding utf8BOM
Write-Host "素材目录 $Source"
Write-Host "文件名与检查结果 $checklist"
Write-Host "已收录 $($selected.Count) / $($slots.Count) 项。仅检查 GLB 封装，材质、骨架和动画须在 Godot 中验证。"
if (!$selected.Count) {
    Write-Host '没有可打包文件，未生成 ZIP。按清单放入自备 GLB 后再次运行。'
    return
}
[void][IO.Directory]::CreateDirectory($Output)
$label = if ($selected.Count -eq $slots.Count) { 'Showcase' } else { 'Showcase-Partial' }
$path = Join-Path $Output ("D20-$label-{0:yyyyMMdd-HHmmss-fff}.zip" -f (Get-Date))
$zip = [IO.Compression.ZipFile]::Open("$path.partial", [IO.Compression.ZipArchiveMode]::Create)
try {
    [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$checklist,'打包清单.csv')
    # Isolate each slot so a failed runtime check cannot invalidate another slot.
    foreach ($slot in $selected.Keys) {
        $file = $selected[$slot]
        $folder = 'D20-' + $slot.Replace('/','-')
        $manifest = @{version=1; assets=@{$slot=$file.Name}} | ConvertTo-Json -Compress
        $writer = [IO.StreamWriter]::new($zip.CreateEntry("$folder/pack.json").Open())
        try { $writer.Write($manifest) } finally { $writer.Dispose() }
        [void][IO.Compression.ZipFileExtensions]::CreateEntryFromFile($zip,$file.FullName,"$folder/$($file.Name)")
    }
} finally { $zip.Dispose() }
[IO.File]::Move("$path.partial",$path)
Write-Host "输出 $path"
