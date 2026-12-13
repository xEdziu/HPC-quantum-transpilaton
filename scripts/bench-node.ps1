# Per-node GPU benchmark: hardware description, population-size sweep and a sustained run (thermal check).
# Runs LOCALLY on one host, from anywhere (it changes to the repo root; -OutDir is relative to it). Remote launch from the rank-0 host,
# from the PowerShell of the account "hpc" (hosts by IP, see docs/kampania-iteracja-1.md):
#   mpiexec -timeout 900 -genv MPICH_NETMASK $NM -hosts 1 <ip> 1 powershell -NoProfile -ExecutionPolicy Bypass -File scripts\bench-node.ps1 -Instance qft_n12 -OutDir results\bench
#
# Files written to -OutDir (all prefixed with the host name):
#   bench_<host>_node.json       hardware, driver, CUDA, OS, NIC, top CPU consumers at start
#   bench_<host>_top_cpu_*.txt   top 10 processes by CPU use (2 s window) at start and at end
#   nvsmi_<host>.csv             nvidia-smi samples every 500 ms for the whole script
#   bench_<host>_pop<P>_r0.csv   qmap_ga per-generation log of the sweep step with population P
#   bench_<host>_pop<P>_summary.json  qmap_ga summary of that step (peak RSS and GPU allocation are read from it)
#   bench_<host>_sweep.csv       one row per step (sweep and sustain): timestamps, times, throughput, status
#   bench_<host>_sustain_r0.csv  qmap_ga log of the sustained run
# Sweep rule (Windows TDR safety): once a step shows one evaluation (eval_time_s) longer than 1.0 s, all larger
# populations are skipped. The sustained run uses -SustainPop (default: the cluster pop of this host).
param(
    [string]$Instance = "qft_n12",
    [string]$OutDir = "results\bench",
    [int]$SustainPop = 262144,
    [int]$SustainSeconds = 120
)

$ErrorActionPreference = "Continue"
. (Join-Path $PSScriptRoot "node-common.ps1")   # culture, $repo $hostName $exe $device $tdrLimitS, MPI env cleanup, helpers
$qasm = "data\instances\$Instance.qasm"
$pops = @(4096, 16384, 65536, 262144, 1048576, 4194304)
New-Item -ItemType Directory -Force $OutDir | Out-Null

# ---------------------------------------------------------------- node description
$topStart = Save-TopCpu "$OutDir\bench_${hostName}_top_cpu_start.txt"
$node = New-NodeDescription $topStart ([ordered]@{ instance = $Instance; sustain_pop = $SustainPop })
Write-Text "$OutDir\bench_${hostName}_node.json" (($node | ConvertTo-Json -Depth 5) + "`n")
Write-Host "[node] $($node.cpu), $($node.gpu['name']), driver $($node.gpu['driver_version'])"

# ---------------------------------------------------------------- background nvidia-smi sampling
$smi = Start-NvSmiLog (Join-Path $repo "$OutDir\nvsmi_$hostName.csv")
if (-not $smi) { Write-Host "[warn] nvidia-smi logging did not start" }

# ---------------------------------------------------------------- qmap_ga steps
$sweep = New-Object System.Collections.Generic.List[string]
$sweep.Add("phase,pop,start,end,generations,best,mean_gen_time_s,mean_eval_time_s,max_eval_time_s,evals_per_s,status")

function Invoke-Step([string]$phase, [int]$pop, [int]$generations, [double]$maxTime, [string]$logBase) {
    $start = & $stamp
    $r = Invoke-QmapStep $qasm $pop $generations $maxTime $logBase
    $end = & $stamp
    $row = @($r.generations, $r.best, $r.mean_gen, $r.mean_eval, $r.max_eval, $r.evals_per_s) -join ','
    $sweep.Add("$phase,$pop,$start,$end,$row,$($r.status)")
    return $r.status
}

$skipRest = $false
foreach ($pop in $pops) {
    if ($skipRest) {
        $sweep.Add("sweep,$pop,,,,,,,,,skipped")
        Write-Host "[skip] pop=$pop (a smaller population exceeded $tdrLimitS s per evaluation)"
        continue
    }
    Write-Host "[sweep] pop=$pop"
    $status = Invoke-Step "sweep" $pop 30 120 "$OutDir\bench_${hostName}_pop$pop.csv"
    if ($status -eq "slow") { $skipRest = $true }
}

Write-Host "[sustain] pop=$SustainPop for $SustainSeconds s"
[void](Invoke-Step "sustain" $SustainPop 100000000 $SustainSeconds "$OutDir\bench_${hostName}_sustain.csv")

# ---------------------------------------------------------------- finish
if ($smi -and -not $smi.HasExited) { Stop-Process -Id $smi.Id -Force -ErrorAction SilentlyContinue }
Write-Text "$OutDir\bench_${hostName}_sweep.csv" (($sweep -join "`n") + "`n")
[void](Save-TopCpu "end")
Write-Host "[done] results in $OutDir (bench_${hostName}_*, nvsmi_${hostName}.csv)"
exit 0
