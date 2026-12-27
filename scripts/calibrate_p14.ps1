param(
    [string]$Godot = 'C:\Dev\_scratch\TownGame_M0_tools_4_8\editor\Godot_v4.8-stable_win64_console.exe',
    [int]$Months = 240,
    [string]$Seeds = '1250,1251,1252,1300,1301,1302',
    [string]$Strategies = 'naive,taxfarm_closed,adaptive,max_legacy',
    [string]$Production = 'production,processing'
)
# Headless fixed-seed P14 calibration through the real P13 and P14 resolvers
# (tests/run_p14_calibration.gd): the 24 paired no-production runs (four P13
# strategies x six seeds; every month P13 and P14 must be identical without
# the versioned wrapper) and the production-aware and raw-import processing
# runs. Runs in a new disposable user data directory (the same isolation as
# verify_p14.ps1; no player save is read or written). Writes
# game/build/p14-calibration-<GUID>/calibration.log and the JSON report
# p14_calibration.json next to it, and prints the per-run and summary lines.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$game = Join-Path $root 'game'
$outDir = Join-Path $game ('build\p14-calibration-' + [guid]::NewGuid().ToString('N'))
$testDir = Join-Path $outDir 'verify-calibration'
$previous = @{}
foreach ($name in 'APPDATA','LOCALAPPDATA','TEMP','TMP','TOWNGAME_TEST_ROOT') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
try {
    New-Item -ItemType Directory -Path $testDir | Out-Null
    New-Item -ItemType File -Path (Join-Path $outDir '.gdignore') | Out-Null
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $testDir, 'Process')
    }
    $log = Join-Path $outDir 'calibration.log'
    & $Godot --headless --path $game --import --quit | Out-Null
    $output = & $Godot --headless --path $game --log-file $log --script res://tests/run_p14_calibration.gd -- "--months=$Months" "--seeds=$Seeds" "--strategies=$Strategies" "--production=$Production" 2>&1
    $code = $LASTEXITCODE
    $lines = @($output | ForEach-Object { "$_" })
    $lines | Where-Object { $_ -match '^calibration|SCRIPT ERROR|Parse Error|^ERROR:' } | Out-Host
    $report = Get-ChildItem -LiteralPath $testDir -Recurse -Filter 'p14_calibration.json' | Select-Object -First 1
    if ($report) { Copy-Item -LiteralPath $report.FullName -Destination (Join-Path $outDir 'p14_calibration.json') }
    if ($code -ne 0 -or -not ($lines -match '^calibration: \d+ runs, 0 failures$')) { throw "Calibration failed ($code). See $log" }
    $pairs = @($lines -match '^calibration summary pairs=(\d+) identical=(\d+) ')
    if ($pairs.Count -ne 1 -or $pairs[0] -notmatch 'pairs=(\d+) identical=(\d+) ' -or $Matches[1] -ne $Matches[2]) {
        throw "Paired no-production runs are not all identical. See $log"
    }
    Write-Output "Calibration log: $log"
    Write-Output "Calibration report: $(Join-Path $outDir 'p14_calibration.json')"
} finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
}
