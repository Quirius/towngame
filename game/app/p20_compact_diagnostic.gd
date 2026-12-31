extends RefCounted
## Compact P20 player diagnostic (Debug and the entry point): the Proving
## Ground route of the full P20 replay candidate (app/p20_replay_diagnostic.gd
## play_trial, called unchanged), played twice in memory (no controller, no
## storage, no user data, no forced defeat). Normal is shown to be choosable,
## then Hard is chosen and Thriving population I; the run's genuine Guild
## warm-up cards (else PREFERRED) and the suggested plan; every generation is
## encoded by the real P20 codec and the route continues from the decoded slot;
## EXPECTED_SEALS Seals until the Ambition is secured, then
## P20Replay.SECURED_MONTHS more that must not change it. On top of
## play_trial's own checks every sealed month must report the effective World
## Pressure floor(5p/4) of that month's base pressure p, follow the month
## before it, and carry the final score floor(total x 3/2); the Hard political
## extras are counted. The digest of every line must match between the two
## replays and, once pinned after independent review, PINNED_SHA256 (empty:
## SELF-MATCH, never a self-made pin). The full candidate keeps its own pin.
const P20Replay := preload("res://app/p20_replay_diagnostic.gd")
const P20Slot := preload("res://domain/p20_state.gd")
const D := preload("res://domain/p20_difficulty.gd")
const A := preload("res://domain/p19_ambitions.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
## The verified Proving Ground route (tests/test_p20_controller.gd and
## tests/test_p20_ui_flow.gd P20_ROUTE_SEALS): Seals up to and including the
## one that secures the Ambition.
const EXPECTED_SEALS := 10
## Stage C2 placeholder: the reviewed compact digest reproduced by two
## independent tests/run_p20_compact_candidate.gd processes. Empty until then
## (SELF-MATCH); never filled from this build's own output.
const PINNED_SHA256 := "791ad8cedc73246c3da087dd9810507deac8348cfdd6243848cf1606532f6968"


static func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


## The independent month checks over play_trial's "trial-seal" lines
## (["trial-seal", generation, month after, population, progress, effective,
## unrest_extra, legitimacy_extra, total, final, sha]): {months, peak_pressure,
## political_extras, unrest_extra, legitimacy_extra}, {} on a failure.
@warning_ignore("integer_division")
static func _months(lines: Array, errors: Array[String]) -> Dictionary:
	var opening: Variant = P20Slot.open_p20(0, P20Replay.TRIAL_SERIAL, Legacy.empty_ranks(), Prog.empty_ranks(), A.all_tier_one(), D.open_gates())
	if opening == null:
		errors.append("compact: the Proving Ground opening is invalid")
		return {}
	var month: int = opening.town.month
	var sealed := 0
	var peak := 0
	var extras := 0
	var unrest_extra := 0
	var legitimacy_extra := 0
	for text in lines:
		var row: Variant = JSON.parse_string(str(text))
		if not (row is Array) or (row as Array).size() < 11 or str(row[0]) != "trial-seal":
			continue
		if int(row[2]) != month + 1:
			errors.append("compact: the Seal after month %d is not the next month" % month)
			return {}
		var p := maxi(0, Crises.pressure(Climate.month_index(opening.calendar, month)))
		var effective := int(row[5])
		if effective != p + p / 4:
			errors.append("compact: month %d reports World Pressure %d, not floor(5 x %d / 4)" % [month, effective, p])
		var total := int(row[8])
		if total < 0 or int(row[9]) != total * 3 / 2:
			errors.append("compact: month %d's final score %d is not floor(%d x 3/2)" % [month, int(row[9]), total])
		var u := int(row[6])
		var l := int(row[7])
		if u < 0 or l < 0:
			errors.append("compact: month %d reports a negative Hard political extra" % month)
		extras += 1 if u > 0 or l > 0 else 0
		unrest_extra += u
		legitimacy_extra += l
		peak = maxi(peak, effective)
		sealed += 1
		month += 1
	return {"months": sealed, "peak_pressure": peak, "political_extras": extras, "unrest_extra": unrest_extra, "legitimacy_extra": legitimacy_extra}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := []
	var trial := P20Replay.play_trial(lines, errors)
	var months: Dictionary = _months(lines, errors) if not trial.is_empty() else {}
	lines.append(_j(["compact-summary", trial, months]))
	return {"complete": errors.is_empty() and not trial.is_empty() and not months.is_empty(), "months": int(months.get("months", 0)),
		"sha256": "\n".join(PackedStringArray(lines)).sha256_text(), "lines": lines.size(), "trial": trial, "checks": months, "errors": errors}


## The route the pin is about: Hard, Thriving population I secured after
## EXPECTED_SEALS Seals, SECURED_MONTHS more, every one checked, x1.5 final.
@warning_ignore("integer_division")
static func _route_ok(result: Dictionary) -> bool:
	var trial: Dictionary = result.trial
	return str(trial.get("status", "")) == "complete" and str(trial.get("level", "")) == D.HARD and str(trial.get("family", "")) == P20Replay.TRIAL_FAMILY \
		and int(trial.get("seals", 0)) == EXPECTED_SEALS and int(trial.get("secured", 0)) == P20Replay.SECURED_MONTHS \
		and int(result.months) == EXPECTED_SEALS + P20Replay.SECURED_MONTHS and int(trial.get("final_score", -1)) == int(trial.get("base_score", 0)) * 3 / 2


static func run() -> Dictionary:
	var first := replay()
	var second := replay()
	var agree: bool = first.complete and second.complete and first.sha256 == second.sha256
	var pinned := not PINNED_SHA256.is_empty()
	var errors: Array[String] = []
	errors.append_array(first.errors)
	if first.complete and not second.complete:
		errors.append("the second replay is incomplete")
		errors.append_array(second.errors)
	elif first.complete and not agree:
		errors.append("independent replays differ")
	var route: bool = first.complete and _route_ok(first)
	return {
		"ok": agree and route and (not pinned or first.sha256 == PINNED_SHA256), "complete": first.complete and second.complete, "agree": agree,
		"pinned": pinned, "route": route, "months": first.months, "lines": first.lines, "sha256": first.sha256, "expected": PINNED_SHA256,
		"trial": first.trial, "checks": first.checks, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P20 difficulty replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P20 difficulty replay: FAIL (independent runs differ)"
	if not result.route:
		var trial: Dictionary = result.trial
		return "P20 difficulty replay: FAIL (Proving Ground route: %s, %d + %d Seals, expected hard, %d + %d)" % [str(trial.get("level", "?")),
			int(trial.get("seals", 0)), int(trial.get("secured", 0)), EXPECTED_SEALS, P20Replay.SECURED_MONTHS]
	if not result.pinned:
		return "P20 difficulty replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P20 difficulty replay: MATCH (%s)" % digest.left(8)
	return "P20 difficulty replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p20_compact", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned, "route": result.route,
		"months": result.months, "lines": result.lines, "sha256": result.sha256, "expected": result.expected, "trial": result.trial, "checks": result.checks,
		"errors": result.errors, "status": format_status(result),
	}
