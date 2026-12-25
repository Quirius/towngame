param(
    [string]$Godot = 'C:\Dev\_scratch\TownGame_M0_tools_4_8\editor\Godot_v4.8-stable_win64_console.exe',
    [string[]]$Only = @()
)
# P11 verification. Follows verify_p10.ps1: every run uses a new, confirmed
# disposable user data directory (APPDATA, LOCALAPPDATA, TEMP, TMP and
# TOWNGAME_TEST_ROOT point into game/build/verify-<GUID>), so no real player
# save is ever listed, read or written. Runs every P1-P10 suite, the P11
# rules, persistence and UI suites, the separate create/reopen processes for
# P5-P11 (the P11 pair also makes a real scene-change round trip through the
# Challenges menu), the entry-point replay diagnostics (P4, P6, P7, P8, P9 and
# P10 and P11 pinned) and
# the independent Python references (P2/P3/P4 replays, P7 politics, P8 crises,
# P9 policies, P10 chronicle and score, P11 Legacy).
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
function Invoke-ColdPair([string]$Script, [string]$Prefix, [int]$Slots) {
    $created = Invoke-TownGameHeadless "$Prefix-create" @('--script', $Script, '--', 'create')
    $reopened = Invoke-TownGameHeadless "$Prefix-reopen" @('--script', $Script, '--', 'reopen')
    $reports = @($created -match '^Saved ')
    if ($reports.Count -ne $Slots -or ($reports -join ',') -cne (($reopened -match '^Saved ') -join ',')) {
        throw "$Prefix reports changed across processes"
    }
    if ((@($created -match '^legacy ') -join ',') -cne (@($reopened -match '^legacy ') -join ',')) {
        throw "$Prefix earlier saves changed across processes"
    }
    $counted = 0
    foreach ($run in @($created + $reopened) -match '^cold ') {
        if ($run -notmatch ': ([1-9]\d*) checks, 0 failures$') { throw "$Prefix cold checks incomplete: $run" }
        $counted += [int]$Matches[1]
        $run | Out-Host
    }
    if ($counted -eq 0 -or @(@($created + $reopened) -match '^cold ').Count -ne 2) { throw "$Prefix cold summaries missing" }
    $reports | Out-Host
    return $counted
}
function Compare-Reference([string]$Label, [string]$Script, [string]$Python, [int]$MinLines) {
    $godotLines = Invoke-TownGameHeadless $Label @('--script', $Script)
    $expected = @(python -I (Join-Path $game $Python) --quiet)
    if ($LASTEXITCODE -ne 0 -or $expected.Count -lt $MinLines) { throw "$Label Python reference failed" }
    foreach ($line in $expected) {
        if ($line -cnotin $godotLines) { throw "$Label reference differs: $line" }
    }
    return $expected[-1]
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
    $suites = @(Get-ChildItem -LiteralPath (Join-Path $game 'tests') -Filter 'test_*.gd' |
        Sort-Object { if ($_.Name.StartsWith('test_p11')) { 0 } elseif ($_.Name.StartsWith('test_p10')) { 1 } elseif ($_.Name.StartsWith('test_p9')) { 2 } elseif ($_.Name.StartsWith('test_p8')) { 3 } elseif ($_.Name.StartsWith('test_p7')) { 4 } elseif ($_.Name.StartsWith('test_p6')) { 5 } elseif ($_.Name.StartsWith('test_p5')) { 6 } else { 7 } }, Name)
    if ($Only.Count) {
        $suites = @($suites | Where-Object { $_.BaseName -in $Only })
        if ($suites.Count -ne $Only.Count) { throw 'Unmatched suite name' }
    } elseif ($suites.Count -lt 36) { throw 'Missing regression suites' }
    $total = 0
    foreach ($suite in $suites) {
        $lines = Invoke-TownGameHeadless $suite.BaseName @('--script', ('res://tests/' + $suite.Name))
        $result = @($lines -match '([1-9]\d*) checks, 0 failures$')
        if ($result.Count -ne 1 -or $result[0] -notmatch '([1-9]\d*) checks, 0 failures$') {
            throw "Missing passing summary for $suite"
        }
        $total += [int]$Matches[1]
        Write-Output $result[0]
        $lines | Where-Object { $_ -match '^P(5|6|7|8|9|10|11) .* replay SHA-256' } | Out-Host
    }
    Write-Output "$($suites.Count) suites, $total checks, 0 failures"
    $cold = 0
    # P5 first: its create step requires user data without any TownGame saves.
    if (-not $Only.Count -or 'test_p5_ui_flow' -in $Only) {
        $cold += Invoke-ColdPair 'res://tests/p5_cold_reopen.gd' 'cold-p5' 3
    }
    if (-not $Only.Count -or 'test_p6_ui_flow' -in $Only) {
        $cold += Invoke-ColdPair 'res://tests/p6_cold_reopen.gd' 'cold-p6' 2
    }
    if (-not $Only.Count -or 'test_p7_ui_flow' -in $Only) {
        $cold += Invoke-ColdPair 'res://tests/p7_cold_reopen.gd' 'cold-p7' 2
    }
    if (-not $Only.Count -or 'test_p8_ui_flow' -in $Only) {
        $cold += Invoke-ColdPair 'res://tests/p8_cold_reopen.gd' 'cold-p8' 2
    }
    if (-not $Only.Count -or 'test_p9_ui_flow' -in $Only) {
        $cold += Invoke-ColdPair 'res://tests/p9_cold_reopen.gd' 'cold-p9' 2
    }
    if (-not $Only.Count -or 'test_p10_ui_flow' -in $Only) {
        $cold += Invoke-ColdPair 'res://tests/p10_cold_reopen.gd' 'cold-p10' 2
    }
    if (-not $Only.Count -or 'test_p11_ui_flow' -in $Only) {
        $cold += Invoke-ColdPair 'res://tests/p11_cold_reopen.gd' 'cold-p11' 2
    }
    if ($cold -gt 0) { Write-Output "Separate create/reopen processes: $cold checks, 0 failures" }
    if (-not $Only.Count) {
        Invoke-TownGameHeadless 'startup' @('--quit-after','6') | Out-Null
        $cli = Invoke-TownGameHeadless 'diagnostic' @('--','--towngame-replay-diagnostic')
        if (-not ($cli -match 'MATCH \(bba281d0\)')) { throw 'Entry P4 diagnostic failed' }
        if (-not ($cli -match 'P6 seasonal replay: MATCH \(8c603b11')) { throw 'Entry P6 diagnostic failed' }
        if (-not ($cli -match 'P7 political replay: MATCH \(6dc7f959')) { throw 'Entry P7 diagnostic failed' }
        if (-not ($cli -match 'P8 crisis replay: MATCH \(dab0a490')) { throw 'Entry P8 diagnostic failed' }
        if (@($cli -match 'P9 policy replay: MATCH \(94650074\)').Count -ne 1) { throw 'Entry P9 diagnostic failed' }
        if (@($cli -match 'P10 chronicle replay: MATCH \(f4d1c061').Count -ne 1) { throw 'Entry P10 diagnostic failed' }
        # PINNED_SHA256 in app/p11_replay_diagnostic.gd is set from an
        # independently checked real run.
        $p11 = @($cli -match 'P11 legacy replay: MATCH \(b5e85ffa\)')
        if ($p11.Count -ne 1) { throw 'Entry P11 diagnostic failed' }
        if ($p11[0] -match '"sha256":"([0-9a-f]{64})"') { Write-Output "P11 legacy replay digest $($Matches[1])" }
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
    if (-not $Only.Count -or 'test_p7_rules' -in $Only) {
        $digest = Compare-Reference 'p7-reference' 'res://tests/run_p7_reference.gd' 'tests/reference/p7_politics_reference.py' 9
        Write-Output "P7 Python/Godot political reference match $digest"
    }
    if (-not $Only.Count -or 'test_p8_rules' -in $Only) {
        $digest = Compare-Reference 'p8-reference' 'res://tests/run_p8_reference.gd' 'tests/reference/p8_crises_reference.py' 14
        Write-Output "P8 Python/Godot crisis reference match $digest"
    }
    if (-not $Only.Count -or 'test_p9_rules' -in $Only) {
        $digest = Compare-Reference 'p9-reference' 'res://tests/run_p9_reference.gd' 'tests/reference/p9_policies_reference.py' 17
        Write-Output "P9 Python/Godot policy reference match $digest"
    }
    if (-not $Only.Count -or 'test_p10_rules' -in $Only) {
        $digest = Compare-Reference 'p10-reference' 'res://tests/run_p10_reference.gd' 'tests/reference/p10_chronicle_reference.py' 10
        Write-Output "P10 Python/Godot chronicle reference match $digest"
    }
    if (-not $Only.Count -or 'test_p11_rules' -in $Only) {
        # Independent P11 reference: the bonus table, a 36-month carry chain
        # through the real P4 simulation, the award table, the scripted
        # ledger through a real profile and the Legacy challenge path.
        $digest = Compare-Reference 'p11-reference' 'res://tests/run_p11_reference.gd' 'tests/reference/p11_legacy_reference.py' 70
        Write-Output "P11 Python/Godot Legacy reference match $digest"
    }
} finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
}
