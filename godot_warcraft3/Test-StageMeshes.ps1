#requires -Version 7.4
param(
    [string]$Source="$PSScriptRoot\..\pak-get\extracted",
    [string]$Library='D:\download\BG3ModManager_Latest\_Lib'
)
$ErrorActionPreference='Stop'
$env:PATH="$Library;$env:PATH"
[void][Reflection.Assembly]::LoadFrom("$Library\LSLib.dll")
. "$PSScriptRoot\tools\stage\Scene.ps1"
Initialize-StageDecoder $Library
$Source=[IO.Path]::GetFullPath($Source)
$rows=foreach($folder in 'scenes/models','effects'){
    foreach($file in Get-ChildItem -LiteralPath "$Source/$folder" -Recurse -Filter '*.GR2' -File){
        $errorText=''
        $count=0
        try{
            $model=Read-StageMesh $file.FullName
            $count=$model.Meshes.Count
            if(!$count){throw 'model contains no meshes'}
        }catch{ $errorText=$_.Exception.Message }
        [pscustomobject]@{category=$folder; file=[IO.Path]::GetRelativePath($Source,$file.FullName); meshes=$count; error=$errorText}
    }
}
if(!$rows){throw 'no files'}
$rows|Export-Csv -LiteralPath "$PSScriptRoot\.local\stage-gr2-check.csv" -Encoding utf8BOM
foreach($group in $rows | Group-Object category){
    "$($group.Name)  processed $($group.Count)  failed $(@($group.Group|Where-Object error).Count)"
}
if($rows | Where-Object error){ throw 'See stage-gr2-check.csv for details' }
try{
    [void][Knit.Compression.StageSections]::Open([byte[]]::new(8))
    throw 'A truncated header was accepted'
}catch [IO.InvalidDataException] {}
