class_name P9ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P9 governing-policy replay (no storage access, no UI).
##
## Runs the fixed P9 fixtures through P9Plan and the P9 run kind, twice and
## independently, with the slots' own fixed political and event streams:
##   * Governance, prepared route: Normal taxes, Full rations and five on
##     food in June 1252, then sealed unchanged until the attempt ends
##     (expected: complete);
##   * Governance, unchanged plan: sealed until the attempt ends (expected:
##     overthrown);
##   * Governance, stalled route: Very low taxes, Full rations and four on
##     food, sealed STALLED_MONTHS months (expected: still active, three safe
##     months counted but the treasury short of its goal);
##   * Normal: up to NORMAL_MONTHS months with the deterministic P4 replay
##     choices (P4ReplayDiagnostic.choices_for_month) and the fixed policy
##     schedule NORMAL_POLICIES (each entry applied only when the family is
##     available that month), stopping at an end.
## Every month the forecast must equal the Seal, the political projection
## must equal the resolved month apart from its roll, the projected policy
## record must equal the sealed one, the forecast must draw nothing, and the
## Seal must draw exactly one political roll and one crisis generation. The
## digest covers every month's climate, opening crises, policies before and
## after, policy record, crisis record, political record, both streams after
## the Seal and the objective, plus the final towns.
## PINNED_SHA256 stays empty until the orchestrator pins an independently
## observed digest; until then the best status is SELF-MATCH, never MATCH.

const Slot := preload("res://domain/p9_state.gd")
const Kind := preload("res://app/p9_run_kind.gd")
const Policy := preload("res://domain/p9_policy.gd")
const Crises := preload("res://domain/p8_crises.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const Wire := preload("res://domain/p4_wire.gd")
const Rules := preload("res://domain/p4_rules.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")

const NORMAL_MONTHS := 96
const GOVERNANCE_LIMIT := 24
const STALLED_MONTHS := 3
## Prepared Governance route as plan choices.
const PREPARED := {"assign_food": 5, "policy_rationing": "full", "policy_taxation": "normal"}
## Stalled Governance route: households are fed, but the treasury barely grows.
const STALLED := {"assign_food": 4, "policy_rationing": "full", "policy_taxation": "very_low"}
## [Normal month number (1-based), family, stance].
const NORMAL_POLICIES := [
	[3, "taxation", "high"], [6, "rationing", "cautious"], [6, "immigration", "welcoming"], [10, "taxation", "very_high"],
	[14, "taxation", "normal"], [14, "rationing", "full"], [20, "immigration", "closed"], [26, "taxation", "low"],
	[30, "immigration", "controlled"], [36, "taxation", "normal"], [40, "rationing", "strict"], [44, "rationing", "full"],
]
const PINNED_SHA256 := "94650074cb3d1893968c6702188cbb03eb276ff6398c9772742837b985c728f0"


## Policy edits of Normal month for slot: the scheduled entries whose family
## may change this month.
static func normal_policy_edits(month: int, slot: Slot) -> Dictionary:
	var edits := {}
	for entry in NORMAL_POLICIES:
		if entry[0] == month and Policy.is_available(slot.eligible, entry[1], slot.month_index()):
			edits[Policy.choice_id(entry[1])] = entry[2]
	return edits


## Seals one month of slot through kind with edits; appends its digest line.
## Returns the next slot, or null after appending to errors.
static func _seal(kind: Kind, slot: Slot, edits: Dictionary, lines: PackedStringArray, errors: Array[String]) -> Slot:
	var view := slot.climate()
	var plan: Variant = kind.open_plan(slot, errors)
	if plan == null or (not edits.is_empty() and not plan.apply_edits(edits, errors)):
		errors.append("%s month %d choices rejected" % [slot.scenario, slot.town.month])
		return null
	var frozen: Variant = plan.freeze()
	var stances: Dictionary = plan.get_policies()
	var political_draws := slot.rng.get_draw_count()
	var event_draws := slot.events.get_draw_count()
	var forecast: Variant = kind.project(slot, frozen)
	var projected := Kind.project_policy_politics(slot, forecast, stances)
	var policy := Kind.project_policy(slot, stances)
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
	if JSON.stringify(policy, "", true) != JSON.stringify(next.policy_record, "", true):
		errors.append("%s month %d policy forecast differs from its Seal" % [slot.scenario, slot.town.month])
		return null
	var probe := slot.events.duplicate_rng()
	Crises.skip_generation(probe)
	var roll := slot.rng.duplicate_rng()
	Politics.draw_roll(roll)
	if not roll.equals(next.rng) or not probe.equals(next.events):
		errors.append("%s month %d did not draw one roll and one generation at Seal" % [slot.scenario, slot.town.month])
		return null
	lines.append(Wire.canonical_text(view, Climate.view_schema()) + Wire.canonical_text(slot.crises, Crises.crises_schema())
		+ Wire.canonical_text(slot.policy, Policy.stances_schema()) + Wire.canonical_text(next.policy_record, Policy.record_schema())
		+ Wire.canonical_text(next.memory, Policy.memory_schema()) + Wire.canonical_text(next.crisis, Crises.record_schema())
		+ Wire.canonical_text(next.politics, Politics.record_schema()) + JSON.stringify(next.rng.to_dict(), "", true)
		+ JSON.stringify(next.events.to_dict(), "", true) + JSON.stringify(next.objective, "", true))
	return next


## Seals scenario until it ends or limit months pass. first: edits of month 1.
static func _route(key: String, first: Dictionary, limit: int, normal: bool, lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var kind := Kind.new(key)
	var slot: Slot = kind.make_initial_state()
	var counts := {"months": 0, "crisis_months": 0, "crises_started": 0, "hardship": 0, "risky": 0, "policy_changes": 0,
		"grievance_months": 0, "max_grievance": 0, "withheld": 0, "max_unrest": slot.political.unrest}
	for i in limit:
		if slot.objective.status != "active":
			break
		var edits := first if i == 0 else {}
		if normal:
			edits = P4Diagnostic.choices_for_month(slot.town.month, slot.town)
			edits.merge(normal_policy_edits(slot.town.month, slot))
		var during := slot.crises.size()
		var next := _seal(kind, slot, edits, lines, errors)
		if next == null:
			break
		var record: Dictionary = next.policy_record
		counts.months += 1
		counts.crisis_months += 1 if during > 0 else 0
		for entry in next.crisis.generation:
			counts.crises_started += 1 if entry.spawned else 0
		counts.hardship += 0 if next.politics.fully_supplied else 1
		counts.risky += 1 if next.politics.risk_bp > 0 else 0
		counts.policy_changes += (record.changed as Array).size()
		counts.grievance_months += 1 if record.grievance > 0 else 0
		counts.max_grievance = maxi(counts.max_grievance, record.grievance)
		counts.max_unrest = maxi(counts.max_unrest, next.politics.unrest_after)
		if record.plan.rationing != "full":
			counts.withheld += 1
		slot = next
	lines.append(slot.town.to_json_text())
	var date := Climate.date_label(slot.climate()) if not slot.climate().is_empty() else ""
	return {"status": slot.objective.status, "met": slot.objective.met, "date": date, "counts": counts,
		"political": slot.political.duplicate(), "policy": slot.policy.duplicate(), "coin": slot.town.stocks["coin"],
		"crises": slot.crises.size(), "draws": slot.rng.get_draw_count(), "event_draws": slot.events.get_draw_count(),
		"final_town": slot.town.to_json_text()}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var prepared := _route("governance", PREPARED, GOVERNANCE_LIMIT, false, lines, errors)
	var unchanged := _route("governance", {}, GOVERNANCE_LIMIT, false, lines, errors)
	var stalled := _route("governance", STALLED, STALLED_MONTHS, false, lines, errors)
	var normal := _route("normal", {}, NORMAL_MONTHS, true, lines, errors)
	var expected: bool = prepared.status == "complete" and unchanged.status == "overthrown" and stalled.status == "active"
	if errors.is_empty() and not expected:
		errors.append("governance routes ended %s, %s and %s (expected complete, overthrown and active)" % [prepared.status, unchanged.status, stalled.status])
	var routes := {"prepared": prepared, "unchanged": unchanged, "stalled": stalled, "normal": normal}
	return {
		"complete": errors.is_empty(),
		"months": prepared.counts.months + unchanged.counts.months + stalled.counts.months + normal.counts.months,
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
		return "P9 policy replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P9 policy replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P9 policy replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P9 policy replay: MATCH (%s)" % digest.left(8)
	return "P9 policy replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	var routes := {}
	for key in result.routes:
		var route: Dictionary = result.routes[key]
		routes[key] = {"status": route.status, "met": route.met, "date": route.date, "counts": route.counts, "political": route.political,
			"policy": route.policy, "coin": route.coin, "crises": route.crises, "draws": route.draws, "event_draws": route.event_draws}
	return {
		"run_kind": "p9_policies", "ok": result.ok, "complete": result.complete, "agree": result.agree,
		"pinned": result.pinned, "months": result.months, "sha256": result.sha256, "expected": result.expected,
		"routes": routes, "errors": result.errors, "status": format_status(result),
	}
