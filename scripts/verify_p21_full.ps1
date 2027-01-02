param(
    [string]$Godot = 'C:\Dev\_scratch\TownGame_M0_tools_4_8\editor\Godot_v4.8-stable_win64_console.exe',
    [string[]]$Only = @(),
    # Also run the windowed native layout probes (P12-P20) at 1280x590, 1600x900 and POCO 2772x1280 with insets, plus the P17-P20 dialogs at a narrow 960x600 x1.5 (needs a GPU window).
    [switch]$Native,
    # Also run the headless fixed-seed P16 calibration (24 paired neutral P15 runs plus every region; several minutes).
    [switch]$Calibrate,
    [int]$CalibrationMonths = 240,
    # Also run the P15 calibration (tests/run_p15_calibration.gd) as before.
    [switch]$CalibrateP15,
    # Also run the fixed-seed P19 Ambitions calibration (tests/run_p19_calibration.gd; paired P18 parity, 12 targets, LP).
    [switch]$CalibrateP19,
    [int]$P19CalibrationMonths = 240,
    [string[]]$P19CalibrationArgs = @(),
    [switch]$P19CalibrationRepeat,
    # Also run the fixed-seed P20 Difficulty calibration (tests/run_p20_calibration.gd; P19 pairs, closed Normal, Hard companions, derived goals).
    [switch]$CalibrateP20,
    [int]$P20CalibrationMonths = 240,
    # Extra calibration options, e.g. @('--serials=1') or @('--styles=adaptive,goal_thriving').
    [string[]]$P20CalibrationArgs = @(),
    # Run the P20 calibration twice and require the same result digest.
    [switch]$P20CalibrationRepeat,
    # STAGE C2 PLACEHOLDER (Dot): the reviewed compact P20 replay digest, reproduced by two independent
    # tests/run_p20_compact_candidate.gd processes and written into app/p20_compact_diagnostic.gd PINNED_SHA256.
    # Empty: a full run stops before the first suite (never a self-made pin).
    [string]$P20CompactPin = '791ad8cedc73246c3da087dd9810507deac8348cfdd6243848cf1606532f6968',
    # STAGE C2 PLACEHOLDER (Dot): the reviewed full P20 replay digest (tests/run_p20_replay_candidate.gd, reproduced
    # by two independent processes after final tuning). Empty: a full run stops unless -SkipFullReplay.
    [string]$P20FullPin = 'c1973c8c90cdb366a0630cf93cca36eb3aa5299f1ab8de63866a4aff093c9bc5',
    # Skip the single full P20 replay candidate process (its two-process reproduction is checked outside this script).
    [switch]$SkipFullReplay,
    [string]$P21CompactPin = '5430e22318cec216746c28b9d071e1cb489389f6ea14faeaf7a90e09ee04c457',
    [string]$P21FullPin = 'aceda98d6593c9fc25dce4e92fb494906747d0bb32104c02aad03b63bbdc869f'
)
# P21 full regression extends the exact P20 verifier with P21 suites, reference, cold pair, native probes and replay checks;
# that historical verifier stays unchanged and now fails its v0.19.0 preset
# text check by design). Retains every suite, cold check, replay pin and
# reference of verify_p19.ps1 exactly (the 15 pinned digests P4-P19 are
# unchanged, the P19 pin is checked against its source and both processes).
# Every run uses a new, confirmed disposable user data directory (APPDATA,
# LOCALAPPDATA, TEMP, TMP and TOWNGAME_TEST_ROOT point into
# game/build/verify-<GUID>), so no real player save is ever listed, read or
# written. Adds the five P20 suites (test_p20_difficulty, test_p20_rules,
# test_p20_persistence, test_p20_controller, test_p20_ui_flow), the P20 cold
# create/reopen pair after P19's (6 comparison lines per slot), the
# independent P20 Python reference (exact ordered 565 lines and its verified
# digest), the P20 native layout probe at every size, the entry-point
# diagnostic through the P20 main scene (the 15 earlier lines MATCH their
# pins, then the compact P20 difficulty replay as the 16th: MATCH against
# $P20CompactPin, agreeing with a separate run_p20_compact_candidate.gd
# process), one run of the full P20 replay candidate against $P20FullPin, and
# the staged v0.20.0 code 37 export presets as text. Nothing is exported,
# installed, committed or pushed.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$game = Join-Path $root 'game'
$testDir = Join-Path $game ('build\verify-' + [guid]::NewGuid().ToString('N'))
# Reviewed P19 replay digest reproduced by independent processes (fixed: P20 never changes it).
$P19ReplayPin = '988cfb0be44c25dab2879c15d928880135fbb0fdea1ffa1fe4e1d504a3c79ec2'
$previous = @{}
foreach ($name in 'APPDATA','LOCALAPPDATA','TEMP','TMP','TOWNGAME_TEST_ROOT') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
if (-not $Only.Count) {
    if ($P21CompactPin -cnotmatch '^[0-9a-f]{64}$' -or $P21FullPin -cnotmatch '^[0-9a-f]{64}$') { throw 'Reviewed P21 replay pins required' }
    if ($P20CompactPin -cnotmatch '^[0-9a-f]{64}$') { throw 'P20 compact replay pin not set: pass -P20CompactPin <reviewed 64-hex digest> (Stage C2 placeholder)' }
    if (-not $SkipFullReplay -and $P20FullPin -cnotmatch '^[0-9a-f]{64}$') { throw 'P20 full replay pin not set: pass -P20FullPin <reviewed 64-hex digest> or -SkipFullReplay (Stage C2 placeholder)' }
}
function Test-P20Presets {
    # Static text check only: nothing is exported, installed or signed here.
    $presets = Get-Content -LiteralPath (Join-Path $game 'export_presets.cfg') -Raw
    $project = Get-Content -LiteralPath (Join-Path $game 'project.godot') -Raw
    foreach ($need in @('version/code=39', 'version/name="0.21.1-p21"', 'export_path="build/android/TownGame-P21-v0.21.1-debug.apk"',
            'architectures/arm64-v8a=true', 'architectures/armeabi-v7a=false', 'architectures/x86=false', 'architectures/x86_64=false',
            'package/unique_name="com.towngame.game"', 'package/signed=true', 'permissions/internet=false',
            'keystore/release=""', 'keystore/release_user=""', 'keystore/release_password=""', 'keystore/debug_password=""',
            'include_filter="fixtures/p18_guild_checkpoint.json, fixtures/p21_patronage_checkpoint.json"')) {
        if (-not $presets.Contains($need)) { throw "Export presets lack $need" }
    }
    if (-not $project.Contains('window/handheld/orientation=0')) { throw 'Landscape orientation changed' }
    if (-not $project.Contains('run/main_scene="res://ui/p21_main.tscn"')) { throw 'Main scene is not the P21 scene' }
    if (-not $project.Contains('config/description="TownGame P21 Church') -or -not $project.Contains('TownGame P19 Ambitions') -or -not $project.Contains('TownGame P18 Settlement Specialization')) {
        throw 'Project description does not name P20 on P19 on P18'
    }
    Write-Output 'Export presets staged (not exported): Android v0.21.1-p21 code 39, ARM64 only, landscape, signed by the existing setup (no credentials in the presets)'
}
function Invoke-TownGameHeadless([string]$Label, [string[]]$Options) {
    $log = Join-Path $testDir ($Label + '.log')
    $started = Get-Date
    $output = & $Godot --headless --path $game --log-file $log @Options 2>&1
    $code = $LASTEXITCODE
    $lines = @($output | ForEach-Object { "$_" })
    if ($code -ne 0 -or ($lines -match 'SCRIPT ERROR|Parse Error|^ERROR:|^FAIL:')) {
        $lines | Select-Object -First 70 | Out-Host
        throw "$Label failed ($code). See $log"
    }
    Write-Output ("{0}: {1:N1} s" -f $Label, ((Get-Date) - $started).TotalSeconds) | Out-Host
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
# P5-P19 compare exactly as verify_p19.ps1 (same pattern and counts); P20 adds
# the difficulty lines (6 per slot, as verify_p20.ps1).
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
    $pattern = if ($Prefix -eq 'cold-p21') { '^p21 (files|cards|offer|church) ' } elseif ($Prefix -eq 'cold-p20') { '^p(17|18|19|20) (files|cards|offer|report|ambition|difficulty) ' } else { '^p(17|18|19) (files|cards|offer|report|ambition) ' }
    $cardLines = @($created -match $pattern)
    if ((($cardLines -join "`n") -cne (@($reopened -match $pattern) -join "`n"))) {
        throw "$Prefix saved files, cards, offer, report, Ambition or difficulty changed across processes"
    }
    if ($Prefix -in @('cold-p17','cold-p18') -and $cardLines.Count -ne 4 * $Slots) { throw "$Prefix card lines missing" }
    if ($Prefix -eq 'cold-p19' -and $cardLines.Count -ne 5 * $Slots) { throw "$Prefix card or Ambition lines missing" }
    if ($Prefix -eq 'cold-p20' -and $cardLines.Count -ne 6 * $Slots) { throw "$Prefix card, Ambition or difficulty lines missing" }
    if ($Prefix -eq 'cold-p21' -and $cardLines.Count -ne 4 * $Slots) { throw 'P21 cold card or Church lines missing' }
    $coldPattern = if ($Prefix -eq 'cold-p21') { '^cold p21 (create|reopen):' } else { '^cold ' }
    $counted = 0
    foreach ($run in @($created + $reopened) -match $coldPattern) {
        if ($run -notmatch ': ([1-9]\d*) checks, 0 failures$') { throw "$Prefix cold checks incomplete: $run" }
        $counted += [int]$Matches[1]
        $run | Out-Host
    }
    if ($counted -eq 0 -or @(@($created + $reopened) -match $coldPattern).Count -ne 2) { throw "$Prefix cold summaries missing" }
    $reports | Out-Host
    $cardLines | Out-Host
    @($created + $reopened) -match '^p(17|18|19|20) (route|timing) ' | Out-Host
    return $counted
}
function Compare-Reference([string]$Label, [string]$Script, [string]$Python, [int]$MinLines, [int]$ExactLines = 0) {
    $godotLines = Invoke-TownGameHeadless $Label @('--script', $Script)
    $expected = @(python -I (Join-Path $game $Python) --quiet)
    if ($LASTEXITCODE -ne 0 -or $expected.Count -lt $MinLines) { throw "$Label Python reference failed" }
    if ($ExactLines -gt 0 -and $expected.Count -ne $ExactLines) { throw "$Label Python reference prints $($expected.Count) lines, not $ExactLines" }
    foreach ($line in $expected) {
        if ($line -cnotin $godotLines) { throw "$Label reference differs: $line" }
    }
    if ($Label -in @('p18-reference','p19-reference','p20-reference','p21-reference')) {
        $actual = @($godotLines | Where-Object { $_ -ne '' -and $_ -notmatch '^Godot Engine' -and $_ -notmatch '^p19-reference: ' })
        if ($actual.Count -ne $expected.Count -or ($actual -join "`n") -cne ($expected -join "`n")) { throw "$Label exact ordered reference differs" }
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
    $order = @('test_p21','test_p20','test_p19','test_p18','test_p17','test_p16','test_p15','test_p14','test_p13','test_p12','test_p11','test_p10','test_p9','test_p8','test_p7','test_p6','test_p5')
    $suites = @(Get-ChildItem -LiteralPath (Join-Path $game 'tests') -Filter 'test_*.gd' |
        Sort-Object { $n = $_.Name; $i = 0; foreach ($p in $order) { if ($n.StartsWith($p + '_')) { return $i }; $i++ }; return $order.Count }, Name)
    if ($Only.Count) {
        $suites = @($suites | Where-Object { $_.BaseName -in $Only })
        if ($suites.Count -ne $Only.Count) { throw 'Unmatched suite name' }
    } else {
        if ($suites.Count -lt 82) { throw 'Missing regression suites' }
        foreach ($need in @('test_p21_cards','test_p21_church','test_p21_controller','test_p21_persistence','test_p21_rules','test_p21_patronage','test_p21_ui_flow','test_p20_difficulty','test_p20_rules','test_p20_persistence','test_p20_controller','test_p20_ui_flow')) {
            if ($need -notin @($suites | ForEach-Object { $_.BaseName })) { throw "Missing P20 suite $need" }
        }
    }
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
        $lines | Where-Object { $_ -match '(Charter Year|Guild Charter|Ambition Trial|Proving Ground) (route|timing)|^p19 trial route|^p20 trial (route|timing)|^test_p19_rules: run |^test_p20_rules: (copied seal|hard run)' } | Out-Host
    }
    Write-Output "$($suites.Count) suites, $total checks, 0 failures"
    $cold = 0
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
        @('test_p17_ui_flow', 'res://tests/p17_cold_reopen.gd', 'cold-p17', 2),
        @('test_p18_ui_flow', 'res://tests/p18_cold_reopen.gd', 'cold-p18', 2),
        # P19 after P18 (its round trip opens the P18 Normal save left by cold-p18).
        @('test_p19_ui_flow', 'res://tests/p19_cold_reopen.gd', 'cold-p19', 2),
        # P20 after P19 (its round trip opens the P19 Normal save left by cold-p19).
        @('test_p20_ui_flow', 'res://tests/p20_cold_reopen.gd', 'cold-p20', 2),
        @('test_p21_ui_flow', 'res://tests/p21_cold_reopen.gd', 'cold-p21', 2)
    )
    foreach ($pair in $pairs) {
        if (-not $Only.Count -or $pair[0] -in $Only) {
            $cold += Invoke-ColdPair $pair[1] $pair[2] $pair[3]
        }
    }
    if ($cold -gt 0) { Write-Output "Separate create/reopen processes: $cold checks, 0 failures" }
    Test-P20Presets
    if (-not $Only.Count) {
        $startup = Invoke-TownGameHeadless 'startup' @('--quit-after','6')
        if (@($startup -match 'replay diagnostic|P20 difficulty replay').Count -ne 0) { throw 'A normal startup ran a replay (only the explicit diagnostic may)' }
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
        $p16 = @($cli -match 'P16 geography replay: MATCH \(429063c2\)')
        if ($p16.Count -ne 1 -or $p16[0] -notmatch '"complete":true' -or $p16[0] -notmatch '"agree":true' -or $p16[0] -notmatch '"pinned":true' -or $p16[0] -notmatch '"ok":true' -or $p16[0] -notmatch '"sha256":"429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947"') { throw 'Entry P16 diagnostic failed' }
        Write-Output "P16 geography replay digest 429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947"
        $p17 = @($cli -match 'P17 cards replay: MATCH \(825aaa8b\)')
        if ($p17.Count -ne 1 -or $p17[0] -notmatch '"complete":true' -or $p17[0] -notmatch '"agree":true' -or $p17[0] -notmatch '"pinned":true' -or $p17[0] -notmatch '"ok":true' -or $p17[0] -notmatch '"sha256":"825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a"') { throw 'Entry P17 diagnostic failed' }
        Write-Output "P17 cards replay digest 825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a"
        $p18 = @($cli -match 'P18 cards replay: MATCH \(ef88a140\)')
        if ($p18.Count -ne 1 -or $p18[0] -notmatch '"complete":true' -or $p18[0] -notmatch '"agree":true' -or $p18[0] -notmatch '"pinned":true' -or $p18[0] -notmatch '"ok":true' -or $p18[0] -notmatch '"sha256":"ef88a1403435df3c1f2b4be08d43930cca65697fc0891e2b9369b2191de4d3e7"' -or $p18[0] -notmatch '"hybrid":true' -or $p18[0] -notmatch '"rerolled":true') { throw 'Entry P18 diagnostic failed' }
        Write-Output "P18 cards replay digest ef88a1403435df3c1f2b4be08d43930cca65697fc0891e2b9369b2191de4d3e7"
        # P19: entry point, separate process and source must keep the reviewed pin exactly.
        $p19Source = Get-Content -LiteralPath (Join-Path $game 'app\p19_replay_diagnostic.gd') -Raw
        if (-not $p19Source.Contains("const PINNED_SHA256 := `"$P19ReplayPin`"")) { throw 'The P19 replay pin in app/p19_replay_diagnostic.gd changed' }
        $p19 = @($cli -match 'P19 ambitions replay: MATCH \([0-9a-f]{8}')
        if ($p19.Count -ne 1 -or $p19[0] -notmatch '"pinned":true' -or $p19[0] -notmatch '"complete":true' -or $p19[0] -notmatch '"agree":true' -or $p19[0] -notmatch '"ok":true' -or $p19[0] -notmatch '"parity":true' -or $p19[0] -notmatch '"trial":true' -or $p19[0] -notmatch '"sha256":"([0-9a-f]{64})"') { throw 'Entry P19 diagnostic failed' }
        $p19Digest = $Matches[1]
        $candidate = @(Invoke-TownGameHeadless 'p19-replay-candidate' @('--script','res://tests/run_p19_replay_candidate.gd') | Where-Object { $_ -match '"run_kind":"p19_ambitions"' })
        if ($candidate.Count -ne 1 -or $candidate[0] -notmatch '"pinned":true' -or $candidate[0] -notmatch '"ok":true' -or $candidate[0] -notmatch '"sha256":"([0-9a-f]{64})"' -or $Matches[1] -cne $p19Digest) { throw 'P19 replay digest differs across processes' }
        if ($p19Digest -cne $P19ReplayPin) { throw "P19 replay digest $p19Digest is not the reviewed $P19ReplayPin" }
        Write-Output "P19 ambitions replay MATCH $p19Digest (entry point and separate process agree; pin unchanged)"
        # P20 compact: the 16th line, its source pin, a separate process and the reviewed pin.
        $diagnostics = @($cli -match '^towngame P\d+ .*replay diagnostic: ')
        if ($diagnostics.Count -ne 17) { throw "Entry diagnostic prints $($diagnostics.Count) replay lines, not 17" }
        if ($diagnostics[15] -notmatch '^towngame P20 difficulty replay diagnostic: ') { throw 'The 16th entry diagnostic line is not the P20 difficulty replay' }
        $compactSource = Get-Content -LiteralPath (Join-Path $game 'app\p20_compact_diagnostic.gd') -Raw
        if (-not $compactSource.Contains("const PINNED_SHA256 := `"$P20CompactPin`"")) { throw 'app/p20_compact_diagnostic.gd PINNED_SHA256 is not -P20CompactPin' }
        $p20 = @($cli -match 'P20 difficulty replay: MATCH \([0-9a-f]{8}\)')
        if ($p20.Count -ne 1 -or $p20[0] -notmatch '"run_kind":"p20_compact"' -or $p20[0] -notmatch '"pinned":true' -or $p20[0] -notmatch '"complete":true' -or $p20[0] -notmatch '"agree":true' -or $p20[0] -notmatch '"ok":true' -or $p20[0] -notmatch '"route":true' -or $p20[0] -notmatch '"months":12[,}]' -or $p20[0] -notmatch '"sha256":"([0-9a-f]{64})"') { throw 'Entry P20 compact diagnostic failed' }
        $p20Digest = $Matches[1]
        $compact = @(Invoke-TownGameHeadless 'p20-compact-candidate' @('--script','res://tests/run_p20_compact_candidate.gd'))
        $compactSummary = @($compact | Where-Object { $_ -match '"run_kind":"p20_compact"' })
        if ($compactSummary.Count -ne 1 -or $compactSummary[0] -notmatch '"pinned":true' -or $compactSummary[0] -notmatch '"ok":true' -or $compactSummary[0] -notmatch '"sha256":"([0-9a-f]{64})"' -or $Matches[1] -cne $p20Digest) { throw 'P20 compact replay digest differs across processes' }
        if ($p20Digest -cne $P20CompactPin) { throw "P20 compact replay digest $p20Digest is not the reviewed $P20CompactPin" }
        $compact | Where-Object { $_ -match '^p20 compact candidate (status|lines|timing) ' } | Out-Host
        Write-Output "P20 difficulty replay (compact) MATCH $p20Digest (entry point and separate process agree)"
        if ($diagnostics[16] -notmatch '^towngame P21 church replay diagnostic: ') { throw 'P21 diagnostic line missing' }
        $p21 = ($diagnostics[16] -replace '^towngame P21 church replay diagnostic: ','') | ConvertFrom-Json
        if (-not ($p21.ok -and $p21.complete -and $p21.agree -and $p21.pinned -and $p21.route -and $p21.run_kind -eq 'p21_compact' -and $p21.sha256 -ceq $P21CompactPin)) { throw 'P21 entry replay not matched' }
        $compact21 = @(Invoke-TownGameHeadless 'p21-compact-candidate' @('--script','res://tests/run_p21_compact_candidate.gd') | Where-Object { $_ -match '"run_kind":"p21_compact"' })
        if ($compact21.Count -ne 1) { throw 'P21 compact candidate missing' }
        $v = $compact21[0] | ConvertFrom-Json
        if (-not ($v.ok -and $v.complete -and $v.agree -and $v.pinned -and $v.route -and $v.sha256 -ceq $P21CompactPin)) { throw 'P21 separate compact replay mismatch' }
        $full21 = @(Invoke-TownGameHeadless 'p21-full-replay-candidate' @('--script','res://tests/run_p21_replay_candidate.gd') | Where-Object { $_ -match '"run_kind":"p21_church"' })
        if ($full21.Count -ne 1) { throw 'P21 full candidate missing' }
        $v = $full21[0] | ConvertFrom-Json
        if (-not ($v.ok -and $v.complete -and $v.agree -and $v.pinned -and $v.closed -and $v.church -and $v.hard -and $v.patronage -and $v.control -and $v.sha256 -ceq $P21FullPin)) { throw 'P21 full replay mismatch' }
        foreach ($kind in 'compact','replay') {
            $pin = if ($kind -eq 'compact') { $P21CompactPin } else { $P21FullPin }
            $source = Get-Content -LiteralPath (Join-Path $game "app/p21_$($kind)_diagnostic.gd") -Raw
            if ($source -notmatch ('const PINNED_SHA256 := "' + $pin + '"')) { throw "P21 $kind source pin mismatch" }
        }
        Write-Output "P21 compact and full replay MATCH $P21CompactPin $P21FullPin"
        $cli | Where-Object { $_ -match 'diagnostic' } | Out-Host
        if (-not $SkipFullReplay) {
            # The full candidate once here; its two-process reproduction is reviewed separately.
            $full = @(Invoke-TownGameHeadless 'p20-full-replay-candidate' @('--script','res://tests/run_p20_replay_candidate.gd'))
            $fullSummary = @($full | Where-Object { $_ -match '"run_kind":"p20_difficulty"' })
            if ($fullSummary.Count -ne 1 -or $fullSummary[0] -notmatch '"complete":true' -or $fullSummary[0] -notmatch '"agree":true' -or $fullSummary[0] -notmatch '"ok":true' -or $fullSummary[0] -notmatch '"closed":true' -or $fullSummary[0] -notmatch '"hard":true' -or $fullSummary[0] -notmatch '"trial":true' -or $fullSummary[0] -notmatch '"ladder":true') { throw 'P20 full replay candidate failed' }
            $fullDigest = @($full -match '^p20 replay candidate digest ([0-9a-f]{64})$')
            if ($fullDigest.Count -ne 1 -or $fullDigest[0] -notmatch ' ([0-9a-f]{64})$' -or $Matches[1] -cne $P20FullPin) { throw "P20 full replay digest is not the reviewed $P20FullPin" }
            $full | Where-Object { $_ -match '^p20 replay candidate (status|timing) ' } | Out-Host
            Write-Output "P20 full replay candidate MATCH $P20FullPin (one process here; two-process reproduction reviewed separately)"
        }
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
        @('test_p16_rules', 'p16-reference', 'res://tests/run_p16_reference.gd', 'tests/reference/p16_geography_reference.py', 80, 'P16 geography'),
        @('test_p17_cards', 'p17-reference', 'res://tests/run_p17_reference.gd', 'tests/reference/p17_cards_reference.py', 20, 'P17 cards',
            '3aa51440b791217ff3df834a27f420cf642145a7c8652857e1b2cac82ab20ecd'),
        @('test_p18_cards', 'p18-reference', 'res://tests/run_p18_reference.gd', 'tests/reference/p18_cards_reference.py', 2285, 'P18 specialization',
            '6ed8de285eb444d73cbfc4b31f8b0cb0b15ec98dae7c6b20e003861fcdf5528b'),
        # P19: exact ordered agreement against the calibrated reference.
        # Digest independently reproduced after target tuning.
        @('test_p19_ambitions', 'p19-reference', 'res://tests/run_p19_reference.gd', 'tests/reference/p19_ambitions_reference.py', 280, 'P19 Ambitions', '79f48f41b330f08768f258b965d5e197a6c883f6125af16efb2dde116ac313d0'),
        # P20: exact ordered 565 lines (pressure 0..240, scores, 300 Hard political months, the achievement ladder, digest).
        @('test_p20_difficulty', 'p20-reference', 'res://tests/run_p20_reference.gd', 'tests/reference/p20_difficulty_reference.py', 565, 'P20 Difficulty', '8ad05c9552c3f43dc11819bfa10722bb3aa9258d3eedf62495df62c4fa9de40c', 565),
        @('test_p21_church','p21-reference','res://tests/run_p21_reference.gd','tests/reference/p21_church_reference.py',2452,'P21 Church','4f25f6114bb6eaf683c65e4634e80c534a01ffe94e4ab8bb471f9d5f1013bbb9',2452)
    )
    foreach ($ref in $references) {
        if (-not $Only.Count -or $ref[0] -in $Only) {
            $digest = if ($ref.Count -gt 7) { Compare-Reference $ref[1] $ref[2] $ref[3] $ref[4] $ref[7] } else { Compare-Reference $ref[1] $ref[2] $ref[3] $ref[4] }
            if ($ref.Count -gt 6 -and $digest -cne $ref[6]) { throw "$($ref[5]) reference digest $digest is not the verified $($ref[6])" }
            Write-Output "$($ref[5]) Python/Godot reference match $digest"
        }
    }
    if ($Native) {
        foreach ($probe in @(@('p12', 'res://tests/p12_layout_probe.gd'), @('p13', 'res://tests/p13_layout_probe.gd'), @('p14', 'res://tests/p14_layout_probe.gd'),
                @('p15', 'res://tests/p15_layout_probe.gd'), @('p16', 'res://tests/p16_layout_probe.gd'), @('p17', 'res://tests/p17_layout_probe.gd'), @('p18', 'res://tests/p18_layout_probe.gd'),
                @('p19', 'res://tests/p19_layout_probe.gd'), @('p20', 'res://tests/p20_layout_probe.gd'), @('p21','res://tests/p21_layout_probe.gd'))) {
            $layout = 0
            $sizes = @(@('1280x590','1','0,0,0,0',''), @('1600x900','1','0,0,0,0',''), @('2772x1280','2.166','48,20,60,24',''))
            if ($probe[0] -in @('p17','p18','p19','p20')) { $sizes += ,@('960x600','1.5','0,0,0,0','--cards-only=1') }
            if ($probe[0] -eq 'p21') { $sizes += ,@('960x600','1.5','0,0,0,0','') }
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
    if ($CalibrateP19) {
        $calArgs = @('--script','res://tests/run_p19_calibration.gd','--',"--months=$P19CalibrationMonths") + $P19CalibrationArgs
        $digests = @()
        foreach ($label in @('calibration-p19') + @(if ($P19CalibrationRepeat) { 'calibration-p19-repeat' })) {
            $lines = Invoke-TownGameHeadless $label $calArgs
            $lines | Where-Object { $_ -match '^p19 (calibration (matrix|summary|digest|:)|summary|regions|tiers|lp|first-run|timing total)' } | Out-Host
            if (-not ($lines -match '^p19 calibration: \d+ runs, 0 failures$')) { throw 'P19 calibration failed' }
            $sum = @($lines -match '^p19 calibration summary pairs=(\d+) identical=(\d+) companions=(\d+) agree=(\d+) evaluated=(\d+) derived=(\d+) regions=(\d+)$')
            if ($sum.Count -ne 1 -or $sum[0] -notmatch 'pairs=(\d+) identical=(\d+) companions=(\d+) agree=(\d+) evaluated=(\d+) derived=(\d+) regions=(\d+)$') { throw 'P19 calibration summary missing' }
            if ($Matches[1] -ne $Matches[2] -or [int]$Matches[1] -lt 6 -or $Matches[3] -ne $Matches[4] -or $Matches[5] -ne $Matches[6] -or [int]$Matches[5] -eq 0 -or $Matches[7] -ne '6') {
                throw 'P19 calibration: a P18 pair, a chosen companion or a derived evaluation disagrees'
            }
            $digest = @($lines -match '^p19 calibration digest [0-9a-f]{64}$')
            if ($digest.Count -ne 1) { throw 'P19 calibration digest missing' }
            $digests += $digest[0]
            Write-Output "P19 calibration log: $(Join-Path $testDir ($label + '.log'))"
        }
        if ($digests.Count -eq 2 -and $digests[0] -cne $digests[1]) { throw 'P19 calibration differs between two runs' }
    }
    if ($CalibrateP20) {
        # Measures the provisional Hard values; it never tunes a rule.
        $calArgs = @('--script','res://tests/run_p20_calibration.gd','--',"--months=$P20CalibrationMonths") + $P20CalibrationArgs
        $digests = @()
        foreach ($label in @('calibration-p20') + @(if ($P20CalibrationRepeat) { 'calibration-p20-repeat' })) {
            $lines = Invoke-TownGameHeadless $label $calArgs
            $lines | Where-Object { $_ -match '^p20 (calibration (matrix|summary|digest|:)|summary|timing total)' } | Out-Host
            if (-not ($lines -match '^p20 calibration: \d+ runs, 0 failures$')) { throw 'P20 calibration failed' }
            $sum = @($lines -match '^p20 calibration summary pairs=(\d+) identical=(\d+) closed=(\d+) closed_identical=(\d+) companions=(\d+) agree=(\d+) evaluated=(\d+) derived=(\d+) regions=(\d+)$')
            if ($sum.Count -ne 1 -or $sum[0] -notmatch 'pairs=(\d+) identical=(\d+) closed=(\d+) closed_identical=(\d+) companions=(\d+) agree=(\d+) evaluated=(\d+) derived=(\d+) regions=(\d+)$') { throw 'P20 calibration summary missing' }
            if ($Matches[1] -ne $Matches[2] -or $Matches[3] -ne $Matches[4] -or $Matches[5] -ne $Matches[6] -or $Matches[7] -ne $Matches[8] -or [int]$Matches[7] -eq 0) {
                throw 'P20 calibration: a P19 pair, a closed Normal run, a Hard companion or a derived evaluation disagrees'
            }
            $digest = @($lines -match '^p20 calibration digest [0-9a-f]{64}$')
            if ($digest.Count -ne 1) { throw 'P20 calibration digest missing' }
            $digests += $digest[0]
            Write-Output "P20 calibration log: $(Join-Path $testDir ($label + '.log'))"
        }
        if ($digests.Count -eq 2 -and $digests[0] -cne $digests[1]) { throw 'P20 calibration differs between two runs' }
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
