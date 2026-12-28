#requires -Version 7.4
# Inventory only. No game archives are opened. Only generated reports enter the ZIP.
param(
    [switch]$Quiet,
    [string]$Armor='*',
    [string]$Level='*',
    [string]$Effect='*',
    [string]$Equipment='*',
    [string]$Cache="$PSScriptRoot/../../.local/motion",
    [string]$Inbox="$PSScriptRoot/../../.local/warrior-inbox",
    [string]$Research="$PSScriptRoot/../../../.research/BG3-audit",
    [string]$Output="$PSScriptRoot/../../.local/material-audit"
)
$ErrorActionPreference='Stop'
$warnings=[Collections.Generic.List[string]]::new()
$reports=[ordered]@{}
function Read-Index($Path) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) {
        $warnings.Add("未找到索引 $([IO.Path]::GetFileName($Path))，该部分未检查")
        return
    }
    if ($Path.EndsWith('.csv')) { Import-Csv -LiteralPath $Path }
    else { Get-Content -LiteralPath $Path -Raw | ConvertFrom-Json -AsHashtable }
}
function Add-Report($Name,$Rows) {
    $items=@($Rows | Where-Object { $null -ne $_ })
    if (!$items.Count) { $warnings.Add("$Name 无匹配记录"); return }
    $reports["$Name.csv"]=($items | ConvertTo-Csv -UseQuotes Always) -join [Environment]::NewLine
}
$names=@{}
foreach ($set in (Read-Index "$Cache/armor/outfits.json").sets) {
    if ($set.name -like $Armor) { $names[$set.name]=$true }
}
$catalog=Read-Index "$Cache/materials/catalog.json"
$states=@{}
if ($catalog.id) {
    foreach ($row in (Read-Index "$Cache/materials/$($catalog.id)/report.csv")) {
        $states[$row.name]=$row.mode
    }
}
$paths=@{}
$covered=@{}
foreach ($row in (Read-Index "$Cache/armor/review/BG3-74-armor-paths.csv")) {
    $key=$row.包内路径或待查引用
    if (!$key) { throw '护甲索引缺少包内路径列' }
    foreach ($name in ($row.涉及款式 -split '\|')) {
        if (!$names[$name]) { continue }
        $covered[$name]=$true
        if (!$paths[$key]) {
            $paths[$key]=@{row=$row; users=@{}}
        }
        $paths[$key].users[$name]=$true
    }
}
$sets=foreach ($name in ($names.Keys | Sort-Object)) {
    [pscustomobject]@{款式=$name;当前模式=($states[$name] ?? '未知');有候选索引=[bool]$covered[$name]}
}
Add-Report '护甲款式' $sets
$armorFiles=foreach ($key in ($paths.Keys|Sort-Object)) {
    $item=$paths[$key]
    [pscustomobject]@{状态=$item.row.状态;分卷=$item.row.分卷文件名;候选路径或引用=$key
        包内占用MiB=[double]$item.row.包内占用MiB;款式=($item.users.Keys|Sort-Object) -join '|'}
}
Add-Report '护甲候选' $armorFiles
$unknown=@($armorFiles|Where-Object {$_ -and !$_.分卷}).Count
$mb=[math]::Round(($armorFiles|Measure-Object 包内占用MiB -Sum).Sum,1)

# External IDs can point to templates, materials, models, lights or sounds.
# Keep counts and examples without copying scene transforms or effect definitions.
function Add-Reference($Index,$Id,$Owner,$Example) {
    if (!$Id -or $Id -eq [guid]::Empty.ToString()) { return }
    if (!$Index[$Id]) { $Index[$Id]=@{count=0; owners=@{}; example=$Example} }
    $Index[$Id].count++
    $Index[$Id].owners[$Owner]=$true
}
function Get-References($Index) {
    foreach ($id in ($Index.Keys|Sort-Object)) {
        $v=$Index[$id]
        [pscustomobject]@{外部引用=$id;出现次数=$v.count;来源数=$v.owners.Count
            来源示例=($v.owners.Keys|Sort-Object|Select-Object -First 3) -join '|';示例=$v.example}
    }
}
$scene=@{}; $levels=@{}; $unidentified=0
foreach ($row in (Read-Index "$Research/layout.csv")) {
    if ($row.Level -notlike $Level) { continue }
    $levels[$row.Level]=$true
    if ($row.LocalTemplate -eq 'True') { continue }
    if (!$row.Template -or $row.Template -eq [guid]::Empty.ToString()) { $unidentified++; continue }
    Add-Reference $scene $row.Template $row.Level "$($row.Kind)/$($row.Name)"
}
Add-Report '场景外部模板' (Get-References $scene)
$fx=@{}; $effects=0
foreach ($row in (Read-Index "$Research/effects.csv")) {
    $file=[IO.Path]::GetFileName($row.File)
    if ($file -notlike $Effect) {continue}
    $effects++
    foreach ($id in ($row.UnmatchedIDs -split '\|')) { Add-Reference $fx $id $file '依赖类型待查' }
}
Add-Report '粒子外部引用' (Get-References $fx)

$eqRoot=[IO.Path]::GetFullPath("$Cache/equipment/")
$checks=@{}
function Test-MapHeader($Path,$Minimum) {
    if (!(Test-Path -LiteralPath $Path -PathType Leaf)) { return '未找到' }
    $reader=[IO.BinaryReader]::new([IO.File]::OpenRead($Path))
    try {
        if ($reader.BaseStream.Length -le 128 -or $reader.ReadUInt32() -ne 0x20534444 -or $reader.ReadUInt32() -ne 124) {return 'DDS 头异常'}
        $reader.BaseStream.Position=12
        $h=$reader.ReadUInt32(); $w=$reader.ReadUInt32()
        if ($w -lt $Minimum -or $h -lt $Minimum) {return "低于门槛 $w×$h"}
        return "文件存在 $w×$h"
    } finally { $reader.Dispose() }
}
function Add-Map($Category,$Owner,$Channel,$Relative,$Minimum=1024,$Use='必需') {
    $root=if ($Category -eq '头发') {[IO.Path]::GetFullPath("$Inbox/Hair/")} else {$eqRoot}
    $key=if ($Relative) {"$Category/$Use/$Minimum/$Relative"} else {"$Category/$Owner"}
    if (!$checks[$key]) {
        $status='未绑定'
        if ($Relative) {
            $file=[IO.Path]::GetFullPath($Relative,$root)
            if (!$file.StartsWith($root,[StringComparison]::OrdinalIgnoreCase) -or !$file.EndsWith('.dds',[StringComparison]::OrdinalIgnoreCase)) {
                throw "无效的贴图索引 $Relative"
            }
            $status=Test-MapHeader $file $Minimum
        }
        $checks[$key]=@{category=$Category;path=$Relative;status=$status;users=@{};channels=@{};min=$Minimum;use=$Use}
    }
    $checks[$key].users[$Owner]=$true
    $checks[$key].channels[$Channel]=$true
}
$items=0
foreach ($item in (Read-Index "$eqRoot/catalog.json")) {
    if ($item.name -notlike $Equipment) {continue}
    $items++
    $category=if ($item.slot -in 'outfit','head') {'护甲及头盔'} else {'武器及盾牌'}
    $i=0
    foreach ($map in $item.maps) {
        $i++
        $channels=@('bm','nm','pm') + @($map.Keys) | Sort-Object -Unique
        foreach ($channel in $channels) {
            $use=if ($channel -in 'bm','nm','pm') {'必需'} else {'可选'}
            Add-Map $category "$($item.slot)/$($item.name)#$i" $channel $map[$channel] 1024 $use
        }
    }
    if (!$i) {Add-Map $category "$($item.slot)/$($item.name)" '无材质表' $null}
}
$skin=Read-Index "$eqRoot/complexions/catalog.json"
$faces=Read-Index "$eqRoot/faces/catalog.json"
foreach ($channel in 'clea','hmvy','nm') {
    Add-Map '身体及脸部' 'HUM_F' $channel $skin.female_body.$channel 4096
}
foreach ($part in 'f7','dragon') {
    $minimum=if ($part -eq 'f7') {2048} else {4096}
    foreach ($channel in $skin[$part].Keys) { Add-Map '身体及脸部' $part $channel $skin[$part][$channel] $minimum '可选' }
}
foreach ($face in (@($skin.faces)+@($faces.faces))) {
    if (!$face) {continue}
    $channels=@('clea','hmvy','nm')
    if ($face.body -ne 'HUM_M' -and $face.family -ne 'Hearts') { $channels+=@('bm','msk') }
    $minimum=if ($face.family -eq 'Hearts') {2048} else {1024}
    foreach ($channel in $channels) { Add-Map '身体及脸部' "$($face.body)/$($face.name)" $channel $face.channels.$channel $minimum }
}
$male=Read-Index "$eqRoot/himbo/body.json"
if ($male -and !$male.channels) { $warnings.Add('HIMBO 男性身体索引未声明独立材质通道，无法判断原版贴图需求') }
$hair=Read-Index "$eqRoot/hair/catalog.json"
if ($hair.source) { Add-Map '头发' $hair.source 'mska' 'HAIR_Straight_Long_A_MSKA.DDS' 2048 '可选' }
$maps=foreach ($key in ($checks.Keys|Sort-Object)) {
    $v=$checks[$key]
    [pscustomobject]@{分类=$v.category;用途=$v.use;最低边长=$v.min;状态=$v.status;通道=($v.channels.Keys|Sort-Object) -join '|'
        相对文件=$v.path;使用者=($v.users.Keys|Sort-Object) -join '|'}
}
Add-Report '本地贴图' $maps
$issues=@($maps|Where-Object {$_.用途 -eq '必需' -and $_.状态 -notlike '文件存在*'})
if ($issues.Count) {Add-Report '待核对通道' $issues}
$summary=@(
    '仅含本地已有索引的分析结果，没有游戏资产。更换模组后应先更新对应索引。'
    "护甲筛选 $Armor  共 $($names.Count) 款，其中 $($covered.Count) 款有索引，已定位 $($paths.Count-$unknown) 个候选文件，另有 $unknown 个未定位引用。包内估算 $mb MiB。"
    "Photobooth 筛选 $Level  共 $($levels.Count) 个关卡，$($scene.Count) 个外部模板，$unidentified 条无模板记录。"
    "VFX Library 筛选 $Effect  共 $effects 个效果，$($fx.Count) 个外部引用。"
    "装备筛选 $Equipment  共 $items 件。装备、身体、脸和头发共 $($checks.Count) 条贴图检查，$($issues.Count) 条需核对。"
    '场景和粒子的外部 ID 尚未解析成材质。护甲清单为候选依赖，未验证绑定与画面。'
    '本地 DDS 仅检查文件头与尺寸。未绑定的必需通道按表面合并。可选通道只列入本地贴图表。头发相对 Hair，其他贴图相对 motion/equipment。'
) + $warnings.ToArray()
$reports['说明.txt']=$summary -join [Environment]::NewLine
[void][IO.Directory]::CreateDirectory($Output)
$target=[IO.Path]::GetFullPath((Join-Path $Output ('Material-Audit-'+(Get-Date -Format 'yyyyMMdd-HHmmss-fff')+'.zip')))
$archive=[IO.Compression.ZipFile]::Open($target,[IO.Compression.ZipArchiveMode]::Create)
try {
    foreach ($name in $reports.Keys) {
        $writer=[IO.StreamWriter]::new($archive.CreateEntry($name).Open(),[Text.UTF8Encoding]::new($true))
        try { $writer.WriteLine($reports[$name]) } finally { $writer.Dispose() }
    }
} finally { $archive.Dispose() }
if (!$Quiet) { $summary }
$target
