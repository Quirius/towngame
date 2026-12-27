class_name P14ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P14 Production replay (no storage access, no UI).
##
## Runs twice and independently through the real P14 resolver and codec:
##   * production: P14 Normal from March 1250 sealed PRODUCTION_MONTHS months
##     by the production-aware adaptive strategy (P14Strategy "production":
##     the P13 market player plus a Sawmill, surplus milling above a winter
##     reserve, Plank exports and Market upgrades);
##   * challenge: the Production challenge's verified route (Market upgrade
##     with 3 workers in June, Planks Export keep 5 in July), which must
##     complete in August 1254;
##   * identity: IDENTITY_MONTHS months of the P13 market player on P13
##     Normal and of the same player on P14 Normal with no Sawmill, no Plank
##     order and no upgrade; the records, slots and rows must be equal once
##     the P14 wrapper is removed.
## Every month: the forecast equals the Seal and draws nothing; the P12
## ledger, storage, cover, tax and labor identities (with the Sawmill), the
## P13 market identities over four goods and the P14 milling and Plank
## identities hold; the slot round-trips through the P14 codec every
## ROUND_TRIP_EVERY months and at the end. The digest covers every P14
## Chronicle row, town and score block. PINNED_SHA256 stays empty until the
## orchestrator pins an independently observed digest; until then the best
## status is SELF-MATCH.
const SlotScript := preload("res://domain/p14_state.gd")
const Month := preload("res://domain/p14_month.gd")
const Rules := preload("res://domain/p14_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const PlankMarket := preload("res://domain/p14_market.gd")
const Strategy := preload("res://app/p14_strategy.gd")
const Codec := preload("res://persistence/p14_generation_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const P13Month := preload("res://domain/p13_month.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")

const PRODUCTION_MONTHS := 60
const IDENTITY_MONTHS := 24
const IDENTITY_PLAYER := "market"
const ROUND_TRIP_EVERY := 12
const PINNED_SHA256 := "aaf1579e4d1279bbe518e54751d704547b888177cc1250bfe51cd9e097136321"


## The P12 workforce, storage and tax identities with the Sawmill (P12's
## record_problems counts no Sawmill workers).
@warning_ignore("integer_division")
static func labor_problems(record: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var workforce: Dictionary = record["workforce"]
	var cover: Dictionary = record["cover"]
	var mill: Dictionary = record["works"]["mill"]
	var adults: int = workforce["available"]
	if int(workforce["assigned_total"]) + int(mill["planned"]) + int(workforce["project_workers"]) + int(cover["applied"]) \
			+ int(workforce["housing_workers"]) + int(workforce["idle"]) != adults:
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
	if int(mill["planned"]) > int(mill["places"]) or int(mill["effective"]) > int(mill["planned"]) or int(mill["workers_used"]) > int(mill["effective"]):
		problems.append("Sawmill staff above the places or the healthy workers")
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


## The P13 market identities over four goods and the P14 milling and Plank
## identities of one month record (empty = all hold).
static func works_problems(record: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var market: Dictionary = record["market"]
	var works: Dictionary = record["works"]
	for r in Rules.RESOURCE_IDS:
		var e: Dictionary = record["ledger"][r]
		if Rules.ledger_identity(e) != int(e["closing"]) or int(e["closing"]) < 0:
			problems.append("%s ledger does not add up with trade and milling" % r)
	var p: Dictionary = works["planks"]
	if Rules.plank_identity(p) != int(p["closing"]) or int(p["closing"]) < 0 or int(p["closing"]) > int(works["plank_storage"]["capacity"]):
		problems.append("the Plank ledger does not add up")
	var mill: Dictionary = works["mill"]
	var milled: int = record["ledger"]["wood"].get("milled", 0)
	if milled != int(mill["made"]) or int(p["produced"]) != milled or milled > int(mill["requested"]) or milled > int(mill["eligible"]) \
			or milled > int(mill["room"]):
		problems.append("milling is not 1 Wood to 1 Plank within labor, Wood and room")
	if int(mill["wood_after"]) < int(mill["reserve"]) and milled > 0:
		problems.append("milling ate into the Wood reserve")
	if int(record["needs"]["heating"]["unmet"]) > 0 and milled > 0:
		problems.append("milling while heating is short")
	var units := 0
	var paid := 0
	var earned := 0
	var entries: Dictionary = (market["entries"] as Dictionary).duplicate()
	entries[PlankMarket.PLANKS] = works["plank_entry"]
	var quotes: Dictionary = (market["quotes"] as Dictionary).duplicate()
	quotes[PlankMarket.PLANKS] = works["plank_quote"]
	for good in PlankMarket.TRADE_GOODS:
		var entry: Dictionary = entries[good]
		var q: Dictionary = quotes[good]
		var ledger: Dictionary = p if good == PlankMarket.PLANKS else record["ledger"][good]
		var bought: int = ledger["market_bought"]
		var sold: int = ledger["market_sold"]
		units += bought + sold
		if bought > 0 and sold > 0:
			problems.append("%s bought and sold in one month" % good)
		if int(q["buy"]) <= int(q["sell"]):
			problems.append("%s quote out of bounds" % good)
		if int(entry["filled"]) > int(entry["wanted"]) or int(entry["filled"]) > int(entry["limit"]):
			problems.append("%s filled above the wanted or the limit" % good)
		if entry["side"] == "import":
			if bought != int(entry["filled"]) or bought > int(q["supply"]) or int(entry["coin"]) != MarketRules.cost_of(bought, q["buy"]):
				problems.append("%s import does not follow its quote" % good)
			paid += int(entry["coin"])
		elif entry["side"] == "export":
			if sold != int(entry["filled"]) or sold > int(q["demand"]) or int(entry["coin"]) != MarketRules.proceeds_of(sold, q["sell"]):
				problems.append("%s export does not follow its quote" % good)
			if sold > 0 and int(entry["reserve"]) > int(entry["stock"]) - sold:
				problems.append("%s sold into its reserve" % good)
			earned += int(entry["coin"])
		elif bought + sold != 0:
			problems.append("%s traded without an order" % good)
	if int(mill["places"]) > 0 and int(record["ledger"]["wood"]["market_sold"]) > 0 \
			and int(entries["wood"]["stock"]) - int(record["ledger"]["wood"]["market_sold"]) < int(mill["reserve"]):
		problems.append("Wood sold below the milling reserve")
	if units != int(market["used"]) or int(market["used"]) > int(market["capacity"]) or int(market["left"]) != int(market["capacity"]) - units:
		problems.append("trade capacity does not add up")
	if paid != int(market["paid"]) or paid != int(record["ledger"]["coin"]["market_paid"]) or paid > int(market["budget"]):
		problems.append("import Coin does not add up or exceeds the budget")
	if earned != int(market["earned"]) or earned != int(record["ledger"]["coin"]["market_earned"]):
		problems.append("export Coin does not add up")
	var u: Dictionary = works["upgrades"]
	if int(u["upgraded"]) + int(u["queued"]) > int(u["markets"]):
		problems.append("more Market upgrades than Markets")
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
	var problems := labor_problems(record)
	problems.append_array(works_problems(record))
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


## P14 Normal played by strategy name for months (seed variants as P13).
static func play(name: String, months: int, seed: int, lines: PackedStringArray, errors: Array[String], codec: Variant = null) -> Dictionary:
	var slot: Variant = SlotScript.open_p14("normal", 0, 1, Strategy.talents_of(name))
	if seed != 1250:
		slot.calendar["seed"] = seed
		slot.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	var trade := {"bought": 0, "sold": 0, "paid": 0, "earned": 0, "planks_made": 0, "planks_sold": 0, "planks_bought": 0}
	for i in months:
		if slot.is_finished():
			break
		var plan: Variant = Strategy.plan_for(name, slot)
		if plan == null:
			errors.append("%s: no plan" % name)
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		var row: Dictionary = next.chronicle.back()
		# The trade row's Coin covers every good, Planks included.
		trade["paid"] += int(row["trade"]["paid"])
		trade["earned"] += int(row["trade"]["earned"])
		trade["planks_made"] += int(row["works"]["planks_made"])
		trade["planks_sold"] += int(row["works"]["planks_sold"])
		trade["planks_bought"] += int(row["works"]["planks_bought"])
		slot = next
	return {"status": slot.status, "total": slot.total, "months": slot.sealed_months(), "people": Strategy._people(slot),
		"buildings": slot.town.buildings.duplicate(), "trade": trade, "coin": slot.town.stocks["coin"], "planks": slot.town.works["planks"]}


## The verified Production route: the Market upgrade with 3 workers in June,
## the Planks Export keep 5 in July, August unchanged.
static func challenge_route(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("production")
	var slot: Variant = SlotScript.open_p14("production", 0, 1, Legacy.empty_ranks())
	var stocks := []
	for i in SlotScript.PRODUCTION_MONTHS:
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null:
			errors.append("production: no plan")
			return {}
		if i == 0 and not plan.apply_edits({Rules.COMMISSION_PREFIX + "kind": Rules.UPGRADE_KIND, Rules.COMMISSION_PREFIX + "workers": 3}, errors):
			errors.append("production: the Market upgrade was rejected")
			return {}
		if i == 1 and not plan.apply_edits({PlankMarket.choice_id("side"): "export", PlankMarket.choice_id("reserve"): 5}, errors):
			errors.append("production: the Plank export was rejected")
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		slot = next
		stocks.append([slot.town.works["planks"], slot.town.stocks["wood"], slot.town.stocks["coin"], slot.town.buildings[Rules.UPGRADE_KIND]])
	return {"status": slot.status, "stocks": stocks, "sold": slot.objective.get("sold", 0), "upgraded": slot.objective.get("upgraded", 0),
		"months": slot.sealed_months(), "date": slot.month_index()}


## A P13 Normal slot and its P14 Normal twin for strategy name and seed. Seed
## 1250 is the real Normal; other seeds replace the calendar seed and both
## streams exactly as tests/run_p13_calibration.gd does (calibration variants
## only, never a playable save).
static func twins(name: String, seed: int) -> Array:
	var talents: Dictionary = P13Strategy.talents_of(name)
	var twin: Variant = P13Slot.open_p13("normal", 0, 1, talents)
	var slot: Variant = SlotScript.open_p14("normal", 0, 1, talents)
	if seed != 1250:
		for s in [twin, slot]:
			s.calendar["seed"] = seed
			s.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
			s.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	return [twin, slot]


## The P13 player's exact choices for twin, transplanted onto the P14 slot
## with the committed P14 choices (no Sawmill workers, no cover, the
## committed milling reserve and the committed Plank order, off): the P14
## plan of a player who never builds a Sawmill or trades Planks.
static func twin_choices(twin_plan: Variant, slot: Variant) -> Dictionary:
	var choices: Dictionary = (twin_plan.get_values() as Dictionary).duplicate(true)
	var works: Dictionary = slot.town.works
	choices.merge(PlankMarket.choices_of(works["plank_order"]), true)
	choices[Rules.MILL_WORKERS_ID] = works["mill_workers"]
	choices[Rules.MILL_COVER_ID] = 0
	choices[Rules.MILL_RESERVE_ID] = works["mill_reserve"]
	return choices


## One paired month: [twin after, slot after, P13 record, P14 record] or []
## with errors. The two records and slots must be equal without the wrapper.
static func identity_step(name: String, twin: Variant, slot: Variant, errors: Array[String]) -> Array:
	var label := "identity %s month %d" % [name, twin.town.month]
	var twin_plan: Variant = P13Strategy.plan_for(name, twin)
	if twin_plan == null:
		errors.append(label + ": no P13 plan")
		return []
	var frozen := Month.freeze(slot, twin_choices(twin_plan, slot))
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var forecast := Month.project(slot, frozen)
	if not forecast.is_ok() or [slot.rng.get_draw_count(), slot.events.get_draw_count()] != draws:
		errors.append(label + ": the P14 forecast failed or drew: %s" % [forecast.get_errors()])
		return []
	var a = P13Month.resolve(twin, twin_plan.freeze())
	var b = Month.resolve(slot, frozen)
	if not a.is_ok() or not b.is_ok():
		errors.append(label + ": a Seal failed: %s %s" % [a.get_errors(), b.get_errors()])
		return []
	var ra: Dictionary = a.get_outcome()["record"]
	var rb: Dictionary = b.get_outcome()["record"]
	if Rules.record_text(forecast.get_record()) != Rules.record_text(rb):
		errors.append(label + ": the P14 forecast differs from its Seal")
		return []
	var works: Dictionary = rb["works"]
	if int(works["mill"]["made"]) != 0 or int(works["planks"]["market_bought"]) + int(works["planks"]["market_sold"]) != 0 \
			or int(rb["buildings_after"][Rules.SAWMILL_KIND]) + int(rb["buildings_after"][Rules.UPGRADE_KIND]) != 0:
		errors.append(label + ": the no-production player milled, traded Planks or built a P14 kind")
		return []
	var next_twin: Variant = a.get_state()
	var next_slot: Variant = b.get_state()
	if JSON.stringify(Rules.strip_wrapper(ra), "", true) != JSON.stringify(Rules.strip_wrapper(rb), "", true):
		errors.append(label + ": the P14 record without production differs from P13")
		return []
	if slot_text(next_twin) != slot_text(next_slot):
		errors.append(label + ": the P14 slot without production differs from P13")
		return []
	return [next_twin, next_slot, ra, rb]


## Strategy name on P13 Normal against the same choices on P14 Normal (no
## production): equal once the P14 wrapper is removed, every month.
static func identity(months: int, errors: Array[String], name: String = IDENTITY_PLAYER, seed: int = 1250) -> Dictionary:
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


## The comparable part of a P13 or P14 slot without the P14 wrapper: the last
## row, the town, score, politics, crises, policies, total, status and both
## random streams.
static func slot_text(slot: Variant) -> String:
	return JSON.stringify(Rules.strip_wrapper([slot.chronicle.back() if not slot.chronicle.is_empty() else {}, slot.town.to_opening(), slot.score,
		slot.political, slot.politics, slot.crises, slot.crisis, slot.policy, slot.memory, slot.eligible, slot.total, slot.status,
		slot.rng.to_dict(), slot.events.to_dict(), slot.carry]), "", true)


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {
		"production": play("production", PRODUCTION_MONTHS, 1250, lines, errors, Codec.new("normal")),
		"challenge": challenge_route(lines, errors),
		"identity": identity(IDENTITY_MONTHS, errors),
	}
	if errors.is_empty() and routes["challenge"].get("status", "") != "complete":
		errors.append("the Production route did not complete (%s)" % routes["challenge"].get("status", "?"))
	var months := 0
	for key in ["production", "challenge"]:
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
		return "P14 production replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P14 production replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P14 production replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P14 production replay: MATCH (%s)" % digest.left(8)
	return "P14 production replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p14_production", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"months": result.months, "sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors,
		"status": format_status(result),
	}
