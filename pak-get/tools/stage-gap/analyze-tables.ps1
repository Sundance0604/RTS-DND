param(
    [string]$Workspace = (Split-Path -Parent (Split-Path -Parent $PSScriptRoot)),
    [string]$InputCsv = (Join-Path $Workspace '../godot_warcraft3/.local/stage-29-materials.csv')
)
$ErrorActionPreference = 'Stop'
$Workspace = [IO.Path]::GetFullPath($Workspace)
$dumpRoot = Join-Path $PSScriptRoot ''

function Read-Dump([string]$Key, [string]$Kind) {
    $banks = [Collections.Generic.List[object]]::new()
    $b = $null
    foreach ($line in Get-Content -LiteralPath (Join-Path $dumpRoot "$Key.banks.txt") -Encoding UTF8) {
        if ($line -match '^BANK (.+)$') {
            if ($b) { $banks.Add($b) }
            $b = [ordered]@{ type=$Matches[1]; id=''; name=''; source=''; textures=@(); virtualTextures=@(); objects=@(); textureBanks=@() }
            continue
        }
        if (-not $b) { continue }
        if ($line -match '^  ID\s+= (.+)$') { $b.id = $Matches[1].Trim() }
        elseif ($line -match '^  Name\s+= (.*)$') { $b.name = $Matches[1] }
        elseif ($line -match '^  SourceFile\s+= (.*)$') { $b.source = $Matches[1] }
        elseif ($line -match '^  Texture (\S+) = (\S+) Enabled=(\S+)') {
            $b.textures += [pscustomobject]@{ param=$Matches[1]; id=$Matches[2]; enabled=($Matches[3] -eq 'True') }
        }
        elseif ($line -match '^  VirtualTexture (\S+) = (\S+) Enabled=(\S*)') {
            $b.virtualTextures += [pscustomobject]@{ param=$Matches[1]; id=$Matches[2]; enabled=($Matches[3] -eq 'True') }
        }
        elseif ($line -match '^  Object (.+)$') { $b.objects += $Matches[1] }
        elseif ($line -match '^  TextureBank (\S+) = (.*)$') { $b.textureBanks += $Matches[2] }
    }
    if ($b) { $banks.Add($b) }
    return $banks
}

$tables = [ordered]@{
    particle = 'Materials/[PAK]_ParticleSystem'
    modelmat = 'Materials/[PAK]_Model'
    vat      = 'Models/[PAK]_VAT'
    static   = 'Models/[PAK]_Static'
}
$records = @{}
$visualBanks = @{}
$bankCounts = [ordered]@{}
foreach ($key in $tables.Keys) {
    $all = Read-Dump $key
    $bankCounts[$key] = "$(@($all | Where-Object type -eq 'MaterialBank').Count) material / $(@($all | Where-Object type -eq 'TextureBank').Count) texture / $(@($all | Where-Object type -eq 'VisualBank').Count) visual / $($all.Count) total"
    foreach ($b in $all) {
        if ($b.type -eq 'VisualBank') { $visualBanks[$b.id] = $b }
        if ($b.type -ne 'MaterialBank') { continue }
        $records[$b.id] = [pscustomobject]@{ table=$key; bank=$b }
    }
}
$textureBanks = @{}
$virtualBanks = @{}
foreach ($key in (@('textures','engine') + @($tables.Keys))) {
    foreach ($b in (Read-Dump $key)) {
        if ($b.type -eq 'TextureBank') { $textureBanks[$b.id] = $b }
        elseif ($b.type -eq 'VirtualTextureBank') { $virtualBanks[$b.id] = $b }
    }
}

$requestRows = [Collections.Generic.List[object]]::new()
$explicitCsv = @(Import-Csv -LiteralPath $InputCsv -Encoding UTF8)
foreach ($t in $explicitCsv) {
    $cells = @($t.PSObject.Properties | ForEach-Object { [string]$_.Value })
    $requestRows.Add([pscustomobject]@{
        kind='explicit'; candidate_table=$cells[1].Trim(); expected_name=$cells[2]; id=$cells[3].Trim()
    })
}
# The Magic Missile impact has one emitter with only a mesh GUID. Resolve the
# default LOD0 material through the Static table's VisualBank, as the loader does.
$meshGuid = '15981e87-bc8a-9f68-ae3d-0a3c2c802d25'
$meshVisual = $visualBanks[$meshGuid]
if ($meshVisual) {
    $defaultIds = @($meshVisual.objects | Where-Object { $_ -match 'LOD=0\b' } | ForEach-Object {
        if ($_ -match 'MaterialID=([^ ]+)') { $Matches[1] }
    } | Sort-Object -Unique)
    foreach ($materialId in $defaultIds) {
        $requestRows.Add([pscustomobject]@{
            kind="mesh-default:$meshGuid"; candidate_table='Models/[PAK]_Static'
            expected_name="Magic Missile impact shockwave LOD0 default"; id=$materialId
        })
    }
} else {
    Write-Output "WARN mesh-only visual not found: $meshGuid"
}
$rows = [Collections.Generic.List[object]]::new()
$found = 0
$tool = Join-Path $Workspace 'tools/bg3pak/bin/Release/net8.0/Bg3Pak.dll'
$templateCache = @{}
function Read-TemplateParameters([string]$Template) {
    if ($templateCache.ContainsKey($Template)) { return $templateCache[$Template] }
    $result = [pscustomobject]@{ textures=@(); virtualTextures=@() }
    $relative = Join-Path $Workspace ("extracted/effects/$Template")
    if (Test-Path -LiteralPath $relative -PathType Leaf) {
        $textures = [Collections.Generic.List[object]]::new()
        $virtuals = [Collections.Generic.List[object]]::new()
        foreach ($line in (& dotnet $tool material-params $relative)) {
            $p = $line -split "`t"
            if ($p.Length -lt 5) { continue }
            if ($p[0] -eq 'Texture2DParameters' -and $p[1] -and $p[2]) {
                $textures.Add([pscustomobject]@{ param=$p[1]; id=$p[2]; enabled=($p[4] -eq 'True') })
            } elseif ($p[0] -eq 'VirtualTextureParameters' -and $p[1] -and $p[2] -and $p[4] -eq 'True') {
                $virtuals.Add([pscustomobject]@{ param=$p[1]; id=$p[2]; enabled=$true })
            }
        }
        $result = [pscustomobject]@{ textures=$textures; virtualTextures=$virtuals }
    }
    $templateCache[$Template] = $result
    return $result
}
foreach ($t in $requestRows) {
    $candidate_table = $t.candidate_table
    $expected_name = $t.expected_name
    $id = $t.id
    $record = $records[$id]
    $row = [ordered]@{
        origin=$t.kind
        id=$id
        expected_name=$expected_name
        table=''
        found=$false
        name=''
        template=''
        template_present=$false
        template_at=''
        maps=@()
        virtual=@()
    }
    if ($record) {
        $found++
        $b = $record.bank
        $row.found = $true
        $row.table = $tables[$record.table]
        $row.name = $b.name
        $row.template = $b.source
        $relative = "$Workspace/extracted/effects/$($b.source)".Replace('/','\')
        $row.template_present = Test-Path -LiteralPath $relative -PathType Leaf
        if ($row.template_present) { $row.template_at = "extracted/effects/$($b.source)" }
    }
    if ($record -and $row.table -eq ($candidate_table -replace '^Public/Shared/Content/Assets/Effects/','' -replace '/_merged.lsf$','')) {
        # expected table matches
    } elseif ($record) {
        $row['table_mismatch'] = $true
    }
    if ($record) {
        $b = $record.bank
        $templateParameters = Read-TemplateParameters $b.source
        # Rebuild the effective bindings in loader order: shader defaults first,
        # then enabled instance overrides. A disabled instance entry does not
        # remove a shader default, matching Resolve-StageMaterial.
        $effective = [ordered]@{}
        foreach ($tp in $templateParameters.textures) {
            $effective[$tp.param] = @{ id=$tp.id; origin='template' }
        }
        foreach ($tx in $b.textures) {
            if (-not $tx.enabled) { continue }
            $effective[$tx.param] = @{ id=$tx.id; origin='instance' }
        }
        $maps = [Collections.Generic.List[object]]::new()
        foreach ($slot in $effective.Keys) {
            $id = $effective[$slot].id
            $tt = $textureBanks[$id]
            $maps.Add([ordered]@{
                parameter=$slot; id=$id; origin=$effective[$slot].origin
                source=if($tt){$tt.source}else{''}; mapped=[bool]$tt
            })
        }
        $row.maps = $maps
        $virtuals = @($templateParameters.virtualTextures) + @($b.virtualTextures | Where-Object enabled)
        $row.virtual = @($virtuals | ForEach-Object { "$($_.param)=$($_.id)" } | Sort-Object -Unique)
    }
    $rows.Add([pscustomobject]$row)
}

$reportDir = Join-Path $Workspace 'manifests/stage-gap'
New-Item -ItemType Directory -Force -Path $reportDir | Out-Null
$rows | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath (Join-Path $reportDir 'materials-resolved.json') -Encoding UTF8
$csvRows = foreach ($r in $rows) {
    foreach ($m in $r.maps) {
        [pscustomobject][ordered]@{
            material_id=$r.id; name=$r.name; table=$r.table; template=$r.template; template_present=$r.template_present
            parameter=$m.parameter; binding_origin=$m.origin; texture_id=$m.id; texture_mapped=$m.mapped; texture_path=$m.source
        }
    }
    if (@($r.maps).Count -eq 0) {
        [pscustomobject][ordered]@{
            material_id=$r.id; name=$r.name; table=$r.table; template=$r.template; template_present=$r.template_present
            parameter=''; binding_origin=''; texture_id=''; texture_mapped=''; texture_path=''
        }
    }
}
$csvRows | Export-Csv -LiteralPath (Join-Path $reportDir 'materials-binding-map.csv') -NoTypeInformation -Encoding UTF8

Write-Output "Bank contents:"
foreach ($key in $bankCounts.Keys) { Write-Output "  $key : $($bankCounts[$key])" }
Write-Output "TextureBank ids: $($textureBanks.Count); VirtualTextureBank ids: $($virtualBanks.Count)"
Write-Output "Found $found / $($requestRows.Count) target instances (29 explicit + mesh-default bindings)"
foreach ($r in $rows) {
    Write-Output ''
    Write-Output ("{0} | {1} | table={2}" -f $r.id, $r.expected_name, $r.table)
    if (-not $r.found) { Write-Output '  NOT FOUND'; continue }
    Write-Output ("  name    = {0}" -f $r.name)
    Write-Output ("  template= {0} [present={1}]" -f $r.template, $r.template_present)
    if (@($r.virtual).Count) { Write-Output ("  virtual = {0}" -f (@($r.virtual) -join ',')) }
    if (@($r.maps).Count -eq 0) { Write-Output '  maps    = (none)' }
    foreach ($m in $r.maps) {
        Write-Output ("  map [{0}] {1} = {2} -> {3}" -f $m.origin, $m.parameter, $m.id, $(if($m.mapped){$m.source}else{'<not in texture table>'}))
    }
}
Write-Output ''
Write-Output ("unique templates = {0}" -f (@($rows | Where-Object found | Select-Object -ExpandProperty template -Unique).Count))
Write-Output ("unique enabled textures = {0}; mapped = {1}" -f (@($rows.maps | ForEach-Object { $_.id } | Sort-Object -Unique).Count), (@($rows.maps | Where-Object mapped | ForEach-Object { $_.id } | Sort-Object -Unique).Count))
Write-Output ("templates present = {0}/{1}" -f (@($rows | Where-Object template_present | ForEach-Object { $_.template } | Sort-Object -Unique).Count), (@($rows | ForEach-Object { $_.template } | Sort-Object -Unique).Count))
