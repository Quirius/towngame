param(
    [string]$Godot = 'C:\Dev\_scratch\TownGame_M0_tools_4_8\editor\Godot_v4.8-stable_win64_console.exe',
    [string[]]$Only = @(),
    # Also run the windowed native layout probes (P12-P17) at 1280x590, 1600x900 and POCO 2772x1280 with insets, plus the P17 card dialog at a narrow 960x600 x1.5 (needs a GPU window).
    [switch]$Native,
    # Also run the headless fixed-seed P16 calibration (24 paired neutral P15 runs plus every region; several minutes).
    [switch]$Calibrate,
    [int]$CalibrationMonths = 240,
    # Also run the P15 calibration (tests/run_p15_calibration.gd) as before.
    [switch]$CalibrateP15
)
# P18 verification. Retains every P17 suite, cold check, replay pin and reference. Every
# run uses a new, confirmed disposable user data directory (APPDATA,
# LOCALAPPDATA, TEMP, TMP and TOWNGAME_TEST_ROOT point into
# game/build/verify-<GUID>), so no real player save is ever listed, read or
# written. Runs every P1-P16 suite and the P17 cards, rules, persistence,
# controller and UI suites, the separate create/reopen processes for P5-P17
# (P17: saved file names, claimed cards, waiting offer and last Seal report
# compared across processes), the entry-point replay diagnostics (P4, P6-P16
# pinned; P16 429063c2; P17 825aaa8b pinned),
# the independent Python references (P2/P3/P4 replays, P7 politics ... P16
# geography, P17 cards 3aa51440 verified in Stage A) and, with -Native, the
# P12-P17 layout probes.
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
function Invoke-TownGameWindowed([string]$Label, [string[]]$Options) {
    $log = Join-Path $testDir ($Label + '.log')
    $output = & $Godot --path $game --position -4000,-4000 --resolution 320x200 --log-file $log @Options 2>&1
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
    if ((@($created -match '^region ') -join ',') -cne (@($reopened -match '^region ') -join ',')) {
        throw "$Prefix region changed across processes"
    }
    # P17: the saved file names, claimed cards, waiting offer and last Seal
    # report of each slot must be printed identically by both processes.
    $cardLines = @($created -match '^p(17|18) (files|cards|offer|report) ')
    if ((($cardLines -join "`n") -cne (@($reopened -match '^p(17|18) (files|cards|offer|report) ') -join "`n"))) {
        throw "$Prefix saved files, cards, offer or report changed across processes"
    }
    if ($Prefix -in @('cold-p17','cold-p18') -and $cardLines.Count -ne 4 * $Slots) { throw "$Prefix card lines missing" }
    $counted = 0
    foreach ($run in @($created + $reopened) -match '^cold ') {
        if ($run -notmatch ': ([1-9]\d*) checks, 0 failures$') { throw "$Prefix cold checks incomplete: $run" }
        $counted += [int]$Matches[1]
        $run | Out-Host
    }
    if ($counted -eq 0 -or @(@($created + $reopened) -match '^cold ').Count -ne 2) { throw "$Prefix cold summaries missing" }
    $reports | Out-Host
    $cardLines | Out-Host
    @($created + $reopened) -match '^p(17|18) route ' | Out-Host
    return $counted
}
function Compare-Reference([string]$Label, [string]$Script, [string]$Python, [int]$MinLines) {
    $godotLines = Invoke-TownGameHeadless $Label @('--script', $Script)
    $expected = @(python -I (Join-Path $game $Python) --quiet)
    if ($LASTEXITCODE -ne 0 -or $expected.Count -lt $MinLines) { throw "$Label Python reference failed" }
    foreach ($line in $expected) {
        if ($line -cnotin $godotLines) { throw "$Label reference differs: $line" }
    }
    if ($Label -eq 'p18-reference') {
        $actual = @($godotLines | Where-Object { $_ -ne '' -and $_ -notmatch '^Godot Engine' })
        if ($actual.Count -ne $expected.Count -or ($actual -join "`n") -cne ($expected -join "`n")) { throw 'P18 exact ordered reference differs' }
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
        Sort-Object { if ($_.Name.StartsWith('test_p18')) { -1 } elseif ($_.Name.StartsWith('test_p17')) { 0 } elseif ($_.Name.StartsWith('test_p16')) { 1 } elseif ($_.Name.StartsWith('test_p15')) { 2 } elseif ($_.Name.StartsWith('test_p14')) { 3 } elseif ($_.Name.StartsWith('test_p13')) { 4 } elseif ($_.Name.StartsWith('test_p12')) { 5 } elseif ($_.Name.StartsWith('test_p11')) { 6 } elseif ($_.Name.StartsWith('test_p10')) { 7 } elseif ($_.Name.StartsWith('test_p9')) { 8 } elseif ($_.Name.StartsWith('test_p8')) { 9 } elseif ($_.Name.StartsWith('test_p7')) { 10 } elseif ($_.Name.StartsWith('test_p6')) { 11 } elseif ($_.Name.StartsWith('test_p5')) { 12 } else { 13 } }, Name)
    if ($Only.Count) {
        $suites = @($suites | Where-Object { $_.BaseName -in $Only })
        if ($suites.Count -ne $Only.Count) { throw 'Unmatched suite name' }
    } elseif ($suites.Count -lt 65) { throw 'Missing regression suites' }
    $total = 0
    foreach ($suite in $suites) {
        $lines = Invoke-TownGameHeadless $suite.BaseName @('--script', ('res://tests/' + $suite.Name))
        $result = @($lines -match '([1-9]\d*) checks, 0 failures$')
        if ($result.Count -ne 1 -or $result[0] -notmatch '([1-9]\d*) checks, 0 failures$') {
            throw "Missing passing summary for $suite"
        }
        $total += [int]$Matches[1]
        Write-Output $result[0]
        $lines | Where-Object { $_ -match '^P(5|6|7|8|9|10|11|12|13|14|15|16|17|18) .* replay SHA-256' } | Out-Host
        $lines | Where-Object { $_ -match '(Charter Year|Guild Charter) route' } | Out-Host
    }
    Write-Output "$($suites.Count) suites, $total checks, 0 failures"
    $cold = 0
    # P5 first: its create step requires user data without any TownGame saves.
    $pairs = @(
        @('test_p5_ui_flow', 'res://tests/p5_cold_reopen.gd', 'cold-p5', 3),
        @('test_p6_ui_flow', 'res://tests/p6_cold_reopen.gd', 'cold-p6', 2),
        @('test_p7_ui_flow', 'res://tests/p7_cold_reopen.gd', 'cold-p7', 2),
        @('test_p8_ui_flow', 'res://tests/p8_cold_reopen.gd', 'cold-p8', 2),
        @('test_p9_ui_flow', 'res://tests/p9_cold_reopen.gd', 'cold-p9', 2),
        @('test_p10_ui_flow', 'res://tests/p10_cold_reopen.gd', 'cold-p10', 2),
        @('test_p11_ui_flow', 'res://tests/p11_cold_reopen.gd', 'cold-p11', 2),
        @('test_p12_ui_flow', 'res://tests/p12_cold_reopen.gd', 'cold-p12', 2),
        @('test_p13_ui_flow', 'res://tests/p13_cold_reopen.gd', 'cold-p13', 2),
        @('test_p14_ui_flow', 'res://tests/p14_cold_reopen.gd', 'cold-p14', 2),
        @('test_p15_ui_flow', 'res://tests/p15_cold_reopen.gd', 'cold-p15', 2),
        @('test_p16_ui_flow', 'res://tests/p16_cold_reopen.gd', 'cold-p16', 2),
        # P17 after P16 (its round trip opens the P16 Normal save left by cold-p16).
        @('test_p17_ui_flow', 'res://tests/p17_cold_reopen.gd', 'cold-p17', 2),
        @('test_p18_ui_flow', 'res://tests/p18_cold_reopen.gd', 'cold-p18', 2)
    )
    foreach ($pair in $pairs) {
        if (-not $Only.Count -or $pair[0] -in $Only) {
            $cold += Invoke-ColdPair $pair[1] $pair[2] $pair[3]
        }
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
        if (@($cli -match 'P11 legacy replay: MATCH \(b5e85ffa\)').Count -ne 1) { throw 'Entry P11 diagnostic failed' }
        if (@($cli -match 'P12 balance replay: MATCH \(a1a6be21\)').Count -ne 1) { throw 'Entry P12 diagnostic failed' }
        $p13 = @($cli -match 'P13 market replay: MATCH \(a158cea2\)')
        if ($p13.Count -ne 1 -or $p13[0] -notmatch '"sha256":"a158cea21e7924c17582f7cad135b089c39434b80e13ebd9a746d8fa74b5cdc9"' -or $p13[0] -notmatch '"pinned":true') { throw 'Entry P13 diagnostic failed' }
        $p14 = @($cli -match 'P14 production replay: MATCH \(aaf1579e\)')
        if ($p14.Count -ne 1 -or $p14[0] -notmatch '"sha256":"aaf1579e4d1279bbe518e54751d704547b888177cc1250bfe51cd9e097136321"' -or $p14[0] -notmatch '"pinned":true') { throw 'Entry P14 diagnostic failed' }
        $p15 = @($cli -match 'P15 research replay: MATCH \(a388c579\)')
        if ($p15.Count -ne 1 -or $p15[0] -notmatch '"complete":true' -or $p15[0] -notmatch '"agree":true' -or $p15[0] -notmatch '"pinned":true' -or $p15[0] -notmatch '"sha256":"a388c5795e8eec9e1ebdfaf6495c879cb0220286e7abcc8f45cb6b707199b37c"') { throw 'Entry P15 diagnostic failed' }
        # P16: require independent pinned agreement.
        $p16 = @($cli -match 'P16 geography replay: MATCH \(429063c2\)')
        if ($p16.Count -ne 1 -or $p16[0] -notmatch '"complete":true' -or $p16[0] -notmatch '"agree":true' -or $p16[0] -notmatch '"pinned":true' -or $p16[0] -notmatch '"ok":true' -or $p16[0] -notmatch '"sha256":"429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947"') { throw 'Entry P16 diagnostic failed' }
        Write-Output "P16 geography replay digest 429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947"
        # P17: exact independent replay pin; require completion and agreement.
        $p17 = @($cli -match 'P17 cards replay: MATCH \(825aaa8b\)')
        if ($p17.Count -ne 1 -or $p17[0] -notmatch '"complete":true' -or $p17[0] -notmatch '"agree":true' -or $p17[0] -notmatch '"pinned":true' -or $p17[0] -notmatch '"ok":true' -or $p17[0] -notmatch '"sha256":"825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a"') { throw 'Entry P17 diagnostic failed' }
        Write-Output "P17 cards replay digest 825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a"
        $p18 = @($cli -match 'P18 cards replay: MATCH \(ef88a140\)')
        if ($p18.Count -ne 1 -or $p18[0] -notmatch '"complete":true' -or $p18[0] -notmatch '"agree":true' -or $p18[0] -notmatch '"pinned":true' -or $p18[0] -notmatch '"ok":true' -or $p18[0] -notmatch '"sha256":"ef88a1403435df3c1f2b4be08d43930cca65697fc0891e2b9369b2191de4d3e7"' -or $p18[0] -notmatch '"hybrid":true' -or $p18[0] -notmatch '"rerolled":true') { throw 'Entry P18 diagnostic failed' }
        Write-Output "P18 cards replay digest ef88a1403435df3c1f2b4be08d43930cca65697fc0891e2b9369b2191de4d3e7"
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
    $references = @(
        @('test_p7_rules', 'p7-reference', 'res://tests/run_p7_reference.gd', 'tests/reference/p7_politics_reference.py', 9, 'P7 political'),
        @('test_p8_rules', 'p8-reference', 'res://tests/run_p8_reference.gd', 'tests/reference/p8_crises_reference.py', 14, 'P8 crisis'),
        @('test_p9_rules', 'p9-reference', 'res://tests/run_p9_reference.gd', 'tests/reference/p9_policies_reference.py', 17, 'P9 policy'),
        @('test_p10_rules', 'p10-reference', 'res://tests/run_p10_reference.gd', 'tests/reference/p10_chronicle_reference.py', 10, 'P10 chronicle'),
        @('test_p11_rules', 'p11-reference', 'res://tests/run_p11_reference.gd', 'tests/reference/p11_legacy_reference.py', 70, 'P11 Legacy'),
        @('test_p12_rules', 'p12-reference', 'res://tests/run_p12_reference.gd', 'tests/reference/p12_balance_reference.py', 400, 'P12 balance'),
        @('test_p13_rules', 'p13-reference', 'res://tests/run_p13_reference.gd', 'tests/reference/p13_market_reference.py', 900, 'P13 market'),
        @('test_p14_rules', 'p14-reference', 'res://tests/run_p14_reference.gd', 'tests/reference/p14_production_reference.py', 160, 'P14 production'),
        @('test_p15_rules', 'p15-reference', 'res://tests/run_p15_reference.gd', 'tests/reference/p15_research_reference.py', 60, 'P15 research'),
        # Independent P16 reference: every region's coefficients, the draw of
        # runs 1-600, yield and carry, availability, crisis severity and the
        # Timber Road route.
        @('test_p16_rules', 'p16-reference', 'res://tests/run_p16_reference.gd', 'tests/reference/p16_geography_reference.py', 80, 'P16 geography'),
        # Independent P17 reference (Stage A): thresholds, odds and the scripted
        # card runs; every Python line must appear in the Godot output.
        # The digest is the one the orchestrator verified for Stage A (exact).
        @('test_p17_cards', 'p17-reference', 'res://tests/run_p17_reference.gd', 'tests/reference/p17_cards_reference.py', 20, 'P17 cards',
            '3aa51440b791217ff3df834a27f420cf642145a7c8652857e1b2cac82ab20ecd'),
        @('test_p18_cards', 'p18-reference', 'res://tests/run_p18_reference.gd', 'tests/reference/p18_cards_reference.py', 2285, 'P18 specialization',
            '6ed8de285eb444d73cbfc4b31f8b0cb0b15ec98dae7c6b20e003861fcdf5528b')
    )
    foreach ($ref in $references) {
        if (-not $Only.Count -or $ref[0] -in $Only) {
            $digest = Compare-Reference $ref[1] $ref[2] $ref[3] $ref[4]
            if ($ref.Count -gt 6 -and $digest -cne $ref[6]) { throw "$($ref[5]) reference digest $digest is not the verified $($ref[6])" }
            Write-Output "$($ref[5]) Python/Godot reference match $digest"
        }
    }
    if ($Native) {
        foreach ($probe in @(@('p12', 'res://tests/p12_layout_probe.gd'), @('p13', 'res://tests/p13_layout_probe.gd'), @('p14', 'res://tests/p14_layout_probe.gd'),
                @('p15', 'res://tests/p15_layout_probe.gd'), @('p16', 'res://tests/p16_layout_probe.gd'), @('p17', 'res://tests/p17_layout_probe.gd'), @('p18', 'res://tests/p18_layout_probe.gd'))) {
            $layout = 0
            $sizes = @(@('1280x590','1','0,0,0,0',''), @('1600x900','1','0,0,0,0',''), @('2772x1280','2.166','48,20,60,24',''))
            # P17 also: a narrow window (640x400 logical), the card dialog only (one column, scrolled).
            if ($probe[0] -in @('p17','p18')) { $sizes += ,@('960x600','1.5','0,0,0,0','--cards-only=1') }
            foreach ($size in $sizes) {
                $options = @('--script', $probe[1], '--', "--size=$($size[0])", "--scale=$($size[1])", "--insets=$($size[2])")
                if ($size[3]) { $options += $size[3] }
                $lines = Invoke-TownGameWindowed ("probe-$($probe[0])-" + $size[0]) $options
                $summary = @($lines -match "^$($probe[0]) probe \S+: ([1-9]\d*) checks, 0 failures$")
                if ($summary.Count -ne 1 -or $summary[0] -notmatch ': ([1-9]\d*) checks, 0 failures$') { throw "Native $($probe[0]) probe $($size[0]) failed" }
                $layout += [int]$Matches[1]
                $summary[0] | Out-Host
                $lines | Where-Object { $_ -match "^$($probe[0]) probe png " } | Out-Host
            }
            Write-Output "Native $($probe[0].ToUpper()) layout probe: $layout checks, 0 failures (screenshots listed above for visual review)"
        }
    }
    if ($Calibrate) {
        $lines = Invoke-TownGameHeadless 'calibration-p16' @('--script','res://tests/run_p16_calibration.gd','--',"--months=$CalibrationMonths")
        $lines | Where-Object { $_ -match '^calibration' } | Out-Host
        if (-not ($lines -match '^calibration: \d+ runs, 0 failures$')) { throw 'P16 calibration failed' }
        $pairs = @($lines -match '^calibration summary pairs=(\d+) identical=(\d+) ')
        if ($pairs.Count -ne 1 -or $pairs[0] -notmatch 'pairs=(\d+) identical=(\d+) ' -or $Matches[1] -ne $Matches[2] -or [int]$Matches[1] -lt 24) {
            throw 'P16 paired neutral runs are not all identical to P15'
        }
        Write-Output "P16 calibration log: $(Join-Path $testDir 'calibration-p16.log')"
    }
    if ($CalibrateP15) {
        $lines = Invoke-TownGameHeadless 'calibration-p15' @('--script','res://tests/run_p15_calibration.gd','--',"--months=240")
        $lines | Where-Object { $_ -match '^calibration' } | Out-Host
        if (-not ($lines -match '^calibration: \d+ runs, 0 failures$')) { throw 'P15 calibration failed' }
    }
} finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
}
