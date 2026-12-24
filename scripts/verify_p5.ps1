param(
    [string]$Godot = 'C:\Dev\_scratch\TownGame_M0_tools_4_8\editor\Godot_v4.8-stable_win64_console.exe',
    [string[]]$Only = @()
)
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$game = Join-Path $root 'game'
$testDir = Join-Path $game ('build\verify-' + [guid]::NewGuid().ToString('N'))
$previous = @{}
foreach ($name in 'APPDATA','LOCALAPPDATA','TEMP','TMP','TOWNGAME_TEST_ROOT') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
function Invoke-TownGameHeadless([string]$Label, [string[]]$Options) {
    $log = Join-Path $testDir ($Label + '.log')
    $output = & $Godot --headless --path $game --log-file $log @Options 2>&1
    $code = $LASTEXITCODE
    $lines = @($output | ForEach-Object { "$_" })
    if ($code -ne 0 -or ($lines -match 'SCRIPT ERROR|Parse Error|^ERROR:|^FAIL:')) {
        $lines | Select-Object -First 70 | Out-Host
        throw "$Label failed ($code). See $log"
    }
    return $lines
}
try {
    New-Item -ItemType Directory -Path $testDir | Out-Null
    New-Item -ItemType File -Path (Join-Path $testDir '.gdignore') | Out-Null
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $testDir, 'Process')
    }
    $probe = Invoke-TownGameHeadless 'isolation' @('--script','res://tests/p5_verify_directory.gd')
    if (-not ($probe -match 'Disposable user data confirmed')) { throw 'User data probe failed' }
    $probe | Out-Host
    Invoke-TownGameHeadless 'import' @('--import','--quit') | Out-Null
    Write-Output 'Headless import passed'
    $suites = @(Get-ChildItem -LiteralPath (Join-Path $game 'tests') -Filter 'test_*.gd' | Sort-Object { if ($_.Name.StartsWith("test_p5")) { 0 } else { 1 } }, Name)
    if ($Only.Count) {
        $suites = @($suites | Where-Object { $_.BaseName -in $Only })
        if ($suites.Count -ne $Only.Count) { throw 'Unmatched suite name' }
    } elseif ($suites.Count -lt 18) { throw 'Missing regression suites' }
    $total = 0
    foreach ($suite in $suites) {
        $lines = Invoke-TownGameHeadless $suite.BaseName @('--script', ('res://tests/' + $suite.Name))
        $result = @($lines -match '([1-9]\d*) checks, 0 failures$')
        if ($result.Count -ne 1 -or $result[0] -notmatch '([1-9]\d*) checks, 0 failures$') {
            throw "Missing passing summary for $suite"
        }
        $total += [int]$Matches[1]
        Write-Output $result[0]
        $lines | Where-Object { $_ -match "^P5 .* replay SHA-256" } | Out-Host
    }
    Write-Output "$($suites.Count) suites, $total checks, 0 failures"
    if (-not $Only.Count -or 'test_p5_ui_flow' -in $Only) {
        $created = Invoke-TownGameHeadless 'cold-create' @('--script','res://tests/p5_cold_reopen.gd','--','create')
        $reopened = Invoke-TownGameHeadless 'cold-reopen' @('--script','res://tests/p5_cold_reopen.gd','--','reopen')
        $reports = @($created -match '^Saved ')
        if ($reports.Count -ne 3 -or ($reports -join ',') -cne (($reopened -match '^Saved ') -join ',')) {
            throw 'Reports changed across processes'
        }
        foreach ($run in @($created + $reopened) -match '^cold ') { Write-Output $run }
        if (-not ($created -match '^cold create: [1-9]\d* checks, 0 failures$') -or
            -not ($reopened -match '^cold reopen: [1-9]\d* checks, 0 failures$')) { throw 'Cold checks incomplete' }
        $reports | Out-Host
    }
    if (-not $Only.Count) {
        Invoke-TownGameHeadless 'startup' @('--quit-after','6') | Out-Null
        $cli = Invoke-TownGameHeadless 'diagnostic' @('--','--towngame-replay-diagnostic')
        if (-not ($cli -match 'MATCH \(bba281d0\)')) { throw 'Entry diagnostic failed' }
        $cli | Where-Object { $_ -match 'diagnostic' } | Out-Host
        $pins = @{
            'p2' = 'ef4ea62c4020e96169c9d3dd4bb633672ff05202b1b00e1a1e7e4dc0eacabe5b'
            'p3' = 'd5c118ee2278f8bc69d9bfc8744f67d5aab24e3bfd7cf3b04bbdbbe564a60a22'
        }
        foreach ($version in $pins.Keys) {
            $ref = @(python -I (Join-Path $game "tests/reference/${version}_replay_reference.py") --quiet)
            if ($LASTEXITCODE -ne 0 -or $ref[-1] -cne $pins[$version]) { throw "$version Python reference failed" }
            Write-Output "$version Python replay match $($ref[-1])"
        }
        $replay = Invoke-TownGameHeadless 'replay' @('--script','res://tests/run_p4_replay.gd')
        $reference = @(python -I (Join-Path $game 'tests/reference/p4_replay_reference.py') --quiet)
        if ($LASTEXITCODE -ne 0 -or $reference.Count -ne 3) { throw 'Python reference failed' }
        foreach ($line in $reference) {
            if ($line -cnotin $replay) { throw 'Replay coverage, state or digest differs' }
        }
        Write-Output "P4 Python/Godot coverage, state and SHA-256 match $($reference[-1])"
    }
} finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
}
