# Shared helpers of the per-node measurement scripts (bench-node.ps1, sweep-node.ps1). Dot-source it:
#   . (Join-Path $PSScriptRoot "node-common.ps1")
# On load it: sets the invariant culture, changes to the repo root, defines $repo $hostName $exe $device $tdrLimitS $utf8,
# and removes the MPI job variables inherited from mpiexec ($removed). Functions below use these script variables.

# Polish Windows formats numbers as "0,0123" and dates as "2026.11.22", which breaks the CSV and its parsers.
[System.Threading.Thread]::CurrentThread.CurrentCulture = [System.Globalization.CultureInfo]::InvariantCulture
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo
$hostName = $env:COMPUTERNAME
$exe = Join-Path $repo "build\Release\qmap_ga.exe"
$device = "data\devices\falcon27.json"
$tdrLimitS = 1.0
$utf8 = New-Object System.Text.UTF8Encoding($false)

function Write-Text([string]$path, [string]$text) {
    [System.IO.File]::WriteAllText((Join-Path $repo $path), $text, $utf8)
}

# When started by mpiexec this process inherits the MPI job environment; qmap_ga would then try to join that job
# instead of running as an MPI singleton. Remove it (MS-MPI/PMI variables of the parent job).
$removed = @()
foreach ($e in (Get-ChildItem Env:)) {
    if ($e.Name -match '^(PMI_|MPIEXEC_|MPICH_)' -or
        ($e.Name -match '^MSMPI_' -and $e.Name -notmatch '^MSMPI_(BIN|INC|LIB32|LIB64)$')) {
        Remove-Item "Env:$($e.Name)" -ErrorAction SilentlyContinue
        $removed += $e.Name
    }
}
Write-Host "[env] removed MPI job variables: $($removed -join ', ')"

function Get-TopCpu {
    # CPU share of the whole machine over a 2 s window, top 10 processes.
    $logical = [Environment]::ProcessorCount
    $a = @{}
    foreach ($p in (Get-Process)) { $a[$p.Id] = [double]($p.CPU) }
    Start-Sleep -Seconds 2
    $rows = foreach ($p in (Get-Process)) {
        $before = 0.0
        if ($a.ContainsKey($p.Id)) { $before = $a[$p.Id] }
        [pscustomobject]@{
            name = $p.ProcessName
            id = $p.Id
            cpu_percent_of_total = [math]::Round((([double]($p.CPU) - $before) / 2.0) / $logical * 100.0, 2)
            cpu_seconds_total = [math]::Round([double]($p.CPU), 1)
        }
    }
    $rows | Sort-Object cpu_percent_of_total -Descending | Select-Object -First 10
}

# $path is relative to the repo root; returns the top list (for the node description).
function Save-TopCpu([string]$path) {
    $top = Get-TopCpu
    Write-Text $path (($top | Format-Table -AutoSize | Out-String))
    return $top
}

# Node description (hardware, driver, CUDA, OS, NIC). $extra: ordered hashtable of script-specific fields,
# inserted before the top-CPU snapshot $topStart.
function New-NodeDescription($topStart, $extra) {
    $cpu = Get-CimInstance Win32_Processor | Select-Object -First 1
    $sys = Get-CimInstance Win32_ComputerSystem
    $os = Get-CimInstance Win32_OperatingSystem
    $gpuFields = "name,memory.total,driver_version,pcie.link.gen.max,pcie.link.gen.current,pcie.link.width.max,pcie.link.width.current,clocks.max.sm,power.limit"
    $gpu = @{}
    try {
        $line = (& nvidia-smi -i 0 "--query-gpu=$gpuFields" --format=csv,noheader,nounits 2>&1 | Select-Object -First 1)
        $vals = $line -split ',' | ForEach-Object { $_.Trim() }
        $keys = $gpuFields -split ','
        for ($i = 0; $i -lt $keys.Count -and $i -lt $vals.Count; $i++) { $gpu[$keys[$i]] = $vals[$i] }
    } catch { Write-Host "[warn] nvidia-smi query failed: $_" }

    $nvcc = (Get-Command nvcc -ErrorAction SilentlyContinue)
    $nvccPath = if ($nvcc) { $nvcc.Source } elseif ($env:CUDA_PATH) { Join-Path $env:CUDA_PATH "bin\nvcc.exe" } else { "" }
    $nvccRelease = ""
    if ($nvccPath -and (Test-Path $nvccPath)) {
        $nvccRelease = (& $nvccPath --version 2>&1 | Select-String 'release' | Select-Object -First 1).ToString().Trim()
    }

    # the NIC that carries the 192.168.66.0/24 cluster network
    $nic = $null
    $ip = Get-NetIPAddress -AddressFamily IPv4 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -like '192.168.66.*' } | Select-Object -First 1
    if ($ip) { $nic = Get-NetAdapter -InterfaceIndex $ip.InterfaceIndex -ErrorAction SilentlyContinue }

    $node = [ordered]@{
        hostname = $hostName
        cpu = $cpu.Name.Trim()
        cpu_cores = $cpu.NumberOfCores
        cpu_threads = $cpu.NumberOfLogicalProcessors
        ram_gb = [math]::Round($sys.TotalPhysicalMemory / 1GB, 1)
        gpu = $gpu
        os = "$($os.Caption) $($os.Version) build $($os.BuildNumber)"
        nic = if ($nic) { [ordered]@{ name = $nic.Name; description = $nic.InterfaceDescription; link_speed = $nic.LinkSpeed; ip = $ip.IPAddress } } else { $null }
        nvcc = $nvccRelease
    }
    foreach ($k in $extra.Keys) { $node[$k] = $extra[$k] }
    $node["top_cpu_at_start"] = @($topStart)
    $node["mpi_env_removed"] = $removed
    $node["started"] = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    return $node
}

# Background nvidia-smi sampling every 500 ms; $file must be a fully expanded absolute path.
function Start-NvSmiLog([string]$file) {
    foreach ($reasons in @("clocks_throttle_reasons.active", "clocks_event_reasons.active")) {
        $q = "timestamp,temperature.gpu,clocks.sm,clocks.mem,power.draw,utilization.gpu,pstate,$reasons"
        $p = Start-Process -FilePath "nvidia-smi" -PassThru -WindowStyle Hidden -ArgumentList @(
            "--query-gpu=$q", "--format=csv", "-lms", "500", "-f", $file)
        Start-Sleep -Milliseconds 1500
        if (-not $p.HasExited) { return $p }   # the driver knows this field name
    }
    return $null
}

$stamp = { (Get-Date).ToString("yyyy/MM/dd HH:mm:ss.fff") }

# One qmap_ga run (single island). $logBase is relative to the repo root; qmap_ga appends _r0 to it and the summary goes
# to <logBase without .csv>_summary.json. Generation 0 (CUDA warm-up) is dropped from the means. Returns an object with
# status (ok | slow: one evaluation longer than $tdrLimitS | failed) and empty strings for the values of a failed run.
function Invoke-QmapStep([string]$qasm, [int]$pop, [int]$generations, [double]$maxTime, [string]$logBase,
                         [int]$seed = 1, [int]$threads = 0, [int]$lookahead = 0) {
    $log = Join-Path $repo ($logBase -replace '\.csv$', '_r0.csv')   # qmap_ga appends _r<rank> to --log
    $summary = Join-Path $repo ($logBase -replace '\.csv$', '_summary.json')
    $r = [ordered]@{ status = "ok"; generations = ""; best = ""; mean_gen = ""; mean_eval = ""; mean_ops = ""
                     max_eval = ""; evals_per_s = ""; peak_rss_bytes = ""; gpu_alloc_bytes = "" }
    try {
        foreach ($f in @($log, $summary)) { if (Test-Path $f) { Remove-Item $f -Force } }
        $qargs = @("--instance", $qasm, "--device", $device, "--pop", $pop, "--generations", $generations,
                  "--max-time", $maxTime, "--seed", $seed, "--log", (Join-Path $repo $logBase), "--summary", $summary)
        if ($threads -gt 0) { $qargs += @("--threads", $threads) }       # 0 = qmap_ga default (all cores)
        if ($lookahead -gt 0) { $qargs += @("--lookahead", $lookahead) }  # 0 = greedy router, flag omitted
        & $exe @qargs | Out-Host
        if ($LASTEXITCODE -ne 0) { throw "qmap_ga exit code $LASTEXITCODE" }
        $rows = @(Import-Csv $log | Where-Object { [int]$_.generation -ge 1 })   # generation 0 includes CUDA warm-up
        if ($rows.Count -eq 0) { throw "no generations logged" }
        $last = $rows[-1]
        $avg = { param($col) ($rows | ForEach-Object { [double]$_.$col } | Measure-Object -Average).Average }
        $r.generations = $last.generation
        $r.best = $last.best
        $r.mean_gen = "{0:F6}" -f (& $avg "gen_time_s")
        $r.mean_eval = "{0:F6}" -f (& $avg "eval_time_s")
        $r.mean_ops = "{0:F6}" -f (& $avg "ops_time_s")
        $maxEval = ($rows | ForEach-Object { [double]$_.eval_time_s } | Measure-Object -Maximum).Maximum
        $r.max_eval = "{0:F6}" -f $maxEval
        $r.evals_per_s = $last.evals_per_s
        if (Test-Path $summary) {
            $s = Get-Content -Raw -Encoding UTF8 $summary | ConvertFrom-Json
            $r.peak_rss_bytes = $s.peak_rss_bytes
            $r.gpu_alloc_bytes = $s.gpu_alloc_bytes
        }
        if ($maxEval -gt $tdrLimitS) { $r.status = "slow" }
    } catch {
        Write-Host "[warn] qmap_ga pop=$pop failed: $_"
        $r = [ordered]@{ status = "failed"; generations = ""; best = ""; mean_gen = ""; mean_eval = ""; mean_ops = ""
                         max_eval = ""; evals_per_s = ""; peak_rss_bytes = ""; gpu_alloc_bytes = "" }
    }
    return [pscustomobject]$r
}
