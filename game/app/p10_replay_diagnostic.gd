class_name P10ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P10 Chronicle and score replay (no storage access,
## no UI).
##
## Runs the fixed P10 settlements through the P10 run kind, twice and
## independently, with the slots' own fixed political and event streams:
##   * Score challenge, prepared route: Normal taxes, Full rations and five on
##     food in June 1252 (expected: complete with 152 points);
##   * Score challenge, unchanged plan (expected: overthrown in July with the
##     20 points of June kept);
##   * Score challenge, underfed route: Normal taxes, Full rations and four
##     on food (expected: failed with 130 points after three survived months);
##   * Normal, steady route: Food 12, Wood 8, Stone 4 and Closed immigration
##     in March 1250, then unchanged for up to STEADY_MONTHS months (a
##     Chronicle of more than 100 months; its outcome is digested, and
##     test_p10_rules asserts that it is still active);
##   * Normal, P9 schedule: the P9 replay's choices and policy schedule until
##     the run ends (expected: overthrown), whose final record must be valid.
## Every month the contingent estimate of the forecast must equal the sealed
## row's score facts (and its points when the Seal survived), the forecast
## must draw nothing, the row must be P10Chronicle.row() of the sealed month,
## the whole Chronicle must validate and the slot must round-trip through the
## P10 codec in memory. The digest covers every row, status and total.
## PINNED_SHA256 stays empty until the orchestrator pins an independently
## observed digest; until then the best status is SELF-MATCH, never MATCH.

const ChronicleSlot := preload("res://domain/p10_state.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")
const Kind := preload("res://app/p10_run_kind.gd")
const Codec := preload("res://persistence/p10_generation_codec.gd")
const RecordBook := preload("res://app/p10_record_book.gd")
const RecordsCodec := preload("res://persistence/p10_records_codec.gd")
const PolicyReplay := preload("res://app/p9_replay_diagnostic.gd")
const P4Diagnostic := preload("res://app/p4_replay_diagnostic.gd")

const STEADY_MONTHS := 120
const SCHEDULE_LIMIT := 96
const CHALLENGE_LIMIT := 6
## The slot round-trips through the P10 codec every this many months and at
## the end of a route (in memory; keeps the Debug replay quick on a phone).
const ROUND_TRIP_EVERY := 12
const PREPARED := {"assign_food": 5, "policy_rationing": "full", "policy_taxation": "normal"}
const UNDERFED := {"assign_food": 4, "policy_rationing": "full", "policy_taxation": "normal"}
const STEADY := {"assign_food": 12, "assign_stone": 4, "assign_wood": 8, "policy_immigration": "closed"}
## [route, status, total] the fixed challenge routes must reach.
const EXPECTED := [["prepared", "complete", 152], ["unchanged", "overthrown", 20], ["underfed", "failed", 130]]
const PINNED_SHA256 := "f4d1c061566211b94ab1f310926dda9078956346ae525e1e2669aa529135fb7e"


static func make_kind(key: String) -> Kind:
	var kind := Kind.new(ChronicleSlot.NESTED[key])
	kind.slot_key = key
	return kind


## Seals one month of slot through kind with edits; appends its digest line.
## Returns the next slot, or null after appending to errors.
static func _seal(kind: Kind, codec: Codec, slot: ChronicleSlot, edits: Dictionary, lines: PackedStringArray, errors: Array[String]) -> ChronicleSlot:
	var plan: Variant = kind.open_plan(slot, errors)
	if plan == null or (not edits.is_empty() and not plan.apply_edits(edits, errors)):
		errors.append("%s month %d choices rejected" % [slot.slot_key, slot.town.month])
		return null
	var frozen: Variant = plan.freeze()
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var forecast: Variant = kind.project(slot, frozen)
	var estimate := Chronicle.estimate(forecast.get_record() if forecast != null and forecast.is_ok() else {}, slot.town.fixture_inputs, slot.month_index())
	if [slot.rng.get_draw_count(), slot.events.get_draw_count()] != draws or estimate.is_empty():
		errors.append("%s month %d estimate drew from a stream or is missing" % [slot.slot_key, slot.town.month])
		return null
	var step: Variant = kind.resolve(slot, frozen)
	if not step.is_ok():
		errors.append_array(step.get_errors())
		return null
	var next: ChronicleSlot = step.get_state()
	var month: Dictionary = next.chronicle.back()
	for key in estimate:
		if key != "points" and estimate[key] != month[key]:
			errors.append("%s month %d estimate %s differs from its Seal" % [slot.slot_key, slot.town.month, key])
			return null
	if month.points != (estimate.points if month.survived else 0) or month.total != slot.total + month.points or next.total != month.total:
		errors.append("%s month %d points differ from the estimate or the total" % [slot.slot_key, slot.town.month])
		return null
	var previous: int = slot.total
	if Chronicle.canonical(Chronicle.row(next, step.get_outcome(), previous), Chronicle.row_schema()) != Chronicle.canonical(month, Chronicle.row_schema()):
		errors.append("%s month %d row does not recompute" % [slot.slot_key, slot.town.month])
		return null
	var problems := Chronicle.validate(next.chronicle, next.folded, next.opening_facts())
	if not problems.is_empty():
		errors.append("%s month %d chronicle invalid: %s" % [slot.slot_key, slot.town.month, problems[0]])
		return null
	if next.sealed_months() % ROUND_TRIP_EVERY == 0 or next.is_finished():
		var encode_errors: Array[String] = []
		var text := codec.encode(next, step.get_outcome(), encode_errors)
		var back: Variant = codec.decode(text) if not text.is_empty() else null
		if back == null or not back.is_valid() or back.get_state().total != next.total or back.get_state().status != next.status:
			errors.append("%s month %d does not round-trip: %s" % [slot.slot_key, slot.town.month, encode_errors])
			return null
	lines.append(Chronicle.canonical(month, Chronicle.row_schema()) + next.status + str(next.total))
	return next


## Seals slot key until it ends or limit months pass. first: edits of month 1;
## schedule: use the P9 Normal choices and policy schedule every month.
static func _route(key: String, first: Dictionary, limit: int, schedule: bool, lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var kind := make_kind(key)
	var codec := Codec.new(key)
	var slot: ChronicleSlot = kind.make_initial_state()
	for i in limit:
		if slot.is_finished():
			break
		var edits := first if i == 0 else {}
		if schedule:
			edits = P4Diagnostic.choices_for_month(slot.town.month, slot.town)
			edits.merge(PolicyReplay.normal_policy_edits(slot.town.month, slot))
		var next := _seal(kind, codec, slot, edits, lines, errors)
		if next == null:
			break
		slot = next
	var summary := Chronicle.summary(slot.chronicle, slot.folded)
	var record := RecordBook.record_of(slot)
	if not record.is_empty() and not RecordsCodec.record_errors(record).is_empty():
		errors.append("%s final record invalid: %s" % [key, RecordsCodec.record_errors(record)])
	lines.append(JSON.stringify(summary, "", true) + JSON.stringify(record, "", true))
	return {"status": slot.status, "total": slot.total, "months": summary.months, "survived": summary.survived,
		"peak_population": summary.peak_population, "peak_development": summary.peak_development, "record": not record.is_empty()}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {
		"prepared": _route("scoring", PREPARED, CHALLENGE_LIMIT, false, lines, errors),
		"unchanged": _route("scoring", {}, CHALLENGE_LIMIT, false, lines, errors),
		"underfed": _route("scoring", UNDERFED, CHALLENGE_LIMIT, false, lines, errors),
		"steady": _route("normal", STEADY, STEADY_MONTHS, false, lines, errors),
		"schedule": _route("normal", {}, SCHEDULE_LIMIT, true, lines, errors),
	}
	if errors.is_empty():
		for expected in EXPECTED:
			var route: Dictionary = routes[expected[0]]
			if route.status != expected[1] or route.total != expected[2]:
				errors.append("%s ended %s with %d points (expected %s with %d)" % [expected[0], route.status, route.total, expected[1], expected[2]])
		if routes.schedule.status != "overthrown" or not routes.schedule.record:
			errors.append("scheduled Normal route ended %s without a record" % routes.schedule.status)
	var months := 0
	for key in routes:
		months += routes[key].months
	return {"complete": errors.is_empty(), "months": months, "sha256": "\n".join(lines).sha256_text(), "routes": routes, "errors": errors}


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
		return "P10 chronicle replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P10 chronicle replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P10 chronicle replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P10 chronicle replay: MATCH (%s)" % digest.left(8)
	return "P10 chronicle replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p10_chronicle", "ok": result.ok, "complete": result.complete, "agree": result.agree,
		"pinned": result.pinned, "months": result.months, "sha256": result.sha256, "expected": result.expected,
		"routes": result.routes, "errors": result.errors, "status": format_status(result),
	}
