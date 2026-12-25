class_name P8ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P8 crisis replay (no storage access, no UI).
##
## Runs the fixed P8 fixtures through P4Plan and the P8 run kind, twice and
## independently, with the slots' own fixed political and event streams:
##   * Compound crisis, prepared route: Food 18, Wood 6, Stone 0 in March
##     1256, then sealed unchanged until the attempt ends (expected: complete);
##   * Compound crisis, unchanged plan: sealed until the attempt ends
##     (expected: overthrown);
##   * Normal: up to NORMAL_MONTHS months with the deterministic P4 replay
##     choices (P4ReplayDiagnostic.choices_for_month), stopping at an end.
## Every month the forecast must equal the Seal, the political projection
## must equal the resolved month apart from its roll, the forecast and the
## crisis effects must draw nothing, and the Seal must draw exactly one
## political roll and exactly one crisis generation. The digest covers every
## month's climate, opening crises, crisis record, political record, both
## streams after the Seal and the objective, plus the final towns.
## PINNED_SHA256 stays empty until the orchestrator pins an independently
## observed digest; until then the best status is SELF-MATCH, never MATCH.

const Slot := preload("res://domain/p8_state.gd")
const Kind := preload("res://app/p8_run_kind.gd")
const P7Kind := preload("res://app/p7_run_kind.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")

const NORMAL_MONTHS := 96
const COMPOUND_LIMIT := 24
## Prepared compound route as P4 plan choices (assign_food, assign_stone, assign_wood).
const PREPARED := {"assign_food": 18, "assign_stone": 0, "assign_wood": 6}
const PINNED_SHA256 := "dab0a4902ae9fcb65ac77b7e940dc09ab1d1d4f2d0e896f9c8cd2885d1cf4530"


## Seals one month of slot through kind with edits; appends its digest line.
## Returns the next slot, or null after appending to errors.
static func _seal(kind: Kind, slot: Slot, edits: Dictionary, lines: PackedStringArray, errors: Array[String]) -> Slot:
	var view := slot.climate()
	var plan: Variant = kind.open_plan(slot, errors)
	if plan == null or (not edits.is_empty() and not plan.apply_edits(edits, errors)):
		errors.append("%s month %d choices rejected" % [slot.scenario, slot.town.month])
		return null
	var frozen: Variant = plan.freeze()
	var political_draws := slot.rng.get_draw_count()
	var event_draws := slot.events.get_draw_count()
	var forecast: Variant = kind.project(slot, frozen)
	var projected := P7Kind.project_politics(slot, forecast)
	var effects: Dictionary = {}
	if forecast.is_ok():
		effects = Crises.effects(forecast.get_record(), Kind.month_modifiers(slot), slot.town.fixture_inputs)
	if slot.rng.get_draw_count() != political_draws or slot.events.get_draw_count() != event_draws:
		errors.append("%s month %d forecast drew from a stream" % [slot.scenario, slot.town.month])
		return null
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
	var sealed_effects := Crises.effects(step.get_outcome().record, Kind.month_modifiers(slot), slot.town.fixture_inputs)
	if JSON.stringify(effects, "", true) != JSON.stringify(sealed_effects, "", true):
		errors.append("%s month %d crisis effects differ from its Seal" % [slot.scenario, slot.town.month])
		return null
	var probe := slot.events.duplicate_rng()
	Crises.skip_generation(probe)
	if next.rng.get_draw_count() <= political_draws or not probe.equals(next.events):
		errors.append("%s month %d did not draw one roll and one generation at Seal" % [slot.scenario, slot.town.month])
		return null
	lines.append(Wire.canonical_text(view, Climate.view_schema()) + Wire.canonical_text(slot.crises, Crises.crises_schema())
		+ Wire.canonical_text(next.crisis, Crises.record_schema()) + Wire.canonical_text(next.politics, Politics.record_schema())
		+ JSON.stringify(next.rng.to_dict(), "", true) + JSON.stringify(next.events.to_dict(), "", true)
		+ JSON.stringify(next.objective, "", true))
	return next


## Seals scenario until it ends or limit months pass. first: edits of month 1.
static func _route(key: String, first: Dictionary, limit: int, use_p4_choices: bool, lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var kind := Kind.new(key)
	var slot: Slot = kind.make_initial_state()
	var counts := {"months": 0, "crisis_months": 0, "overlap_months": 0, "crises_started": 0, "hardship": 0, "risky": 0,
		"max_unrest": slot.political.unrest, "max_pressure": Crises.pressure(slot.month_index())}
	for i in limit:
		if slot.objective.status != "active":
			break
		var edits := first if i == 0 else {}
		if use_p4_choices:
			edits = P4Diagnostic.choices_for_month(slot.town.month, slot.town)
		var during := slot.crises.size()
		var next := _seal(kind, slot, edits, lines, errors)
		if next == null:
			break
		counts.months += 1
		counts.crisis_months += 1 if during > 0 else 0
		counts.overlap_months += 1 if during > 1 else 0
		for entry in next.crisis.generation:
			counts.crises_started += 1 if entry.spawned else 0
		counts.hardship += 0 if next.politics.fully_supplied else 1
		counts.risky += 1 if next.politics.risk_bp > 0 else 0
		counts.max_unrest = maxi(counts.max_unrest, next.politics.unrest_after)
		counts.max_pressure = maxi(counts.max_pressure, next.crisis.pressure_next)
		slot = next
	lines.append(slot.town.to_json_text())
	var date := Climate.date_label(slot.climate()) if not slot.climate().is_empty() else ""
	return {"status": slot.objective.status, "date": date, "counts": counts, "political": slot.political.duplicate(),
		"crises": slot.crises.size(), "draws": slot.rng.get_draw_count(), "event_draws": slot.events.get_draw_count(),
		"final_town": slot.town.to_json_text()}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var prepared := _route("compound", PREPARED, COMPOUND_LIMIT, false, lines, errors)
	var unchanged := _route("compound", {}, COMPOUND_LIMIT, false, lines, errors)
	var normal := _route("normal", {}, NORMAL_MONTHS, true, lines, errors)
	var expected: bool = prepared.status == "complete" and unchanged.status == "overthrown"
	if errors.is_empty() and not expected:
		errors.append("compound routes ended %s and %s (expected complete and overthrown)" % [prepared.status, unchanged.status])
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
		return "P8 crisis replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P8 crisis replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P8 crisis replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P8 crisis replay: MATCH (%s)" % digest.left(8)
	return "P8 crisis replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	var routes := {}
	for key in result.routes:
		var route: Dictionary = result.routes[key]
		routes[key] = {"status": route.status, "date": route.date, "counts": route.counts, "political": route.political,
			"crises": route.crises, "draws": route.draws, "event_draws": route.event_draws}
	return {
		"run_kind": "p8_crises", "ok": result.ok, "complete": result.complete, "agree": result.agree,
		"pinned": result.pinned, "months": result.months, "sha256": result.sha256, "expected": result.expected,
		"routes": routes, "errors": result.errors, "status": format_status(result),
	}
