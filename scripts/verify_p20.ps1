param(
    [string]$Godot = 'C:\Dev\_scratch\TownGame_M0_tools_4_8\editor\Godot_v4.8-stable_win64_console.exe',
    # Suites to run instead of the Stage B set (base names, e.g. test_p20_ui_flow).
    [string[]]$Only = @(),
    # Also run the windowed native layout probes (P19 parity and P20) at 1280x590, 1600x900 and POCO 2772x1280 with insets, plus 960x600 x1.5 dialogs only (needs a GPU window).
    [switch]$Native,
    # Skip the entry-point diagnostic (the 15 earlier replay lines and the compact P20 line through the P20 main scene).
    [switch]$NoDiagnostic,
    # STAGE C2 PLACEHOLDER (Dot): the reviewed compact P20 replay digest (two independent
    # tests/run_p20_compact_candidate.gd processes; also app/p20_compact_diagnostic.gd PINNED_SHA256).
    # Empty: the diagnostic step fails on purpose after printing the digest (never a self-made pin).
    [string]$P20CompactPin = '791ad8cedc73246c3da087dd9810507deac8348cfdd6243848cf1606532f6968'
)
# P20 Stage B verification (the P20 player scene). Every run uses a new,
# confirmed disposable user data directory (APPDATA, LOCALAPPDATA, TEMP, TMP
# and TOWNGAME_TEST_ROOT point into game/build/verify-<GUID>), so no real
# player save is ever listed, read or written. Runs the P20 UI suite, the four
# Stage A P20 suites and the P19 and P18 UI suites as parity; the P18, P19 and
# P20 cold create/reopen pairs in that order (each round trip opens the
# earlier Normal save left by the pair before it); the entry-point diagnostic
# through the P20 main scene (all 15 earlier replay lines must MATCH their
# unchanged pins, then the compact P20 difficulty replay as the 16th line must
# MATCH -P20CompactPin and agree with a separate run_p20_compact_candidate.gd
# process); and with -Native the P19 and P20 layout probes. Nothing is
# exported, installed, committed or pushed. The full regression of every
# suite, cold pair, reference, pin and probe is scripts/verify_p20_full.ps1.
$ErrorActionPreference = 'Stop'
$root = Split-Path -Parent $PSScriptRoot
$game = Join-Path $root 'game'
$testDir = Join-Path $game ('build\verify-' + [guid]::NewGuid().ToString('N'))
$previous = @{}
foreach ($name in 'APPDATA','LOCALAPPDATA','TEMP','TMP','TOWNGAME_TEST_ROOT') {
    $previous[$name] = [Environment]::GetEnvironmentVariable($name, 'Process')
}
if (-not $Only.Count) {
    $Only = @('test_p20_ui_flow','test_p20_difficulty','test_p20_rules','test_p20_persistence','test_p20_controller','test_p19_ui_flow','test_p18_ui_flow')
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
function Invoke-ColdPair([string]$Script, [string]$Prefix, [int]$Slots, [int]$PerSlot) {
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
    $pattern = '^p(17|18|19|20) (files|cards|offer|report|ambition|difficulty) '
    $cardLines = @($created -match $pattern)
    if (($cardLines -join "`n") -cne (@($reopened -match $pattern) -join "`n")) {
        throw "$Prefix saved files, cards, offer, report, Ambition or difficulty changed across processes"
    }
    if ($cardLines.Count -ne $PerSlot * $Slots) { throw "$Prefix comparison lines missing" }
    $counted = 0
    foreach ($run in @($created + $reopened) -match '^cold ') {
        if ($run -notmatch ': ([1-9]\d*) checks, 0 failures$') { throw "$Prefix cold checks incomplete: $run" }
        $counted += [int]$Matches[1]
        $run | Out-Host
    }
    if ($counted -eq 0 -or @(@($created + $reopened) -match '^cold ').Count -ne 2) { throw "$Prefix cold summaries missing" }
    $reports | Out-Host
    $cardLines | Out-Host
    @($created + $reopened) -match '^p(17|18|19|20) (route|timing) ' | Out-Host
    return $counted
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
    $total = 0
    foreach ($name in $Only) {
        $path = Join-Path $game ('tests\' + $name + '.gd')
        if (-not (Test-Path -LiteralPath $path)) { throw "Unmatched suite name $name" }
        $lines = Invoke-TownGameHeadless $name @('--script', ('res://tests/' + $name + '.gd'))
        $result = @($lines -match '([1-9]\d*) checks, 0 failures$')
        if ($result.Count -ne 1 -or $result[0] -notmatch '([1-9]\d*) checks, 0 failures$') { throw "Missing passing summary for $name" }
        $total += [int]$Matches[1]
        Write-Output $result[0]
        $lines | Where-Object { $_ -match '(Ambition Trial|Proving Ground|Guild Charter|Charter Year) (route|timing)|^p20 trial (route|timing)|^test_p20_rules: (copied seal|hard run)' } | Out-Host
    }
    Write-Output "$($Only.Count) suites, $total checks, 0 failures"
    $cold = 0
    $pairs = @(
        @('test_p18_ui_flow', 'res://tests/p18_cold_reopen.gd', 'cold-p18', 2, 4),
        @('test_p19_ui_flow', 'res://tests/p19_cold_reopen.gd', 'cold-p19', 2, 5),
        # P20 after P19 (its round trip opens the P19 Normal save left by cold-p19).
        @('test_p20_ui_flow', 'res://tests/p20_cold_reopen.gd', 'cold-p20', 2, 6)
    )
    foreach ($pair in $pairs) {
        if ($pair[0] -in $Only) {
            $cold += Invoke-ColdPair $pair[1] $pair[2] $pair[3] $pair[4]
        }
    }
    if ($cold -gt 0) { Write-Output "Separate create/reopen processes: $cold checks, 0 failures" }
    if (-not $NoDiagnostic) {
        # The P20 main scene runs P19's diagnostic unchanged: every earlier pin must MATCH.
        Invoke-TownGameHeadless 'startup' @('--quit-after','6') | Out-Null
        $cli = Invoke-TownGameHeadless 'diagnostic' @('--','--towngame-replay-diagnostic')
        $expected = @('MATCH \(bba281d0\)', 'P6 seasonal replay: MATCH \(8c603b11', 'P7 political replay: MATCH \(6dc7f959', 'P8 crisis replay: MATCH \(dab0a490',
            'P9 policy replay: MATCH \(94650074\)', 'P10 chronicle replay: MATCH \(f4d1c061', 'P11 legacy replay: MATCH \(b5e85ffa\)', 'P12 balance replay: MATCH \(a1a6be21\)',
            'P13 market replay: MATCH \(a158cea2\)', 'P14 production replay: MATCH \(aaf1579e\)', 'P15 research replay: MATCH \(a388c579\)', 'P16 geography replay: MATCH \(429063c2\)',
            'P17 cards replay: MATCH \(825aaa8b\)', 'P18 cards replay: MATCH \(ef88a140\)', 'P19 ambitions replay: MATCH \(988cfb0b')
        foreach ($need in $expected) {
            if (@($cli -match $need).Count -lt 1) { throw "Entry diagnostic through the P20 scene lacks $need" }
        }
        $diagnostics = @($cli -match '^towngame P\d+ .*replay diagnostic: ')
        if ($diagnostics.Count -ne 16) { throw "Entry diagnostic prints $($diagnostics.Count) replay lines, not the 15 earlier ones and the P20 line" }
        if (@($diagnostics[0..14] | Where-Object { $_ -match '^towngame P20 ' }).Count -ne 0 -or $diagnostics[15] -notmatch '^towngame P20 difficulty replay diagnostic: ') {
            throw 'The P20 difficulty replay is not the 16th entry diagnostic line'
        }
        Write-Output 'Entry-point diagnostic through the P20 main scene: 15 earlier replay lines MATCH their unchanged pins'
        # The compact P20 line: complete, agreeing, on its route, the same digest in a separate process, then the reviewed pin.
        $p20 = $diagnostics[15]
        if ($p20 -notmatch '"run_kind":"p20_compact"' -or $p20 -notmatch '"complete":true' -or $p20 -notmatch '"agree":true' -or $p20 -notmatch '"route":true' -or $p20 -notmatch '"months":12[,}]' -or $p20 -notmatch '"sha256":"([0-9a-f]{64})"') {
            throw "Entry P20 compact diagnostic failed: $p20"
        }
        $p20Digest = $Matches[1]
        $compact = @(Invoke-TownGameHeadless 'p20-compact-candidate' @('--script','res://tests/run_p20_compact_candidate.gd'))
        $compact | Where-Object { $_ -match '^p20 compact candidate (status|digest|lines|timing) ' } | Out-Host
        $digestLine = @($compact -match '^p20 compact candidate digest ([0-9a-f]{64})$')
        if ($digestLine.Count -ne 1 -or $digestLine[0] -notmatch ' ([0-9a-f]{64})$' -or $Matches[1] -cne $p20Digest) { throw 'P20 compact replay digest differs across processes' }
        if ($P20CompactPin -cnotmatch '^[0-9a-f]{64}$') { throw "P20 compact replay $p20Digest agrees across processes but no reviewed pin was given (-P20CompactPin, Stage C2 placeholder)" }
        $source = Get-Content -LiteralPath (Join-Path $game 'app\p20_compact_diagnostic.gd') -Raw
        if (-not $source.Contains("const PINNED_SHA256 := `"$P20CompactPin`"")) { throw 'app/p20_compact_diagnostic.gd PINNED_SHA256 is not -P20CompactPin' }
        if ($p20Digest -cne $P20CompactPin -or $p20 -notmatch 'P20 difficulty replay: MATCH \(' -or $p20 -notmatch '"pinned":true' -or $p20 -notmatch '"ok":true') {
            throw "P20 compact replay digest $p20Digest is not the reviewed $P20CompactPin"
        }
        Write-Output "P20 difficulty replay (compact) MATCH $p20Digest (entry point and separate process agree)"
    }
    if ($Native) {
        foreach ($probe in @(@('p19', 'res://tests/p19_layout_probe.gd'), @('p20', 'res://tests/p20_layout_probe.gd'))) {
            $layout = 0
            $sizes = @(@('1280x590','1','0,0,0,0',''), @('1600x900','1','0,0,0,0',''), @('2772x1280','2.166','48,20,60,24',''), @('960x600','1.5','0,0,0,0','--cards-only=1'))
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
} finally {
    foreach ($name in $previous.Keys) {
        [Environment]::SetEnvironmentVariable($name, $previous[$name], 'Process')
    }
}
