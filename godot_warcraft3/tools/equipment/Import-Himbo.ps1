# Shared import helpers are defined by Import-Equipment.ps1.
function Import-Himbo {
    $folder="$PSScriptRoot/../../.local/motion/equipment/himbo"
    $index="$folder/body.json"
    $source=Get-ChildItem -LiteralPath "$Inbox/Body" -File -ErrorAction SilentlyContinue |
        Where-Object Name -like 'HIMBO VANILLA Default Replacement*.zip' | Sort-Object LastWriteTimeUtc -Descending | Select-Object -First 1
    if (!$source) {
        if ([IO.File]::Exists($index)) {Save-Index @{} $index}
        return
    }
    $rev=(Get-FileHash "$PSScriptRoot/Import-Himbo.ps1").Hash+(Get-FileHash $writerSource).Hash+(Get-FileHash $skinWriter).Hash
    $id=Get-Key ($rev+'|'+$source.FullName+'|'+$source.Length+'|'+$source.LastWriteTimeUtc.Ticks)
    $out="$folder/$id"
    if (!$Force -and [IO.File]::Exists($index)) {
        $old=Get-Content -Raw -LiteralPath $index|ConvertFrom-Json -AsHashtable
        if ($old.id -eq $id -and [IO.File]::Exists("$out/liner.meshbin") -and [IO.File]::Exists("$out/liner.skinbin")) {
            Write-Host "HIMBO: cached HUM_M rig."
            return
        }
    }
    Initialize-Importer
    if (!('ArmorSkin' -as [type])) {
        Add-Type -TypeDefinition ([IO.File]::ReadAllText($skinWriter)) -ReferencedAssemblies "$Lib/LSLib.dll","$Lib/OpenTK.Mathematics.dll","System.Collections","System.Runtime","System.IO" -CompilerOptions '/nowarn:1701,1702'
    }
    [void][IO.Directory]::CreateDirectory($out)
    $tmp="$out/$([guid]::NewGuid()).pak"
    $pak=$null
    try {
        $z=[IO.Compression.ZipFile]::OpenRead($source.FullName)
        try { [IO.Compression.ZipFileExtensions]::ExtractToFile($z.GetEntry('HIMBO_VANILLA_Default_Replacement.pak'),$tmp) }
        finally { $z.Dispose() }
        $pak=[LSLib.LS.PackageReader]::new().Read($tmp,$false)
        $e=$pak.Files|Where-Object Name -like '*/Humans/_Male/Resources/HUM_M_NKD_Body_A.GR2'|Select-Object -First 1
        $mem=Read-Content $e
        try {
            $model=[LSLib.Granny.Model.Root]::new()
            [LSLib.Granny.GR2.GR2Reader]::new($mem).Read($model)
        } finally { $mem.Dispose() }
        $bones=$model.Skeletons[0].Bones
        if ($bones.Count -ne 82 -or !$model.Meshes.Count) {throw 'Incompatible HUM_M rig'}
        while ($model.Meshes.Count -gt 1) { $model.Meshes.RemoveAt(1) }
        [EquipmentMesh]::Write($model,"$out/liner.meshbin")
        [ArmorSkin]::Write($model,"$out/liner.skinbin",[string[]]$bones.Name)
        $rest=@{}
        foreach($b in $bones){ $rest[$b.Name]=[float[]]$b.InverseWorldTransform }
        Save-Index @{id=$id;rest=$rest;rig=[string[]]$bones.Name;mesh="himbo/$id/liner.meshbin";skin="himbo/$id/liner.skinbin"} $index
        Write-Host 'HIMBO: imported HUM_M liner and 82 rest transforms.'
    } finally {
        if ($pak) {$pak.Dispose()}
        if ([IO.File]::Exists($tmp)) {[IO.File]::Delete($tmp)}
    }
}
