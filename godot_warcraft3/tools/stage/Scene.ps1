function Initialize-StageDecoder([string]$Library) {
    if (!('Knit.Compression.StageSections' -as [type])) {
        $code = (Get-Content -Raw -LiteralPath "$PSScriptRoot\BitKnit.cs.txt") + (Get-Content -Raw -LiteralPath "$PSScriptRoot\Sections.cs.txt")
        Add-Type -TypeDefinition $code
    }
    if (!('EquipmentMesh' -as [type])) {
        Add-Type -TypeDefinition (Get-Content -Raw -LiteralPath "$PSScriptRoot\..\EquipmentMesh.cs.txt") -ReferencedAssemblies "$Library/LSLib.dll","$Library/OpenTK.Mathematics.dll","System.Collections","System.Runtime","System.IO" -CompilerOptions '/nowarn:1701,1702'
    }
}
function Read-StageMesh([string]$Path) {
    $file = [IO.FileInfo]::new($Path)
    if (!$file.Exists -or $file.Length -gt 256MB) {throw 'Invalid model file'}
    $s = [Knit.Compression.StageSections]::Open([IO.File]::ReadAllBytes($Path))
    $reader = [LSLib.Granny.GR2.GR2Reader]::new($s)
    try {
        $model = [LSLib.Granny.Model.Root]::new()
        $reader.Read($model)
        return $model
    } finally { $reader.Dispose(); $s.Dispose() }
}
function Get-StageProps([string]$Source, [string]$Level, $Origin, [string]$Library) {
    $manifests = Join-Path (Split-Path $Source -Parent) 'manifests'
    $layout = Join-Path $manifests 'inputs/layout.csv'
    $plan = Join-Path $manifests 'scenes-plan.csv'
    if (!$Origin -or !(Test-Path -LiteralPath $layout) -or !(Test-Path -LiteralPath $plan)) {return}
    $textures = @{}
    foreach ($file in Get-ChildItem -LiteralPath "$Source/mods/Photobooth/Mods" -Filter '*.dds' -File -Recurse) {
        if ($file.BaseName -match '^(.+)_(Albedo|Physical|Normal)$') {
            $stem=$Matches[1]
            if (!$textures[$stem]) { $textures[$stem]=@{} }
            $textures[$stem][$Matches[2].ToLowerInvariant()]=$file.FullName.Replace('\','/')
        }
    }
    $models=@{}
    foreach ($row in Import-Csv -LiteralPath $plan) {
        if ($row.category -ne 'scenes/models' -or $row.path -notmatch '^Generated/[\w./ -]+\.gr2$' -or $row.path.Contains('..')) {continue}
        $stem=[IO.Path]::GetFileNameWithoutExtension($row.path)
        if ($textures[$stem].Count -eq 3) { $models[$row.template]=$row.path }
    }
    $groups=@{}
    foreach ($row in Import-Csv -LiteralPath $layout) {
        if ($row.Level -ne $Level -or $row.Kind -ne 'Scenery' -or !$models[$row.Template]) {continue}
        $name=$models[$row.Template]
        if (!$groups[$name]) {$groups[$name]=[Collections.Generic.List[object]]::new()}
        $pos=[float[]]$row.Position.Split(' ')
        $pos[0]-=$Origin[0]
        $pos[2]-=$Origin[2]
        $groups[$name].Add(@{p=$pos; q=[float[]]$row.Rotation.Split(' '); s=[float]$row.Scale})
    }
    if (!$groups.Count) {return}
    Initialize-StageDecoder $Library
    foreach ($name in $groups.Keys) {
        try {
            $stem = [IO.Path]::GetFileNameWithoutExtension($name)
            $model = Read-StageMesh "$Source/scenes/models/$name"
            # Only a single unambiguously named full-detail surface may bind these maps.
            $lod = @($model.Meshes | Where-Object { $_.Name -eq ($stem+'_Mesh') })
            if ($lod.Count -ne 1) { throw 'not a single matching LOD0' }
            $model.Meshes.Clear()
            $model.Meshes.Add($lod[0])
            @{name=$stem; mesh=[EquipmentMesh]::ForScene($model); maps=$textures[$stem]; placements=$groups[$name]}
        } catch { $issues.Add("GR2 $name $($_.Exception.Message)") }
    }
}
