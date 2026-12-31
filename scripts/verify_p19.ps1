param(
    [string]$Godot = 'C:\Dev\_scratch\TownGame_M0_tools_4_8\editor\Godot_v4.8-stable_win64_console.exe',
    [string[]]$Only = @(),
    # Also run the windowed native layout probes (P12-P19) at 1280x590, 1600x900 and POCO 2772x1280 with insets, plus the P17/P18 card dialog and the P19 Ambition and card dialogs at a narrow 960x600 x1.5 (needs a GPU window).
    [switch]$Native,
    # Also run the headless fixed-seed P16 calibration (24 paired neutral P15 runs plus every region; several minutes).
    [switch]$Calibrate,
    [int]$CalibrationMonths = 240,
    # Also run the P15 calibration (tests/run_p15_calibration.gd) as before.
    [switch]$CalibrateP15,
    # Stage A: only the four P19 suites and the P19 reference, plus the P18 suites and P18 reference as the parity regression.
    [switch]$StageA,
    # Stage B: the P19 UI suite and its cold create/reopen pair plus the P19 and P18 suites they build on (the P18 UI suite and cold pair as the parity regression).
    [switch]$StageB,
    # Stage C: the Stage B suites plus the entry-point diagnostic (all 14 pins and the P19 replay), the P19 replay in a separate process and the staged export presets.
    [switch]$StageC,
    # Also run the fixed-seed P19 Ambitions calibration (tests/run_p19_calibration.gd; paired P18 parity, 12 targets, LP).
    [switch]$CalibrateP19,
    [int]$P19CalibrationMonths = 240,
    # Extra calibration options, e.g. @('--serials=1') or @('--styles=adaptive,goal_thriving').
    [string[]]$P19CalibrationArgs = @(),
    # Run the P19 calibration twice and require the same result digest.
    [switch]$P19CalibrationRepeat,
    # Reviewed P19 replay digest reproduced by independent processes.
    [string]$P19ReplayPin = '988cfb0be44c25dab2879c15d928880135fbb0fdea1ffa1fe4e1d504a3c79ec2'
)
# P19 verification (Stage A: domain, persistence, transaction, records and
# profile; Stage B: the P19 player scene). Retains every P18 suite, cold
# check, replay pin and reference exactly as verify_p18.ps1 (the 14 pinned
# digests are unchanged; P19 adds its own pin). Every run uses a new,
# confirmed disposable user data directory (APPDATA, LOCALAPPDATA, TEMP, TMP
# and TOWNGAME_TEST_ROOT point into game/build/verify-<GUID>), so no real
# player save is ever listed, read or written. Adds test_p19_ambitions,
# test_p19_rules, test_p19_persistence, test_p19_controller, test_p19_ui_flow,
# the P19 cold create/reopen pair (after P18's), the P19 native layout probe
# and the independent P19 Python reference (exact ordered lines; its digest is
# printed for pinning after the first verified run). Stage C: the entry-point
# diagnostic also prints the P19 replay (MATCH against the independently reproduced pin;
# it must agree with a separate run_p19_replay_candidate.gd process),
# -CalibrateP19 runs the fixed-seed Ambitions calibration (paired P18 parity,
# chosen-Ambition companions, derived progress; never tunes a target), and
# every run checks the staged v0.19.0 code 36 export presets as text (nothing
# is exported or installed).
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$game = Join-Path $root 'game'
$testDir = Join-Path $game ('build\verify-' + [guid]::NewGuid().ToString('N'))
$previous = @{}
foreach ($name in 'APPDATA','LOCALAPPDATA','TEMP','TMP','TOWNGAME_TEST_ROOT') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
if ($StageA -and -not $Only.Count) {
    $Only = @('test_p19_ambitions','test_p19_rules','test_p19_persistence','test_p19_controller',
        'test_p18_cards','test_p18_rules','test_p18_specialization','test_p18_specialization_cards','test_p18_persistence','test_p18_controller','test_p18_guild_fixture')
}
if (($StageB -or $StageC) -and -not $Only.Count) {
    $Only = @('test_p19_ui_flow','test_p19_ambitions','test_p19_rules','test_p19_persistence','test_p19_controller','test_p18_ui_flow','test_p18_controller')
}
function Test-P19Presets {
    # Static text check only: nothing is exported, installed or signed here.
    $presets = Get-Content -LiteralPath (Join-Path $game 'export_presets.cfg') -Raw
    $project = Get-Content -LiteralPath (Join-Path $game 'project.godot') -Raw
    foreach ($need in @('version/code=36', 'version/name="0.19.0-p19"', 'export_path="build/android/TownGame-P19-v0.19.0-debug.apk"',
            'architectures/arm64-v8a=true', 'architectures/armeabi-v7a=false', 'architectures/x86=false', 'architectures/x86_64=false',
            'package/unique_name="com.towngame.game"', 'package/signed=true', 'permissions/internet=false',
            'keystore/release=""', 'keystore/release_user=""', 'keystore/release_password=""', 'keystore/debug_password=""',
            'include_filter="fixtures/p18_guild_checkpoint.json"')) {
        if (-not $presets.Contains($need)) { throw "Export presets lack $need" }
    }
    if (-not $project.Contains('window/handheld/orientation=0')) { throw 'Landscape orientation changed' }
    if (-not $project.Contains('config/description="TownGame P19 Ambitions') -or -not $project.Contains('TownGame P18 Settlement Specialization')) { throw 'Project description does not name P19 on P18' }
    Write-Output 'Export presets staged (not exported): Android v0.19.0-p19 code 36, ARM64 only, landscape, signed by the existing setup (no credentials in the presets)'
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
    $cardLines = @($created -match '^p(17|18|19) (files|cards|offer|report|ambition) ')
    if ((($cardLines -join "`n") -cne (@($reopened -match '^p(17|18|19) (files|cards|offer|report|ambition) ') -join "`n"))) {
        throw "$Prefix saved files, cards, offer, report or Ambition changed across processes"
    }
    if ($Prefix -in @('cold-p17','cold-p18') -and $cardLines.Count -ne 4 * $Slots) { throw "$Prefix card lines missing" }
    if ($Prefix -eq 'cold-p19' -and $cardLines.Count -ne 5 * $Slots) { throw "$Prefix card or Ambition lines missing" }
    $counted = 0
    foreach ($run in @($created + $reopened) -match '^cold ') {
        if ($run -notmatch ': ([1-9]\d*) checks, 0 failures$') { throw "$Prefix cold checks incomplete: $run" }
        $counted += [int]$Matches[1]
        $run | Out-Host
    }
    if ($counted -eq 0 -or @(@($created + $reopened) -match '^cold ').Count -ne 2) { throw "$Prefix cold summaries missing" }
    $reports | Out-Host
    $cardLines | Out-Host
    @($created + $reopened) -match '^p(17|18|19) route ' | Out-Host
    return $counted
}
function Compare-Reference([string]$Label, [string]$Script, [string]$Python, [int]$MinLines) {
    $godotLines = Invoke-TownGameHeadless $Label @('--script', $Script)
    $expected = @(python -I (Join-Path $game $Python) --quiet)
    if ($LASTEXITCODE -ne 0 -or $expected.Count -lt $MinLines) { throw "$Label Python reference failed" }
    foreach ($line in $expected) {
        if ($line -cnotin $godotLines) { throw "$Label reference differs: $line" }
    }
    if ($Label -in @('p18-reference','p19-reference')) {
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
    $order = @('test_p19','test_p18','test_p17','test_p16','test_p15','test_p14','test_p13','test_p12','test_p11','test_p10','test_p9','test_p8','test_p7','test_p6','test_p5')
    $suites = @(Get-ChildItem -LiteralPath (Join-Path $game 'tests') -Filter 'test_*.gd' |
        Sort-Object { $n = $_.Name; $i = 0; foreach ($p in $order) { if ($n.StartsWith($p + '_')) { return $i }; $i++ }; return $order.Count }, Name)
    if ($Only.Count) {
        $suites = @($suites | Where-Object { $_.BaseName -in $Only })
        if ($suites.Count -ne $Only.Count) { throw 'Unmatched suite name' }
    } elseif ($suites.Count -lt 70) { throw 'Missing regression suites' }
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
        $lines | Where-Object { $_ -match '(Charter Year|Guild Charter|Ambition Trial) route|^p19 trial route|^test_p19_rules: run ' } | Out-Host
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
        @('test_p19_ui_flow', 'res://tests/p19_cold_reopen.gd', 'cold-p19', 2)
    )
    foreach ($pair in $pairs) {
        if (-not $Only.Count -or $pair[0] -in $Only) {
            $cold += Invoke-ColdPair $pair[1] $pair[2] $pair[3]
        }
    }
    if ($cold -gt 0) { Write-Output "Separate create/reopen processes: $cold checks, 0 failures" }
    Test-P19Presets
    if (-not $Only.Count -or $StageC) {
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
        $p16 = @($cli -match 'P16 geography replay: MATCH \(429063c2\)')
        if ($p16.Count -ne 1 -or $p16[0] -notmatch '"complete":true' -or $p16[0] -notmatch '"agree":true' -or $p16[0] -notmatch '"pinned":true' -or $p16[0] -notmatch '"ok":true' -or $p16[0] -notmatch '"sha256":"429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947"') { throw 'Entry P16 diagnostic failed' }
        Write-Output "P16 geography replay digest 429063c2539da46c079c43d996a7d232e0a516e460da0aee9f8385cb749e0947"
        $p17 = @($cli -match 'P17 cards replay: MATCH \(825aaa8b\)')
        if ($p17.Count -ne 1 -or $p17[0] -notmatch '"complete":true' -or $p17[0] -notmatch '"agree":true' -or $p17[0] -notmatch '"pinned":true' -or $p17[0] -notmatch '"ok":true' -or $p17[0] -notmatch '"sha256":"825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a"') { throw 'Entry P17 diagnostic failed' }
        Write-Output "P17 cards replay digest 825aaa8b95c426c222040b48c446f72f319ed75be8c2a3da525fe3625bdaad3a"
        $p18 = @($cli -match 'P18 cards replay: MATCH \(ef88a140\)')
        if ($p18.Count -ne 1 -or $p18[0] -notmatch '"complete":true' -or $p18[0] -notmatch '"agree":true' -or $p18[0] -notmatch '"pinned":true' -or $p18[0] -notmatch '"ok":true' -or $p18[0] -notmatch '"sha256":"ef88a1403435df3c1f2b4be08d43930cca65697fc0891e2b9369b2191de4d3e7"' -or $p18[0] -notmatch '"hybrid":true' -or $p18[0] -notmatch '"rerolled":true') { throw 'Entry P18 diagnostic failed' }
        Write-Output "P18 cards replay digest ef88a1403435df3c1f2b4be08d43930cca65697fc0891e2b9369b2191de4d3e7"
        # P19: entry point and separate process must agree with the new pin.
        $p19 = @($cli -match 'P19 ambitions replay: MATCH \([0-9a-f]{8}')
        if ($p19.Count -ne 1 -or $p19[0] -notmatch '"pinned":true' -or $p19[0] -notmatch '"complete":true' -or $p19[0] -notmatch '"agree":true' -or $p19[0] -notmatch '"ok":true' -or $p19[0] -notmatch '"parity":true' -or $p19[0] -notmatch '"trial":true' -or $p19[0] -notmatch '"sha256":"([0-9a-f]{64})"') { throw 'Entry P19 diagnostic failed' }
        $p19Digest = $Matches[1]
        $candidate = @(Invoke-TownGameHeadless 'p19-replay-candidate' @('--script','res://tests/run_p19_replay_candidate.gd') | Where-Object { $_ -match '"run_kind":"p19_ambitions"' })
        if ($candidate.Count -ne 1 -or $candidate[0] -notmatch '"pinned":true' -or $candidate[0] -notmatch '"ok":true' -or $candidate[0] -notmatch '"sha256":"([0-9a-f]{64})"' -or $Matches[1] -cne $p19Digest) { throw 'P19 replay digest differs across processes' }
        if ($p19Digest -cne $P19ReplayPin) { throw "P19 replay digest $p19Digest is not the reviewed $P19ReplayPin" }
        Write-Output "P19 ambitions replay MATCH $p19Digest (entry point and separate process agree)"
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
        @('test_p16_rules', 'p16-reference', 'res://tests/run_p16_reference.gd', 'tests/reference/p16_geography_reference.py', 80, 'P16 geography'),
        @('test_p17_cards', 'p17-reference', 'res://tests/run_p17_reference.gd', 'tests/reference/p17_cards_reference.py', 20, 'P17 cards',
            '3aa51440b791217ff3df834a27f420cf642145a7c8652857e1b2cac82ab20ecd'),
        @('test_p18_cards', 'p18-reference', 'res://tests/run_p18_reference.gd', 'tests/reference/p18_cards_reference.py', 2285, 'P18 specialization',
            '6ed8de285eb444d73cbfc4b31f8b0cb0b15ec98dae7c6b20e003861fcdf5528b'),
        # P19: exact ordered agreement against the calibrated reference.
        # Digest independently reproduced after target tuning.
        @('test_p19_ambitions', 'p19-reference', 'res://tests/run_p19_reference.gd', 'tests/reference/p19_ambitions_reference.py', 280, 'P19 Ambitions', '79f48f41b330f08768f258b965d5e197a6c883f6125af16efb2dde116ac313d0')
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
                @('p15', 'res://tests/p15_layout_probe.gd'), @('p16', 'res://tests/p16_layout_probe.gd'), @('p17', 'res://tests/p17_layout_probe.gd'), @('p18', 'res://tests/p18_layout_probe.gd'),
                @('p19', 'res://tests/p19_layout_probe.gd'))) {
            $layout = 0
            $sizes = @(@('1280x590','1','0,0,0,0',''), @('1600x900','1','0,0,0,0',''), @('2772x1280','2.166','48,20,60,24',''))
            if ($probe[0] -in @('p17','p18','p19')) { $sizes += ,@('960x600','1.5','0,0,0,0','--cards-only=1') }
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
