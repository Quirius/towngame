class_name P7ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P7 political replay (no storage access, no UI).
##
## Runs the fixed P7 fixtures through P4Plan and the P7 run kind, twice and
## independently, with the slots' own fixed political stream:
##   * Political crisis, prepared route: Food 10, Wood 6, Stone 0 in March
##     1250, then sealed unchanged until the attempt ends (expected: complete);
##   * Political crisis, unchanged plan: sealed until the attempt ends
##     (expected: overthrown);
##   * Normal: up to NORMAL_MONTHS months with the deterministic P4 replay
##     choices (P4ReplayDiagnostic.choices_for_month), stopping at an end.
## Every month the political projection of the exact forecast must equal the
## resolved political month apart from its roll, and exactly one bounded roll
## must be drawn. The digest covers every month's climate, political record,
## stream after the Seal and objective, plus the final towns.
## PINNED_SHA256 stays empty until the orchestrator pins an independently
## observed digest; until then the best status is SELF-MATCH, never MATCH.

const Slot := preload("res://domain/p7_state.gd")
const Kind := preload("res://app/p7_run_kind.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")

const NORMAL_MONTHS := 60
const CRISIS_LIMIT := 24
## Prepared crisis route as P4 plan choices (assign_food, assign_stone, assign_wood).
const PREPARED := {"assign_food": 10, "assign_stone": 0, "assign_wood": 6}
const PINNED_SHA256 := "6dc7f9590a275723885aa70388599d5b0847863ca41f86f5342133200a7d52ed"


## Seals one month of slot through kind with edits; appends its digest line.
## Returns the next slot, or null after appending to errors.
static func _seal(kind: Kind, slot: Slot, edits: Dictionary, lines: PackedStringArray, errors: Array[String]) -> Slot:
	var view := slot.climate()
	var plan: Variant = kind.open_plan(slot, errors)
	if plan == null or (not edits.is_empty() and not plan.apply_edits(edits, errors)):
		errors.append("%s month %d choices rejected" % [slot.scenario, slot.town.month])
		return null
	var frozen: Variant = plan.freeze()
	var forecast: Variant = kind.project(slot, frozen)
	var projected := Kind.project_politics(slot, forecast)
	var draws := slot.rng.get_draw_count()
	var step: Variant = kind.resolve(slot, frozen)
	if not step.is_ok():
		errors.append_array(step.get_errors())
		return null
	var next: Slot = step.get_state()
	var resolved: Dictionary = next.politics.duplicate()
	resolved.roll = 0
	resolved.overthrown = false
	if not forecast.is_ok() or Rules.record_text(forecast.get_record()) != Rules.record_text(step.get_outcome().record):
		errors.append("%s month %d forecast differs from its Seal" % [slot.scenario, slot.town.month])
		return null
	if JSON.stringify(projected, "", true) != JSON.stringify(resolved, "", true):
		errors.append("%s month %d political forecast differs from its Seal" % [slot.scenario, slot.town.month])
		return null
	if slot.rng.get_draw_count() != draws or next.rng.get_draw_count() <= draws:
		errors.append("%s month %d did not draw exactly one roll at Seal" % [slot.scenario, slot.town.month])
		return null
	lines.append(Wire.canonical_text(view, Climate.view_schema()) + Wire.canonical_text(next.politics, Politics.record_schema())
		+ JSON.stringify(next.rng.to_dict(), "", true) + JSON.stringify(next.objective, "", true))
	return next


## Seals scenario until it ends or limit months pass. first: edits of month 1.
static func _route(key: String, first: Dictionary, limit: int, use_p4_choices: bool, lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var kind := Kind.new(key)
	var slot: Slot = kind.make_initial_state()
	var counts := {"months": 0, "safe": 0, "risky": 0, "hardship": 0, "max_unrest": slot.political.unrest,
		"min_legitimacy": slot.political.legitimacy, "overrides": 0}
	for i in limit:
		if slot.objective.status != "active":
			break
		var edits := first if i == 0 else {}
		if use_p4_choices:
			edits = P4Diagnostic.choices_for_month(slot.town.month, slot.town)
		var next := _seal(kind, slot, edits, lines, errors)
		if next == null:
			break
		var month: Dictionary = next.politics
		counts.months += 1
		counts.safe += 1 if month.unrest_after < Politics.SAFE_BELOW else 0
		counts.risky += 1 if month.risk_bp > 0 else 0
		counts.hardship += 0 if month.fully_supplied else 1
		counts.overrides += 1 if month.diverted > 0 else 0
		counts.max_unrest = maxi(counts.max_unrest, month.unrest_after)
		counts.min_legitimacy = mini(counts.min_legitimacy, month.legitimacy_after)
		slot = next
	lines.append(slot.town.to_json_text())
	var date := Climate.date_label(slot.climate()) if not slot.climate().is_empty() else ""
	return {"status": slot.objective.status, "date": date, "counts": counts, "political": slot.political.duplicate(),
		"draws": slot.rng.get_draw_count(), "final_town": slot.town.to_json_text()}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var prepared := _route("crisis", PREPARED, CRISIS_LIMIT, false, lines, errors)
	var unchanged := _route("crisis", {}, CRISIS_LIMIT, false, lines, errors)
	var normal := _route("normal", {}, NORMAL_MONTHS, true, lines, errors)
	var expected: bool = prepared.status == "complete" and unchanged.status == "overthrown"
	if errors.is_empty() and not expected:
		errors.append("crisis routes ended %s and %s (expected complete and overthrown)" % [prepared.status, unchanged.status])
	var routes := {"prepared": prepared, "unchanged": unchanged, "normal": normal}
	return {
		"complete": errors.is_empty(), "months": prepared.counts.months + unchanged.counts.months + normal.counts.months,
		"sha256": "\n".join(lines).sha256_text(), "routes": routes, "errors": errors,
	}


## Two independent replays. ok: both complete, equal and, once pinned, equal
## to the pin.
static func run() -> Dictionary:
	var first := replay()
	var second := replay()
	var agree: bool = first.complete and second.complete and first.sha256 == second.sha256
	var pinned := not PINNED_SHA256.is_empty()
	var errors: Array[String] = []
	errors.append_array(first.errors)
	if not agree and first.complete:
		errors.append("independent replays differ")
	return {
		"ok": agree and (not pinned or first.sha256 == PINNED_SHA256),
		"complete": first.complete and second.complete, "agree": agree, "pinned": pinned,
		"months": first.months, "sha256": first.sha256, "expected": PINNED_SHA256,
		"routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P7 political replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P7 political replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P7 political replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P7 political replay: MATCH (%s)" % digest.left(8)
	return "P7 political replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	var routes := {}
	for key in result.routes:
		var route: Dictionary = result.routes[key]
		routes[key] = {"status": route.status, "date": route.date, "counts": route.counts, "political": route.political, "draws": route.draws}
	return {
		"run_kind": "p7_political", "ok": result.ok, "complete": result.complete, "agree": result.agree,
		"pinned": result.pinned, "months": result.months, "sha256": result.sha256, "expected": result.expected,
		"routes": routes, "errors": result.errors, "status": format_status(result),
	}
