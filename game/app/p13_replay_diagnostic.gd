class_name P13ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P13 Regional Market replay (no storage access, no
## UI).
##
## Runs twice and independently through the real P13 resolver and codec:
##   * market: P13 Normal from March 1250 sealed MARKET_MONTHS months by the
##     market-aware adaptive strategy (P13Strategy "market": Food imports,
##     Wood and Stone exports from full stores, winter Wood imports, Markets);
##   * trade: the Trade challenge's verified route (Food import keep 0, Wood
##     export keep 100, limits 12), which must complete in August 1253;
##   * identity: IDENTITY_MONTHS months of the P12 adaptive player on P12
##     Normal and of the same player on P13 Normal with every order off; the
##     records, slots and rows must be equal once the P13 wrapper is removed.
## Every month: the forecast equals the Seal and draws nothing; the P12
## ledger, storage, cover, tax and labor identities and the P13 market
## identities hold; the slot round-trips through the P13 codec every
## ROUND_TRIP_EVERY months and at the end. The digest covers every P13
## Chronicle row, town and score block. PINNED_SHA256 stays empty until the
## orchestrator pins an independently observed digest; until then the best
## status is SELF-MATCH.
const SlotScript := preload("res://domain/p13_state.gd")
const Month := preload("res://domain/p13_month.gd")
const Rules := preload("res://domain/p13_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const Strategy := preload("res://app/p13_strategy.gd")
const Codec := preload("res://persistence/p13_generation_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const P12Replay := preload("res://app/p12_replay_diagnostic.gd")
const P12Slot := preload("res://domain/p12_state.gd")
const P12Month := preload("res://domain/p12_month.gd")
const P12Strategy := preload("res://app/p12_strategy.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")

const MARKET_MONTHS := 60
const IDENTITY_MONTHS := 24
const ROUND_TRIP_EVERY := 12
const PINNED_SHA256 := "a158cea21e7924c17582f7cad135b089c39434b80e13ebd9a746d8fa74b5cdc9"


## The P13 market identities of one month record (empty = all hold).
static func market_problems(record: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var market: Dictionary = record["market"]
	for r in Rules.RESOURCE_IDS:
		var e: Dictionary = record["ledger"][r]
		if Rules.ledger_identity(e) != int(e["closing"]) or int(e["closing"]) < 0:
			problems.append("%s ledger does not add up with trade" % r)
	var units := 0
	var paid := 0
	var earned := 0
	for good in MarketRules.GOODS:
		var entry: Dictionary = market["entries"][good]
		var q: Dictionary = market["quotes"][good]
		var bought: int = record["ledger"][good]["market_bought"]
		var sold: int = record["ledger"][good]["market_sold"]
		units += bought + sold
		if bought > 0 and sold > 0:
			problems.append("%s bought and sold in one month" % good)
		if int(q["buy"]) <= int(q["sell"]) or int(q["buy"]) > int(MarketRules.BUY_MAX[good]) or int(q["sell"]) < int(MarketRules.SELL_MIN[good]):
			problems.append("%s quote out of bounds" % good)
		if int(entry["filled"]) > int(entry["wanted"]) or int(entry["filled"]) > int(entry["limit"]):
			problems.append("%s filled above the wanted or the limit" % good)
		if entry["side"] == "import":
			if bought != int(entry["filled"]) or bought > int(q["supply"]) or int(entry["coin"]) != MarketRules.cost_of(bought, q["buy"]):
				problems.append("%s import does not follow its quote" % good)
			if int(entry["price"]) > 0 and bought > 0 and int(q["buy"]) > int(entry["price"]):
				problems.append("%s bought above the price cap" % good)
			paid += int(entry["coin"])
		elif entry["side"] == "export":
			if sold != int(entry["filled"]) or sold > int(q["demand"]) or int(entry["coin"]) != MarketRules.proceeds_of(sold, q["sell"]):
				problems.append("%s export does not follow its quote" % good)
			if int(entry["price"]) > 0 and sold > 0 and int(q["sell"]) < int(entry["price"]):
				problems.append("%s sold below the price floor" % good)
			if sold > 0 and int(entry["reserve"]) > int(entry["stock"]) - sold:
				problems.append("%s sold into its reserve" % good)
			earned += int(entry["coin"])
		elif bought + sold != 0:
			problems.append("%s traded without an order" % good)
	if units != int(market["used"]) or int(market["used"]) > int(market["capacity"]) or int(market["left"]) != int(market["capacity"]) - units:
		problems.append("trade capacity does not add up")
	if paid != int(market["paid"]) or paid != int(record["ledger"]["coin"]["market_paid"]) or paid > int(market["budget"]):
		problems.append("import Coin does not add up or exceeds the budget")
	if earned != int(market["earned"]) or earned != int(record["ledger"]["coin"]["market_earned"]):
		problems.append("export Coin does not add up")
	return problems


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
	var problems := P12Replay.record_problems(record)
	problems.append_array(market_problems(record))
	if not problems.is_empty():
		errors.append(label + ": " + problems[0])
		return null
	var next: Variant = step.get_state()
	if int(next.rng.get_draw_count()) - int(draws[0]) < 1 or int(next.events.get_draw_count()) - int(draws[1]) < 9:
		errors.append(label + ": the Seal did not draw its political roll and crisis generation")
		return null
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


static func _market(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("normal")
	var slot: Variant = SlotScript.open_p13("normal", 0, 1, Legacy.empty_ranks())
	var bought := {"food": 0, "stone": 0, "wood": 0}
	var sold := {"food": 0, "stone": 0, "wood": 0}
	for i in MARKET_MONTHS:
		if slot.is_finished():
			break
		var plan: Variant = Strategy.plan_for("market", slot)
		if plan == null:
			errors.append("market: no plan")
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		var trade: Dictionary = next.chronicle.back()["trade"]
		for good in MarketRules.GOODS:
			bought[good] += int(trade["bought"][good])
			sold[good] += int(trade["sold"][good])
		slot = next
	return {"status": slot.status, "total": slot.total, "months": slot.sealed_months(), "people": Strategy._people(slot),
		"buildings": slot.town.buildings.duplicate(), "bought": bought, "sold": sold, "coin": slot.town.stocks["coin"]}


## The verified Trade route: Food import keep 0 and Wood export keep 100,
## limits 12, set in July (standing orders carry into August).
static func trade_route(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("trade")
	var slot: Variant = SlotScript.open_p13("trade", 0, 1, Legacy.empty_ranks())
	var stocks := []
	for i in SlotScript.TRADE_MONTHS:
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null:
			errors.append("trade: no plan")
			return {}
		if i == 0 and not plan.apply_edits({"trade_food_side": "import", "trade_food_reserve": 0, "trade_food_limit": 12,
				"trade_wood_side": "export", "trade_wood_reserve": 100, "trade_wood_limit": 12}, errors):
			errors.append("trade: the route's orders were rejected")
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		slot = next
		stocks.append([slot.town.stocks["food"], slot.town.stocks["wood"], slot.town.stocks["coin"]])
	return {"status": slot.status, "stocks": stocks, "sold": slot.objective.get("sold", 0), "months": slot.sealed_months(), "date": slot.month_index()}


## A P12 Normal slot and its P13 Normal twin for strategy name and seed. Seed
## 1250 is the real Normal; other seeds replace the calendar seed and both
## streams exactly as tests/run_p12_calibration.gd does (calibration variants
## only, never a playable save).
static func twins(name: String, seed: int) -> Array:
	var talents: Dictionary = P12Strategy.talents_of(name)
	var twin: Variant = P12Slot.open_p12("normal", 0, 1, talents)
	var slot: Variant = SlotScript.open_p13("normal", 0, 1, talents)
	if seed != 1250:
		for s in [twin, slot]:
			s.calendar["seed"] = seed
			s.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
			s.rng = RngScript.from_seed(seed, P12Slot.POLITICAL_STREAM)
	return [twin, slot]


## The P12 player's exact choices for twin, transplanted onto the P13 slot
## with the committed (all off) standing orders: the P13 plan of a player
## who never opens the Market.
static func twin_choices(twin_plan: Variant, slot: Variant) -> Dictionary:
	var choices: Dictionary = (twin_plan.get_values() as Dictionary).duplicate(true)
	choices.merge(MarketRules.choices_of(slot.town.market_orders), true)
	return choices


## One paired month: [twin after, slot after, P12 record, P13 record] or []
## with errors. The two records and slots must be equal without the wrapper.
static func identity_step(name: String, twin: Variant, slot: Variant, errors: Array[String]) -> Array:
	var label := "identity %s month %d" % [name, twin.town.month]
	var twin_plan: Variant = P12Strategy.plan_for(name, twin)
	if twin_plan == null:
		errors.append(label + ": no P12 plan")
		return []
	var frozen := Month.freeze(slot, twin_choices(twin_plan, slot))
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var forecast := Month.project(slot, frozen)
	if not forecast.is_ok() or [slot.rng.get_draw_count(), slot.events.get_draw_count()] != draws:
		errors.append(label + ": the P13 forecast failed or drew: %s" % [forecast.get_errors()])
		return []
	var a = P12Month.resolve(twin, twin_plan.freeze())
	var b = Month.resolve(slot, frozen)
	if not a.is_ok() or not b.is_ok():
		errors.append(label + ": a Seal failed: %s %s" % [a.get_errors(), b.get_errors()])
		return []
	var ra: Dictionary = a.get_outcome()["record"]
	var rb: Dictionary = b.get_outcome()["record"]
	if Rules.record_text(forecast.get_record()) != Rules.record_text(rb):
		errors.append(label + ": the P13 forecast differs from its Seal")
		return []
	if not MarketRules.is_off(rb["plan"]["market_orders"]) or int(rb["market"]["used"]) != 0 or int(rb["market"]["paid"]) != 0 \
			or int(rb["market"]["earned"]) != 0:
		errors.append(label + ": the no-trade player traded")
		return []
	var next_twin: Variant = a.get_state()
	var next_slot: Variant = b.get_state()
	if JSON.stringify(Rules.strip_wrapper(ra), "", true) != JSON.stringify(Rules.strip_wrapper(rb), "", true):
		errors.append(label + ": the P13 record without trade differs from P12")
		return []
	if slot_text(next_twin) != slot_text(next_slot):
		errors.append(label + ": the P13 slot without trade differs from P12")
		return []
	return [next_twin, next_slot, ra, rb]


## Strategy name on P12 Normal against the same choices on P13 Normal (orders
## off): equal once the P13 wrapper is removed, every month.
static func identity(months: int, errors: Array[String], name: String = "adaptive", seed: int = 1250) -> Dictionary:
	var pair := twins(name, seed)
	var twin: Variant = pair[0]
	var slot: Variant = pair[1]
	var compared := 0
	for i in months:
		if twin.is_finished() or slot.is_finished():
			break
		var step := identity_step(name, twin, slot, errors)
		if step.is_empty():
			return {}
		twin = step[0]
		slot = step[1]
		compared += 1
	if twin.is_finished() != slot.is_finished() or twin.status != slot.status or int(twin.total) != int(slot.total):
		errors.append("identity %s: the runs end differently" % name)
		return {}
	return {"months": compared, "status": slot.status, "total": slot.total}


## The comparable part of a P12 or P13 slot without the P13 wrapper: the last
## row, the town, score, politics, crises, policies, total, status and both
## random streams.
static func slot_text(slot: Variant) -> String:
	return JSON.stringify(Rules.strip_wrapper([slot.chronicle.back() if not slot.chronicle.is_empty() else {}, slot.town.to_opening(), slot.score,
		slot.political, slot.politics, slot.crises, slot.crisis, slot.policy, slot.memory, slot.eligible, slot.total, slot.status,
		slot.rng.to_dict(), slot.events.to_dict(), slot.carry]), "", true)


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {"market": _market(lines, errors), "trade": trade_route(lines, errors), "identity": identity(IDENTITY_MONTHS, errors)}
	if errors.is_empty() and routes["trade"].get("status", "") != "complete":
		errors.append("the Trade route did not complete (%s)" % routes["trade"].get("status", "?"))
	var months := 0
	for key in ["market", "trade"]:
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
		return "P13 market replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P13 market replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P13 market replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P13 market replay: MATCH (%s)" % digest.left(8)
	return "P13 market replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p13_market", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"months": result.months, "sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors,
		"status": format_status(result),
	}
