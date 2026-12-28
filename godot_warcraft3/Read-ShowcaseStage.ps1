#requires -Version 7.4
# Runtime adapter. Reads only the supplied loose files. Never mounts a game archive.
param(
    [string]$Source = "$PSScriptRoot\..\pak-get\extracted",
    [string]$Library = 'D:\download\BG3ModManager_Latest\_Lib'
)
$ErrorActionPreference = 'Stop'
$Source = [IO.Path]::GetFullPath($Source)
$env:PATH = "$Library;$env:PATH"
[void][Reflection.Assembly]::LoadFrom("$Library\LSLib.dll")
$issues = [Collections.Generic.List[string]]::new()
. "$PSScriptRoot/tools/stage/Scene.ps1"

function Read-StageRecord([string]$Path) {
    $stream = [IO.File]::OpenRead($Path)
    try {
        [LSLib.LS.ResourceUtils]::LoadResource($stream,[LSLib.LS.Enums.ResourceFormat]::LSF,[LSLib.LS.ResourceLoadParameters]::new())
    } finally { $stream.Dispose() }
}
function Get-StageFrames($Prop) {
    if (!$Prop) {return}
    foreach ($set in $Prop.Children['Frames']) {
        foreach ($frame in $set.Children['Frame']) {
            $a = $frame.Attributes
            if ($a['Color']) { ,@($a['Time'].Value, $a['Color'].Value) }
            elseif ($a['Value']) { ,@($a['Time'].Value, $a['Value'].Value) }
            elseif ($a['D']) {
                # Cubic coefficients apply from the previous end time up to this one.
                ,@($a['Time'].Value,$a['D'].Value,$a['C'].Value,$a['B'].Value,$a['A'].Value)
            }
        }
    }
}

$template = @{}
$fx = @{}
$lights = [Collections.Generic.List[object]]::new()
$level = 'PB_Day_Monastery'
$folder = "$Source\mods\Photobooth\Mods\Photobooth_07a42bde-6934-b4de-d2b3-f8427c33f845\Levels\$level"
$probe = 'b2e79d7e-f008-4b84-857b-cffb2a2e87da'
$probeFile = ''
try {
    $record = Read-StageRecord "$folder\LightProbes\$probe.lsf"
    $node = $record.Regions['Templates'].Children['GameObjects'][0]
    if ($node.Attributes['LevelName'].Value -ne $level -or $node.Attributes['MapKey'].Value -ne $probe) {
        throw 'probe identity mismatch'
    }
    $origin = $node.Children['Transform'][0].Attributes['Position'].Value
    $maps = @(Get-ChildItem -LiteralPath "$folder\LightProbes" -Filter "$($probe)_*_Specular_RGB.dds" -File)
    if ($maps.Count -eq 1) { $probeFile = $maps[0].FullName.Replace('\','/') }
    else { $issues.Add('expected one specular probe') }
    foreach ($file in Get-ChildItem -LiteralPath "$folder\Lights" -Filter '*.lsf' -File) {
        try {
            $record = Read-StageRecord $file.FullName
            foreach ($node in $record.Regions['Templates'].Children['GameObjects']) {
                $a = $node.Attributes
                if ($a['LevelName'].Value -ne $level -or $a['Type'].Value -ne 'light' -or
                    !$a['Radius'] -or !$a['Intensity'] -or !$a['Kelvin'] -or $a['DirectionLightDimensions'] -or
                    ($a['Enabled'] -and !$a['Enabled'].Value)) { continue }
                $pos = $node.Children['Transform'][0].Attributes['Position'].Value
                $x = $pos[0] - $origin[0]
                $z = $pos[2] - $origin[2]
                $r = [double]$a['Radius'].Value
                if ([math]::Sqrt($x*$x+$z*$z) -gt (8.78+$r) -or $pos[1] -gt ($r+2) -or $pos[1] -lt -$r) {continue}
                $lights.Add(@{pos=@($x,$pos[1],$z); radius=$r; energy=$a['Intensity'].Value; kelvin=$a['Kelvin'].Value; id=$a['MapKey'].Value})
            }
        } catch { $issues.Add("level light $($file.Name): $($_.Exception.Message)") }
    }
} catch { $issues.Add("level: $($_.Exception.Message)") }

try {
    $root = Read-StageRecord "$Source\templates\Public\Shared\RootTemplates\_merged.lsf"
    foreach ($node in $root.Regions['Templates'].Children['GameObjects']) {
        $a = $node.Attributes
        if ($a['Type'].Value -eq 'light' -and $a['Radius'] -and $a['Intensity'] -and $a['LightType'].Value -eq 0) {
            $template[$a['MapKey'].Value] = @{power=$a['Intensity'].Value; radius=$a['Radius'].Value}
        }
    }
} catch { $issues.Add("light templates: $($_.Exception.Message)") }

$bank = "$Source\mods\VFX_Library_SHV\Public\VFX_Library_SHV\Assets\Effects\Effects_Banks"
$names = [ordered]@{
    depart = 'VFX_Spells_Cast_Cyan_Intent_Utility_TargetJump_MistyStep_Root_Textkey_01'
    arrive = 'VFX_Spells_Cast_Cyan_Intent_Utility_TargetJump_MistyStep_Root_Textkey_02'
    flight = 'VFX_Projectiles_Force_MagicMissile_Projectile_Ice'
    impact = 'VFX_Projectiles_Force_MagicMissile_Impact_Ice'
    fireball = 'VFX_Spells_Cast_Damage_Fireball_Orange_Impact_01'
}
$index = @{}
if (Test-Path -LiteralPath $bank) {
    foreach ($file in Get-ChildItem -LiteralPath $bank -Recurse -Filter '*.lsfx' -File) {
        if ($file.BaseName -in $names.Values) { $index[$file.BaseName] = $file.FullName }
    }
}
foreach ($phase in $names.Keys) {
    try {
        $name = $names[$phase]
        if (!$index[$name]) { throw "absent: $name" }
        $record = Read-StageRecord $index[$name]
        $components = $record.Regions['Effect'].Children['EffectComponents'][0].Children['EffectComponent']
        $tracks = [Collections.Generic.List[object]]::new()
        $emitters = [Collections.Generic.List[object]]::new()
        foreach ($c in $components) {
            $kind = $c.Attributes['Type'].Value
            if ($kind -notin 'Light','ParticleSystem') {continue}
            $p = @{}
            foreach ($property in $c.Children['Properties'][0].Children['Property']) {
                $p[$property.Attributes['FullName'].Value] = $property
            }
            if ($kind -eq 'ParticleSystem') {
                $emitters.Add(@{
                    id=$c.Attributes['ID'].Value
                    start=$c.Attributes['StartTime'].Value; end=$c.Attributes['EndTime'].Value
                    material=[string]$p['Particle.Appearance.Material GUID'].Attributes['Value'].Value
                    mesh=[string]$p['Particle.Appearance.Mesh GUID'].Attributes['Value'].Value
                    rate=@(Get-StageFrames $p['Emitter.Behavior.Emit Rate'])
                    capacity=$p['Emitter.Behavior.Maximum Particle Count'].Attributes['Value'].Value
                })
                continue
            }
            $id = $p['Appearance.Light UUID'].Attributes['Value'].Value
            if (!$template[$id] -or !$p['Appearance.Override Light Template Color'].Attributes['Value'].Value -or
                !$p['Appearance.Modulate Light Template Radius'].Attributes['Value'].Value) {
                $issues.Add("$phase missing or unsupported template $id")
                continue
            }
            $intensity = @(Get-StageFrames $p['Appearance.Intensity'])
            $radius = @(Get-StageFrames $p['Appearance.Radius'])
            $color = @(Get-StageFrames $p['Appearance.Color'])
            if (!$intensity.Count -or !$radius.Count -or !$color.Count) {continue}
            $tracks.Add(@{ start=$c.Attributes['StartTime'].Value; end=$c.Attributes['EndTime'].Value
                offset=$p['Offset'].Attributes['Value'].Value; base=$template[$id]
                intensity=$intensity; radius=$radius; color=$color })
        }
        $fx[$phase] = @{file=$name; lights=$tracks; emitters=$emitters}
    } catch { $issues.Add("$phase $($_.Exception.Message)") }
}

# A reference to a shared shader template does not supply the material instance
# or its texture bindings. Verify each separately so the report is actionable.
$materials = @{}
$definitions = @{}
. "$PSScriptRoot/tools/stage/MaterialBank.ps1"
$inputPlan = Join-Path (Split-Path $Source -Parent) 'manifests\effects-plan.csv'
if (Test-Path -LiteralPath $inputPlan) {
    foreach ($row in Import-Csv -LiteralPath $inputPlan) {
        if ($row.type -eq 'MaterialBank') { $definitions[$row.id] = $row }
    }
}
$bankData=Get-StageBank $Source
foreach ($emitter in $fx.Values.emitters) {
    if (!$emitter.material -and $emitter.mesh) {
        $ids=$bankData.visuals[$emitter.mesh]
        if ($ids.Count -eq 1) { $emitter.material=$ids[0] }
    }
}
foreach ($id in ($fx.Values.emitters.material | Where-Object { $_ } | Sort-Object -Unique)) {
    $materials[$id]=Resolve-StageMaterial $bankData $id $definitions[$id]
}
$stats=@{materials=$bankData.instances.Count; textures=$bankData.textures.Count; visuals=$bankData.visuals.Count}
if ($env:RTSDND_STAGE_VERIFY -eq '1') {
    # Real, unrelated mod instance for loader tests only. Never bind it to a skill.
    $stats.sample=Resolve-StageMaterial $bankData '6ebdd9a2-c566-47d0-848d-5af9a46ce8af' $null
}
$props = @()
try { $props = @(Get-StageProps $Source $level $origin $Library) }
catch { $issues.Add("scene: $($_.Exception.Message)") }
@{level=$level; probe=$probeFile; lights=$lights; effects=$fx; issues=$issues; materials=$materials; props=$props; banks=$stats} | ConvertTo-Json -Depth 16 -Compress
