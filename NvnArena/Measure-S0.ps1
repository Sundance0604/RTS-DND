param([string]$Directory = "$PSScriptRoot/Saved/Tests")
$ErrorActionPreference = 'Stop'
function Get-Percentile([double[]]$Values, [double]$P) {
    [Array]::Sort($Values)
    [Math]::Round($Values[[Math]::Max(0, [int][Math]::Ceiling($P * $Values.Length) - 1)], 3)
}
$reference = (Get-FileHash "$Directory/S0-fx-events.txt").Hash
if ((Get-FileHash "$Directory/S0-nofx-events.txt").Hash -ne $reference) {
    throw "S0 event streams differ"
}
foreach ($mode in 'fx','nofx') {
    $rows = Import-Csv "$Directory/S0-$mode.csv"
    $log = "$Directory/S0-$mode.log"
    if (!(Test-Path -LiteralPath $log)) { $log = "$Directory/../Logs/S0-$mode.log" }
    $steps = @(Select-String -LiteralPath $log -Pattern 'S0: steps=360 rules_p95=([0-9.]+)' |
        ForEach-Object { [double]$_.Matches[0].Groups[1].Value })
    if ($steps.Count -ne 6) { throw "Expected six complete 360-step runs in $log" }
    $index = 0
    foreach ($size in 3,8) {
        foreach ($run in 1..3) {
            $all = @($rows | Where-Object { $_.size -eq $size -and $_.run -eq $run })
            $valid = @($all | Where-Object { [int]$_.frame -gt 1 })
            if (!$valid.Count -or [int]$all[-1].step -ne 360) { throw "Incomplete $mode $size $run" }
            $worst = $valid | Sort-Object { [double]$_.wall_ms } -Descending | Select-Object -First 1
            $cast = @($all | Where-Object first_cast -eq '1')
            if ($cast.Count -ne 1) { throw "Missing first cast marker $mode $size $run" }
            [pscustomobject]@{
                FX = $mode
                Size = $size
                Run = $run
                Frames = $valid.Count
                Enter = $all[0].spawn_ms
                P50 = Get-Percentile $valid.wall_ms .50
                P95 = Get-Percentile $valid.wall_ms .95
                P99 = Get-Percentile $valid.wall_ms .99
                Worst = $worst.wall_ms
                WorstFrame = $worst.frame
                Over50 = @($valid | Where-Object { [double]$_.wall_ms -gt 50 }).Count
                TickP95 = Get-Percentile $valid.tick_ms .95
                StepP95 = $steps[$index]
                GPUP95 = Get-Percentile $valid.gpu_ms .95
                StepsMax = Get-Percentile $all.steps 1
                Ram = Get-Percentile $all.ram_mib 1
                Vram = Get-Percentile $all.vram_mib 1
                BudgetMin = Get-Percentile $all.budget_mib 0
                FirstCastFrame = $cast[0].frame
                CastTick = $cast[0].tick_ms
                CastInterval = $all[[int]$cast[0].frame].wall_ms
            }
            $index++
        }
    }
}
