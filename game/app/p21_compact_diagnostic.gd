extends RefCounted
## Compact P21 player diagnostic candidate (the future 17th entry line,
## Stage C2): the Holy Patronage path of the full P21 replay candidate
## (app/p21_replay_diagnostic.gd play_patronage, called unchanged), played
## twice in memory (no controller, no storage, no user data, no profile, no
## record, no reward, no forced defeat): the packaged checkpoint equal to the
## real prepared Seal, the guided route with every generation encoded and
## continued from the decoded slot, the irreversible Open Control and its
## transition, SECURED_MONTHS more Seals, the cold read of the final
## generation, agreement with the fixture's own simulate_route. On top of
## play_patronage's checks every "patronage-seal" line is re-added here:
## opening + tithe + subsidy - charity = closing, the next month opens at that
## closing, the Lord's coin = his closing - the subsidy, charity = 4 Coin per
## relief point, risk 0 below Unrest 80 and at most 50 %, and exactly
## TRANSITION_MONTHS Seals with a transition. The digest of every line must
## match between the two replays and, once pinned after independent review,
## PINNED_SHA256 (empty: SELF-MATCH, never a self-made pin). The earlier 16
## entry pins are untouched by this file.
const P21Replay := preload("res://app/p21_replay_diagnostic.gd")
const C := preload("res://domain/p21_church.gd")
const Politics := preload("res://domain/p7_politics.gd")
## Stage C2 placeholder: the reviewed compact digest reproduced by two
## independent tests/run_p21_compact_candidate.gd processes. Empty until then.
const PINNED_SHA256 := "5430e22318cec216746c28b9d071e1cb489389f6ea14faeaf7a90e09ee04c457"


static func _j(value: Variant) -> String:
	return JSON.stringify(value, "", true)


## The independent checks over the "patronage-seal" lines: {months,
## church_months, transition_months, tithes, subsidies, charity}, {} on a
## failure.
static func _months(lines: Array, errors: Array[String]) -> Dictionary:
	var sealed := 0
	var church_months := 0
	var transition_months := 0
	var tithes := 0
	var subsidies := 0
	var charity := 0
	var previous_closing := -1
	for text in lines:
		var row: Variant = JSON.parse_string(str(text))
		if not (row is Array) or (row as Array).size() < 23 or str(row[0]) != "patronage-seal":
			continue
		sealed += 1
		var month := int(row[2])
		var status := str(row[4])
		var opening := int(row[6])
		var tithe := int(row[7])
		var subsidy := int(row[8])
		var paid := int(row[9])
		var closing := int(row[10])
		var unrest := int(row[18])
		var risk := int(row[20])
		if risk > Politics.RISK_CAP_BP or (unrest < Politics.SAFE_BELOW and risk != 0):
			errors.append("compact: month %d's risk %d is outside the safe band or the cap" % [month, risk])
		if status == C.NONE:
			continue
		church_months += 1
		if opening + tithe + subsidy - paid != closing or closing < 0 or closing > C.TREASURY_MAX:
			errors.append("compact: month %d's Church ledger does not add up" % month)
		if previous_closing >= 0 and opening != previous_closing:
			errors.append("compact: month %d does not open at the previous closing" % month)
		if int(row[12]) != int(row[11]) - subsidy or int(row[12]) < 0:
			errors.append("compact: month %d's Lord's coin is not his closing less the subsidy" % month)
		if paid != (int(row[13]) + int(row[14])) * C.CHARITY_COST:
			errors.append("compact: month %d's charity is not %d Coin per relief point" % [month, C.CHARITY_COST])
		previous_closing = closing
		transition_months += 1 if int(row[17]) > 0 else 0
		tithes += tithe
		subsidies += subsidy
		charity += paid
	if transition_months > C.TRANSITION_MONTHS:
		errors.append("compact: %d Seals carried a transition, more than %d" % [transition_months, C.TRANSITION_MONTHS])
	return {"months": sealed, "church_months": church_months, "transition_months": transition_months, "tithes": tithes, "subsidies": subsidies,
		"charity": charity}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := []
	var patronage := P21Replay.play_patronage(lines, errors)
	var months: Dictionary = _months(lines, errors) if not patronage.is_empty() else {}
	lines.append(_j(["compact-summary", patronage, months]))
	return {"complete": errors.is_empty() and not patronage.is_empty() and not months.is_empty(), "months": int(months.get("months", 0)),
		"sha256": "\n".join(PackedStringArray(lines)).sha256_text(), "lines": lines.size(), "patronage": patronage, "checks": months, "errors": errors}


## The route the pin is about: every objective met, controlled, the
## transition sealed, SECURED_MONTHS more Seals, the practice's own route
## agreeing, the packaged checkpoint used.
static func _route_ok(result: Dictionary) -> bool:
	var p: Dictionary = result.patronage
	return str(p.get("status", "")) == "complete" and str(p.get("church", "")) == C.CONTROLLED and bool(p.get("practice_agrees", false)) \
		and bool(p.get("checkpoint_used", false)) and int(p.get("secured", 0)) == P21Replay.SECURED_MONTHS \
		and int(result.months) == int(p.get("guided_seals", -1)) + P21Replay.SECURED_MONTHS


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
		"patronage": first.patronage, "checks": first.checks, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P21 church replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P21 church replay: FAIL (independent runs differ)"
	if not result.route:
		var p: Dictionary = result.patronage
		return "P21 church replay: FAIL (Holy Patronage route: %s, %d + %d Seals, practice agrees %s)" % [str(p.get("church", "?")),
			int(p.get("guided_seals", 0)), int(p.get("secured", 0)), str(p.get("practice_agrees", false))]
	if not result.pinned:
		return "P21 church replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P21 church replay: MATCH (%s)" % digest.left(8)
	return "P21 church replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p21_compact", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned, "route": result.route,
		"months": result.months, "lines": result.lines, "sha256": result.sha256, "expected": result.expected, "patronage": result.patronage,
		"checks": result.checks, "errors": result.errors, "status": format_status(result),
	}
