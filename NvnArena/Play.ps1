param(
    [switch]$Check, [switch]$NoFX, [switch]$Quick, [switch]$Build, [switch]$BuildOnly,
    [switch]$Benchmark, [switch]$Expedition, [switch]$MarchAudit, [string]$UE = $env:UE_ROOT,
    [int]$Width = 1440, [int]$Height = 810
)
$ErrorActionPreference = 'Stop'
if ($MarchAudit -and !($Check -and $Expedition)) { throw 'Use -MarchAudit with -Check -Expedition' }
if ($Expedition -and ($Benchmark -or $Quick)) { throw 'Use -Expedition separately from -Quick or -Benchmark' }
if ($Benchmark) {
    if ($Quick -or $Check) { throw 'Use -Benchmark separately from -Quick or -Check' }
    $Width = 1920
    $Height = 1080
}
if (!$UE) {
    $UE = (Get-ItemProperty 'HKLM:\SOFTWARE\EpicGames\Unreal Engine\5.8' -ErrorAction SilentlyContinue).InstalledDirectory
    if (!$UE) { $UE = 'D:\software\epic\download\UE_5.8' }
}
$editor = Join-Path $UE 'Engine\Binaries\Win64\UnrealEditor.exe'
$project = Join-Path $PSScriptRoot 'NvnArena.uproject'
$plugin = Join-Path $PSScriptRoot 'Plugins\NvNMotion'
$logs = Join-Path $PSScriptRoot 'Saved\Logs'
foreach ($path in $editor,$project,"$PSScriptRoot\Content\Match.umap","$PSScriptRoot\Content\Motion\Native\DA_Warrior.uasset") {
    if (!(Test-Path -LiteralPath $path -PathType Leaf)) { throw "Missing $path" }
}
$data = Join-Path $PSScriptRoot 'Content\GameData'
foreach ($file in 'nvn_rules.json','nvn_mock.json','wardrobe_F.json','wardrobe_M.json','skill_cues.json') {
    if (!(Test-Path -LiteralPath "$data\$file" -PathType Leaf)) { throw "Missing $data\$file" }
}
$modules = @("$PSScriptRoot\Binaries\Win64\UnrealEditor-NvnArena.dll",
             "$plugin\Binaries\Win64\UnrealEditor-NvNMotion.dll",
             "$plugin\Binaries\Win64\UnrealEditor-NvNMotionGraph.dll")
$needsBuild = $Build -or $BuildOnly
foreach ($dll in $modules) {
    if (!(Test-Path -LiteralPath $dll)) { $needsBuild = $true }
}
if (!$needsBuild) {
    $inputs = Get-ChildItem -LiteralPath "$PSScriptRoot\Source","$plugin\Source" -Recurse -File
    $inputs += Get-Item -LiteralPath $project,"$plugin\NvNMotion.uplugin"
    foreach ($item in $inputs) {
        $index = 0
        if ($item.FullName.StartsWith($plugin)) {
            $index = 1
            if ($item.FullName -like '*\NvNMotionGraph\*') { $index = 2 }
        }
        if ($item.LastWriteTimeUtc -gt [IO.File]::GetLastWriteTimeUtc($modules[$index])) { $needsBuild = $true; break }
    }
}
if ($needsBuild) {
    Write-Host 'Building NvnArenaEditor...'
    & "$UE\Engine\Build\BatchFiles\Build.bat" NvnArenaEditor Win64 Development "-Project=$project" -WaitMutex -NoHotReloadFromIDE
    if ($LASTEXITCODE) { throw 'Editor build failed. Close the game and editor before recompiling.' }
}
if ($BuildOnly) { return }
New-Item -ItemType Directory -Force -Path $logs | Out-Null
$params = @('"' + $project + '"') + @('/Game/Match','-game','-NoSound','-NoSplash','-NoLiveCoding','-NoP4',
          '-windowed',"-ResX=$Width","-ResY=$Height",'-ForceRes','-NoVSync','-NoScreenMessages')
if ($NoFX) { $params += '-I1NoFX' }
if ($Expedition) {
    if (!(Test-Path -LiteralPath "$PSScriptRoot/Content/FirstPerson/Lvl_FirstPerson.umap")) {
        throw 'Missing island assets. Run Import-Island.ps1 once with the local island copy.'
    }
    $params[1] = '/Game/FirstPerson/Lvl_FirstPerson?game=/Script/NvnArena.ArenaMode'
    $params += '-NvnExpedition'
}
if ($Check -or $Benchmark) {
    $mode = if ($NoFX) { 'nofx' } else { 'check' }
    $tag = 'I1:'
    $test = '-I1Check'
    if ($Expedition) {
        $mode = 'island-check'
        $tag = 'S1:'
        $test = '-IslandCheck'
    }
    if ($Benchmark) {
        $mode = if ($NoFX) { 'S0-nofx' } else { 'S0-fx' }
        $tag = 'S0:'
        $test = '-NvnPerf'
    }
    $passes = @($mode)
    if ($MarchAudit) {
        $passes = @('march-audit')
        $params += '-MarchAudit'
        $tag = 'MarchAudit:'
    } elseif ($Expedition) { $passes += 'island-resume' }
    foreach ($pass in $passes) {
        $log = Join-Path $logs "$pass.log"
        $runArgs = $params + @('-RenderOffScreen','-Unattended',$test,('"-abslog=' + $log + '"'))
        if ($pass -eq 'island-resume') { $runArgs += '-IslandResumeCheck' }
        $proc = Start-Process $editor -WorkingDirectory $PSScriptRoot -ArgumentList $runArgs -WindowStyle Hidden -PassThru
        if (!$proc.WaitForExit(240000)) { throw "Test timed out. See $log" }
        Select-String -LiteralPath $log -SimpleMatch $tag | ForEach-Object { $_.Line }
        if ($proc.ExitCode -ne 0 -or !(Select-String -LiteralPath $log -SimpleMatch "$tag PASS" -Quiet)) {
            throw "Test failed. See $log"
        }
    }
    return
}
if ($Quick) { $params += '-I1Quick' }
$log = Join-Path $logs $(if ($Expedition) { 'island.log' } else { 'play.log' })
$params += ('"-abslog=' + $log + '"')
Write-Host "Loading NvN Arena. Log: $log"
$proc = Start-Process $editor -WorkingDirectory $PSScriptRoot -ArgumentList $params -PassThru
for ($n = 1; $n -le 120; $n++) {
    if ($proc.WaitForExit(1000)) {
        if ($proc.ExitCode -eq 0) { return }
        throw "Game exited with code $($proc.ExitCode). See $log"
    }
    $proc.Refresh()
    if ($proc.MainWindowHandle -and (Test-Path -LiteralPath $log) -and
        (Select-String -LiteralPath $log -SimpleMatch -Quiet 'Engine is initialized. Leaving FEngineLoop::Init()')) { return }
    if ($n % 10 -eq 0) { Write-Host "Loading... $n seconds" }
}
throw "Window not confirmed. Process $($proc.Id) is still running. See $log before launching again."
