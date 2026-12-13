# Per-node milestone-4 sweep: problem size x lookahead depth, population size, OpenMP threads (docs/badania-m4.md).
# Runs LOCALLY on one host, from anywhere (it changes to the repo root; -OutDir is relative to it). Remote launch from the
# rank-0 host, from the PowerShell of the account "hpc" (hosts by IP, see docs/kampania-iteracja-1.md):
#   mpiexec -timeout 14400 -genv MPICH_NETMASK $NM -hosts 1 <ip> 1 powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sweep-node.ps1
#
# Files written to <OutDir>\<COMPUTERNAME>\:
#   node.json                    hardware, driver, CUDA, OS, NIC, top CPU consumers at start
#   top_cpu_start.txt, top_cpu_end.txt   top 10 processes by CPU use (2 s window)
#   nvsmi.csv                    nvidia-smi samples every 500 ms for the whole script
#   sweep.csv                    one row per step, appended after every step (a crash keeps the partial results)
#   logs\<step>_r0.csv, <step>_summary.json   qmap_ga log and summary of every step
# Phases (-Phases, comma separated):
#   size     every instance x lookahead k x rep, population -SizePop, default threads
#   pop      -PopInstance, k in -PopLookaheads x population in -Pops x rep
#   threads  -ThreadsInstance, population -ThreadsPop, k = 0, -Threads (0 = all logical cores) x rep
# Seed = rep. Generation 0 (CUDA warm-up) is dropped from the means; one untimed warm-up run precedes the first step.
# TDR rule (as in bench-node.ps1): once a step shows one evaluation longer than 1.0 s, the larger k (size) or the larger
# populations (pop) are skipped (status "skipped").
param(
    [string]$OutDir = "results\m4\sweep",
    [string]$Phases = "size,pop,threads",
    [int]$Reps = 3,
    [int]$Generations = 20,
    [int]$SizePop = 16384,
    [string]$Lookaheads = "0,2,4,8,16",
    [string]$Instances = "qaoa_n8,qaoa_n12,qaoa_n16,qaoa_n20,qaoa_n24,qaoa_n26,qft_n8,qft_n12,qft_n16,qft_n20,qft_n24,qft_n27",
    [string]$PopInstance = "qft_n12",
    [string]$Pops = "4096,16384,65536,262144,1048576,4194304",
    [string]$PopLookaheads = "0,4",
    [string]$ThreadsInstance = "qft_n12",
    [int]$ThreadsPop = 262144,
    [string]$Threads = "1,2,4,8,16,0",
    [double]$MaxTime = 120
)

$ErrorActionPreference = "Continue"
. (Join-Path $PSScriptRoot "node-common.ps1")   # culture, $repo $hostName $exe $device $tdrLimitS, MPI env cleanup, helpers

function Split-Ints([string]$list) { @($list -split '[,\s]+' | Where-Object { $_ } | ForEach-Object { [int]$_ }) }

$nodeDir = "$OutDir\$hostName"
$logsDir = "$nodeDir\logs"
New-Item -ItemType Directory -Force (Join-Path $repo $logsDir) | Out-Null
$phaseList = @($Phases -split '[,\s]+' | Where-Object { $_ })

function Get-TwoQubitGates([string]$name) {
    # same gate set as qmap.instances.count_2q (cx, cz, cp, rzz, swap), one gate per line in our qasm files
    @(Select-String -Path (Join-Path $repo "data\instances\$name.qasm") -Pattern '^\s*(cx|cz|cp|rzz|swap)\b').Count
}

# ---------------------------------------------------------------- node description and background sampling
$topStart = Save-TopCpu "$nodeDir\top_cpu_start.txt"
$node = New-NodeDescription $topStart ([ordered]@{ script = "sweep-node.ps1"; phases = $phaseList; reps = $Reps; generations = $Generations })
Write-Text "$nodeDir\node.json" (($node | ConvertTo-Json -Depth 5) + "`n")
Write-Host "[node] $($node.cpu), $($node.gpu['name']), driver $($node.gpu['driver_version'])"
$smi = Start-NvSmiLog (Join-Path $repo "$nodeDir\nvsmi.csv")
if (-not $smi) { Write-Host "[warn] nvidia-smi logging did not start" }

# ---------------------------------------------------------------- result table (appended after every step)
$sweepFile = Join-Path $repo "$nodeDir\sweep.csv"
[System.IO.File]::WriteAllText($sweepFile, "host,phase,instance,cx,lookahead,pop,threads,rep,seed,start,end,generations,best,mean_gen_time_s,mean_eval_time_s,mean_ops_time_s,max_eval_time_s,evals_per_s,peak_rss_bytes,gpu_alloc_bytes,status`n", $utf8)

function Add-Row($phase, $instance, $cx, $k, $pop, $threads, $rep, $start, $end, $r) {
    $v = @($r.generations, $r.best, $r.mean_gen, $r.mean_eval, $r.mean_ops, $r.max_eval, $r.evals_per_s, $r.peak_rss_bytes, $r.gpu_alloc_bytes)
    $line = (@($hostName, $phase, $instance, $cx, $k, $pop, $threads, $rep, $rep, $start, $end) + $v + @($r.status)) -join ','
    [System.IO.File]::AppendAllText($sweepFile, "$line`n", $utf8)
}

$empty = [pscustomobject]@{ status = "skipped"; generations = ""; best = ""; mean_gen = ""; mean_eval = ""; mean_ops = ""
                            max_eval = ""; evals_per_s = ""; peak_rss_bytes = ""; gpu_alloc_bytes = "" }

# Runs the reps of one configuration; returns $true if any step was slow (TDR rule).
function Invoke-Config([string]$phase, [string]$instance, [int]$k, [int]$pop, [int]$threads, [bool]$skip) {
    $cx = Get-TwoQubitGates $instance
    $slow = $false
    foreach ($rep in 1..$Reps) {
        if ($skip) {
            Write-Host "[skip] $phase $instance k=$k pop=$pop threads=$threads rep=$rep (smaller step exceeded $tdrLimitS s per evaluation)"
            Add-Row $phase $instance $cx $k $pop $threads $rep "" "" $empty
            continue
        }
        Write-Host "[$phase] $instance cx=$cx k=$k pop=$pop threads=$threads rep=$rep"
        $start = & $stamp
        $r = Invoke-QmapStep "data\instances\$instance.qasm" $pop $Generations $MaxTime `
            "$logsDir\${phase}_${instance}_k${k}_p${pop}_t${threads}_s$rep.csv" $rep $threads $k
        Add-Row $phase $instance $cx $k $pop $threads $rep $start (& $stamp) $r
        if ($r.status -eq "slow") { $slow = $true }
    }
    return $slow
}

# ---------------------------------------------------------------- warm-up (untimed, discarded: laptop GPU boost clocks)
Write-Host "[warmup] qft_n12, 5 generations"
[void](Invoke-QmapStep "data\instances\qft_n12.qasm" $SizePop 5 $MaxTime "$logsDir\warmup.csv")

# ---------------------------------------------------------------- phases
if ($phaseList -contains "size") {
    $names = @($Instances -split '[,\s]+' | Where-Object { $_ })
    $byCx = $names | ForEach-Object { [pscustomobject]@{ name = $_; cx = (Get-TwoQubitGates $_) } } | Sort-Object cx, name
    $ks = Split-Ints $Lookaheads | Sort-Object
    foreach ($inst in $byCx) {
        $skip = $false
        foreach ($k in $ks) {
            if (Invoke-Config "size" $inst.name $k $SizePop 0 $skip) { $skip = $true }
        }
    }
}

if ($phaseList -contains "pop") {
    foreach ($k in (Split-Ints $PopLookaheads | Sort-Object)) {
        $skip = $false
        foreach ($pop in (Split-Ints $Pops | Sort-Object)) {
            if (Invoke-Config "pop" $PopInstance $k $pop 0 $skip) { $skip = $true }
        }
    }
}

if ($phaseList -contains "threads") {
    foreach ($t in (Split-Ints $Threads)) {
        [void](Invoke-Config "threads" $ThreadsInstance 0 $ThreadsPop $t $false)
    }
}

# ---------------------------------------------------------------- finish
if ($smi -and -not $smi.HasExited) { Stop-Process -Id $smi.Id -Force -ErrorAction SilentlyContinue }
[void](Save-TopCpu "$nodeDir\top_cpu_end.txt")
Write-Host "[done] results in $nodeDir (sweep.csv, node.json, nvsmi.csv, logs\)"
exit 0
