# Milestone-4 overnight chain (docs/badania-m4.md). Run on the rank-0 host from the PowerShell window of the account
# "hpc", from the repo root:  .\scripts\night-m4.ps1
#   1. sweep-node.ps1 on all three hosts at once (local + two remote mpiexec jobs), then collect the sweep files
#   2. every campaign script given in -Campaigns, one after another (generated beforehand with
#      `uv run python -m qmap.experiments plan ...` in a window that has uv), then collect their remote files
# Progress goes to results\m4\night.log; each sweep's console output to results\m4\sweep_<ip>.txt.
param(
    [string]$Cluster = "data\cluster.json",
    [string]$NM = "192.168.66.0/255.255.255.0",
    [string[]]$RemoteHosts = @("192.168.66.2", "192.168.66.222"),
    [string[]]$Campaigns = @("run_m4_single.ps1", "run_v3_k0.ps1", "run_v3_k2.ps1", "run_v3_k4.ps1"),
    [switch]$SkipSweep,
    [switch]$SkipLocalSweep   # the rank-0 sweep was already run by hand (.\scripts\sweep-node.ps1); remote sweeps only
)

$ErrorActionPreference = "Continue"
$repo = Split-Path -Parent $PSScriptRoot
Set-Location $repo
New-Item -ItemType Directory -Force results\m4 | Out-Null
$log = Join-Path $repo "results\m4\night.log"
function Write-Log([string]$msg) {
    $line = "$(Get-Date -Format s) $msg"
    Write-Host $line
    Add-Content -Path $log -Value $line -Encoding UTF8
}

function Invoke-Collect([string]$path) {
    # collect-results.ps1 stops on the first error; one unreachable host must not end the night
    try { & .\scripts\collect-results.ps1 -Cluster $Cluster -Path $path; Write-Log "collected $path" }
    catch { Write-Log "collect $path failed: $_" }
}

function Get-CampaignOut([string]$script) {
    # the output root of a generated campaign script, from its "New-Item ... results\<dir>\..." lines
    $m = Select-String -Path $script -Pattern 'New-Item -ItemType Directory -Force (results\\[^\\]+)\\' | Select-Object -First 1
    if ($m) { return $m.Matches[0].Groups[1].Value }
    return $null
}

if (-not $SkipSweep) {
    Write-Log "sweep: start (local + $($RemoteHosts -join ', '))"
    $jobs = foreach ($ip in $RemoteHosts) {
        Start-Job -ArgumentList $ip, $NM, $repo -ScriptBlock {
            param($ip, $NM, $repo)
            Set-Location $repo
            mpiexec -timeout 14400 -genv MPICH_NETMASK $NM -hosts 1 $ip 1 powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sweep-node.ps1 *>&1 |
                Out-File -Encoding utf8 "results\m4\sweep_$ip.txt"
            "exit=$LASTEXITCODE"
        }
    }
    # local sweep in its own process: sweep-node.ps1 changes the culture and the environment of its session
    if (-not $SkipLocalSweep) {
        powershell -NoProfile -ExecutionPolicy Bypass -File scripts\sweep-node.ps1 *>&1 | Tee-Object -FilePath "results\m4\sweep_local.txt"
        Write-Log "sweep: local done (exit=$LASTEXITCODE)"
    }
    Write-Log "sweep: waiting for remote hosts"
    foreach ($j in $jobs) {
        $res = Receive-Job -Job $j -Wait
        Write-Log "sweep: remote job $($j.Id) finished: $($res | Select-Object -Last 1)"
        Remove-Job $j
    }
    Invoke-Collect "results\m4\sweep"
}

foreach ($c in $Campaigns) {
    if (-not (Test-Path $c)) { Write-Log "campaign: $c not found, skipped"; continue }
    Write-Log "campaign: $c start"
    & (Join-Path $repo $c)
    Set-Location $repo
    Write-Log "campaign: $c done"
    $out = Get-CampaignOut $c
    if ($out) { Invoke-Collect $out }
}
Write-Log "night: done"
