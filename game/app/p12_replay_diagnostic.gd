class_name P12ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P12 balance replay (no storage access, no UI).
##
## Runs twice and independently through the real P12 resolver and codec:
##   * adaptive: P12 Normal from March 1250 sealed ADAPTIVE_MONTHS months by
##     the adaptive strategy (P12Strategy: seasonal reserves, stores, tiered
##     projects, cover for the sick, Normal taxes);
##   * harvest: the Sick harvest challenge's verified route (cover the sick
##     food workers every month), which must complete in December 1253.
## Every month: the forecast equals the Seal and draws nothing; the ledger,
## storage, cover, tax and labor identities hold; the slot round-trips
## through the P12 codec every ROUND_TRIP_EVERY months and at the end. The
## digest covers every Chronicle row, town and score block. PINNED_SHA256
## stays empty until the orchestrator pins an independently observed digest;
## until then the best status is SELF-MATCH.
const SlotScript := preload("res://domain/p12_state.gd")
const Month := preload("res://domain/p12_month.gd")
const Rules := preload("res://domain/p12_rules.gd")
const Strategy := preload("res://app/p12_strategy.gd")
const Codec := preload("res://persistence/p12_generation_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

const ADAPTIVE_MONTHS := 60
const ROUND_TRIP_EVERY := 12
const PINNED_SHA256 := "a1a6be21635d5b76363d2f3689c46406099987e2fd346801b1c6fef06e2a16d2"


## Exact identities of one month record (empty = all hold).
@warning_ignore("integer_division")
static func record_problems(record: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var workforce: Dictionary = record["workforce"]
	var cover: Dictionary = record["cover"]
	var adults: int = workforce["available"]
	if int(workforce["assigned_total"]) + int(workforce["project_workers"]) + int(cover["applied"]) + int(workforce["housing_workers"]) \
			+ int(workforce["idle"]) != adults:
		problems.append("labor is not conserved")
	if int(workforce["working"]) + int(workforce["resting"]) + int(workforce["sick"]) != adults:
		problems.append("working, resting and sick adults do not add up")
	for role in cover["roles"]:
		if int(role["applied"]) > int(role["absent"]) or int(role["applied"]) > int(role["requested"]):
			problems.append("cover above the sick or the request")
	if int(cover["applied"]) > int(cover["pool"]):
		problems.append("cover above the healthy free adults")
	for job in Rules.JOB_IDS:
		if int(workforce["effective"][job]) > int(workforce["assigned"][job]) or int(workforce["assigned"][job]) > int(workforce["capacity"][job]):
			problems.append("effective staff above the places")
	for r in Rules.STORED:
		var s: Dictionary = record["storage"][r]
		var e: Dictionary = record["ledger"][r]
		if int(e["closing"]) > int(s["capacity"]) or int(s["lost"]) != maxi(0, int(s["before_cap"]) - int(s["capacity"])) \
				or int(e["closing"]) + int(s["lost"]) != int(s["before_cap"]):
			problems.append("%s storage does not add up" % r)
	var tax: Dictionary = record["tax"]
	if int(tax["income"]) != (int(tax["working"]) * int(tax["work_rate"]) + int(tax["resting"]) * int(tax["idle_rate"])) / 100 \
			or int(record["ledger"]["coin"]["tax_income"]) != int(tax["income"]):
		problems.append("taxes do not follow from the work")
	if int(record["housing"]["built"]) > 2 or int(record["housing"]["built"]) > int(record["housing"]["desired"]):
		problems.append("more homes than wanted or than two in a month")
	return problems


## Seals one month of slot with plan; checks it and appends its digest line.
static func seal(slot: Variant, plan: Variant, codec: Variant, lines: PackedStringArray, errors: Array[String]) -> Variant:
	var label := "%s month %d" % [slot.scenario, slot.town.month]
	var frozen: Variant = plan.freeze()
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var before_text: String = slot.to_text()
	var forecast := Month.project(slot, frozen)
	if not forecast.is_ok() or [slot.rng.get_draw_count(), slot.events.get_draw_count()] != draws or slot.to_text() != before_text:
		errors.append(label + ": the forecast failed, drew or changed the slot: %s" % [forecast.get_errors()])
		return null
	var step := Month.resolve(slot, frozen)
	if not step.is_ok():
		errors.append(label + ": " + "; ".join(PackedStringArray(step.get_errors())))
		return null
	var record: Dictionary = step.get_outcome()["record"]
	if Rules.record_text(forecast.get_record()) != Rules.record_text(record):
		errors.append(label + ": the forecast differs from its Seal")
		return null
	var problems := record_problems(record)
	if not problems.is_empty():
		errors.append(label + ": " + problems[0])
		return null
	var next: Variant = step.get_state()
	if codec != null and (next.sealed_months() % ROUND_TRIP_EVERY == 0 or next.is_finished()):
		var encode_errors: Array[String] = []
		var text: String = codec.encode(next, step.get_outcome(), encode_errors)
		var back: Variant = codec.decode(text) if not text.is_empty() else null
		if back == null or not back.is_valid() or back.get_state().to_text() != next.to_text():
			errors.append("%s does not round-trip: %s %s" % [label, encode_errors, back.get_errors() if back != null else []])
			return null
	lines.append(JSON.stringify(next.chronicle.back(), "", true) + JSON.stringify(next.town.to_dict(), "", true)
		+ JSON.stringify(next.score, "", true) + next.status + str(next.total))
	return next


static func _adaptive(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("normal")
	var slot: Variant = SlotScript.open_p12("normal", 0, 1, Legacy.empty_ranks())
	for i in ADAPTIVE_MONTHS:
		if slot.is_finished():
			break
		var plan: Variant = Strategy.plan_for("adaptive", slot)
		if plan == null:
			errors.append("adaptive: no plan")
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		slot = next
	return {"status": slot.status, "total": slot.total, "months": slot.sealed_months(), "people": Strategy._people(slot),
		"buildings": slot.town.buildings.duplicate(), "claimed": (slot.score["claimed"] as Array).size()}


## The verified Sick harvest route: cover the sick food workers every month.
static func harvest_route(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("harvest")
	var slot: Variant = SlotScript.open_p12("harvest", 0, 1, Legacy.empty_ranks())
	var food := []
	for i in SlotScript.HARVEST_MONTHS:
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null or not plan.apply_edits({"cover_food": 4}, errors):
			errors.append("harvest: the route's cover was rejected")
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		slot = next
		food.append(slot.town.stocks["food"])
	return {"status": slot.status, "food": food, "months": slot.sealed_months(), "date": slot.month_index()}


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {"adaptive": _adaptive(lines, errors), "harvest": harvest_route(lines, errors)}
	if errors.is_empty() and routes["harvest"].get("status", "") != "complete":
		errors.append("the Sick harvest route did not complete (%s)" % routes["harvest"].get("status", "?"))
	var months := 0
	for key in routes:
		months += int(routes[key].get("months", 0))
	return {"complete": errors.is_empty(), "months": months, "sha256": "\n".join(lines).sha256_text(), "routes": routes, "errors": errors}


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
		"ok": agree and (not pinned or first.sha256 == PINNED_SHA256), "complete": first.complete and second.complete, "agree": agree,
		"pinned": pinned, "months": first.months, "sha256": first.sha256, "expected": PINNED_SHA256, "routes": first.routes, "errors": errors,
	}


static func format_status(result: Dictionary) -> String:
	var digest: String = result.sha256
	if not result.complete:
		return "P12 balance replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P12 balance replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P12 balance replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P12 balance replay: MATCH (%s)" % digest.left(8)
	return "P12 balance replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p12_balance", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"months": result.months, "sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors,
		"status": format_status(result),
	}
