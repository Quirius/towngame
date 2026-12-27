class_name P15ReplayDiagnostic
extends RefCounted
## In-memory, repeatable P15 Research replay (no storage access, no UI).
##
## Runs twice and independently through the real P15 resolver and codec:
##   * research: P15 Normal from March 1250 sealed RESEARCH_MONTHS months by
##     the research-aware strategy (P15Strategy "research");
##   * debt: DEBT_MONTHS months of the debt-stress strategy (high taxes,
##     unfunded research, refused imports, repayment by exports);
##   * challenge: the Research challenge's verified route, which must
##     complete in September 1255;
##   * identity: IDENTITY_MONTHS months of the P13 market player on P13
##     Normal, transplanted onto P14 Normal (P14's own identity) and onto P15
##     Normal with no P15 feature in use; the P14 and P15 records, slots and
##     rows must be equal once the P15 wrapper is removed.
## Every month: the forecast equals the Seal and draws nothing; the labor,
## storage and tax identities (with the Sawmill and the scholars), the market
## and milling identities over four goods with a signed treasury, and the
## research and treasury identities hold; the slot round-trips through the
## P15 codec every ROUND_TRIP_EVERY months and at the end. The digest covers
## every P15 Chronicle row, town and score block. PINNED_SHA256 stays empty
## until the orchestrator pins an independently observed digest; until then
## the best status is SELF-MATCH.
const SlotScript := preload("res://domain/p15_state.gd")
const Month := preload("res://domain/p15_month.gd")
const Rules := preload("res://domain/p15_rules.gd")
const MarketRules := preload("res://domain/p13_market.gd")
const PlankMarket := preload("res://domain/p14_market.gd")
const Strategy := preload("res://app/p15_strategy.gd")
const Codec := preload("res://persistence/p15_generation_codec.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const P14Slot := preload("res://domain/p14_state.gd")
const P14Month := preload("res://domain/p14_month.gd")
const P14Rules := preload("res://domain/p14_rules.gd")
const P14Diagnostic := preload("res://app/p14_replay_diagnostic.gd")
const P14Strategy := preload("res://app/p14_strategy.gd")
const P13Slot := preload("res://domain/p13_state.gd")
const P13Month := preload("res://domain/p13_month.gd")
const P13Strategy := preload("res://app/p13_strategy.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")

const RESEARCH_MONTHS := 60
const DEBT_MONTHS := 36
const IDENTITY_MONTHS := 24
const IDENTITY_PLAYER := "market"
const ROUND_TRIP_EVERY := 12
const PINNED_SHA256 := "a388c5795e8eec9e1ebdfaf6495c879cb0220286e7abcc8f45cb6b707199b37c"


## The workforce, storage and tax identities with the Sawmill and the
## scholars (P14's labor_problems counts no scholars).
@warning_ignore("integer_division")
static func labor_problems(record: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var workforce: Dictionary = record["workforce"]
	var cover: Dictionary = record["cover"]
	var mill: Dictionary = record["works"]["mill"]
	var work: Dictionary = record["research"]["work"]
	var adults: int = workforce["available"]
	if int(workforce["assigned_total"]) + int(mill["planned"]) + int(work["planned"]) + int(workforce["project_workers"]) + int(cover["applied"]) \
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
	if int(work["planned"]) > int(work["places"]) or int(work["effective"]) > int(work["planned"]) or int(work["effective"]) < 0:
		problems.append("scholars above the places or the healthy scholars")
	var infirmary: Dictionary = record["research"]["institutions"]["infirmary"]
	if int(infirmary["after"]) != int(workforce["sick"]) or int(infirmary["relief"]) * 2 > int(infirmary["before"]):
		problems.append("the Infirmary relief is out of bounds")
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


## The market and milling identities over four goods with the signed
## treasury (only Coin may close below zero).
static func works_problems(record: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var market: Dictionary = record["market"]
	var works: Dictionary = record["works"]
	for r in Rules.RESOURCE_IDS:
		var e: Dictionary = record["ledger"][r]
		if Rules.ledger_identity(e) != int(e["closing"]) or (r != "coin" and int(e["closing"]) < 0) or int(e["closing"]) < Rules.COIN_MIN:
			problems.append("%s ledger does not add up with trade, milling and research" % r)
	var p: Dictionary = works["planks"]
	if Rules.P14.plank_identity(p) != int(p["closing"]) or int(p["closing"]) < 0 or int(p["closing"]) > int(works["plank_storage"]["capacity"]):
		problems.append("the Plank ledger does not add up")
	var mill: Dictionary = works["mill"]
	var milled: int = record["ledger"]["wood"].get("milled", 0)
	if milled != int(mill["made"]) or int(p["produced"]) != milled or milled > int(mill["requested"]) or milled > int(mill["eligible"]) \
			or milled > int(mill["room"]):
		problems.append("milling is not 1 Wood to 1 Plank within labor, Wood and room")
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
		if entry["side"] == "import":
			if bought != int(entry["filled"]) or int(entry["coin"]) != MarketRules.cost_of(bought, q["buy"]):
				problems.append("%s import does not follow its quote" % good)
			paid += int(entry["coin"])
		elif entry["side"] == "export":
			if sold != int(entry["filled"]) or int(entry["coin"]) != MarketRules.proceeds_of(sold, q["sell"]):
				problems.append("%s export does not follow its quote" % good)
			earned += int(entry["coin"])
		elif bought + sold != 0:
			problems.append("%s traded without an order" % good)
	if units != int(market["used"]) or int(market["used"]) > int(market["capacity"]):
		problems.append("trade capacity does not add up")
	# No credit import: the budget is the non-negative opening funds after the
	# new discovery's up-front Coin.
	var opening_funds: int = int(record["ledger"]["coin"]["opening"]) - int(record["ledger"]["coin"]["research_upfront_paid"])
	if paid != int(market["paid"]) or paid != int(record["ledger"]["coin"]["market_paid"]) or paid > int(market["budget"]) \
			or int(market["budget"]) > maxi(0, opening_funds):
		problems.append("import Coin does not add up or exceeds the non-negative budget")
	if earned != int(market["earned"]) or earned != int(record["ledger"]["coin"]["market_earned"]):
		problems.append("export Coin does not add up")
	return problems


## The research, one-action-point and treasury identities of one month.
static func research_problems(record: Dictionary, inputs: Dictionary) -> Array[String]:
	var problems: Array[String] = []
	var research: Dictionary = record["research"]
	var work: Dictionary = research["work"]
	var t: Dictionary = record["treasury"]
	var c: Dictionary = record["ledger"]["coin"]
	if int(work["points"]) > int(work["capacity"]) or int(work["points"]) > int(work["work"]) - int(work["progress_before"]) \
			or int(work["cost"]) != int(work["points"]) * int(work["unit"]) or int(c["research_work_paid"]) != int(work["cost"]):
		problems.append("research work does not follow from the scholars and its cost")
	if int(work["capacity"]) != int(work["effective"]) * int(inputs["research"]["scholar_rate"]):
		problems.append("research capacity is not linear in the healthy scholars")
	var discovery: String = research["commission"]["id"]
	var upfront: int = int(Rules.discovery_spec(inputs, discovery)["coin_upfront"]) if discovery != Rules.NO_DISCOVERY else 0
	if int(c["research_upfront_paid"]) != upfront or int(research["commission"]["upfront"]) != upfront:
		problems.append("the discovery's up-front Coin is not charged exactly once")
	if discovery != Rules.NO_DISCOVERY and (record["commission"]["status"] != Rules.STATUS_NONE or int(record["action_points"]["spent"]) != 1):
		problems.append("a discovery and a construction project share one action point")
	if int(record["action_points"]["spent"]) > 1:
		problems.append("more than one action point")
	if int(t["closing"]) != int(c["closing"]) or int(t["opening"]) != int(c["opening"]) or int(t["research_work"]) != int(work["cost"]):
		problems.append("the treasury block does not match the Coin ledger")
	if int(t["closing"]) >= 0 and (int(t["pressure"]) != 0 or int(t["erosion"]) != 0 or int(t["debt_months_after"]) != 0):
		problems.append("debt pressure without a debt at the closing")
	if int(t["closing"]) < 0 and int(t["debt_months_after"]) != int(t["debt_months_before"]) + 1:
		problems.append("the debt duration does not count consecutive indebted closings")
	if int(record["opening"]["stocks"]["coin"]) < 0 and record["commission"]["status"] not in [Rules.STATUS_NONE]:
		problems.append("a project was commissioned while in debt")
	for id in Rules.DISCOVERY_IDS:
		var before: Dictionary = record["opening"]["research"]["discoveries"][id]
		var after: Dictionary = work["discoveries_after"][id]
		if int(after["progress"]) < int(before["progress"]) or (int(before["done"]) > 0 and (int(after["done"]) != int(before["done"])
				or int(after["progress"]) != int(before["progress"]))) or (bool(before["funded"]) and not bool(after["funded"])):
			problems.append("%s lost progress or completed twice" % id)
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
	problems.append_array(research_problems(record, slot.town.fixture_inputs))
	if not problems.is_empty():
		errors.append(label + ": " + problems[0])
		return null
	var next: Variant = step.get_state()
	if int(next.rng.get_draw_count()) - int(draws[0]) < 1 or int(next.events.get_draw_count()) - int(draws[1]) < 9:
		errors.append(label + ": the Seal did not draw its political roll and crisis generation")
		return null
	var expected := Month.project_politics(slot, record, Month.split(frozen)[1])
	for key in ["unrest_after", "legitimacy_after", "risk_bp", "debt_pressure", "debt_erosion"]:
		if expected.is_empty() or int(expected[key]) != int(next.politics[key]):
			errors.append(label + ": the expected political month differs from the Seal (%s)" % key)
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


## P15 Normal played by strategy name for months (seed variants as P13/P14).
static func play(name: String, months: int, seed: int, lines: PackedStringArray, errors: Array[String], codec: Variant = null) -> Dictionary:
	var slot: Variant = SlotScript.open_p15("normal", 0, 1, Strategy.talents_of(name))
	if seed != 1250:
		slot.calendar["seed"] = seed
		slot.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	var tally := {"research_coin": 0, "points": 0, "discoveries": 0, "debt_months": 0, "deepest": 0, "longest": 0, "paid": 0, "earned": 0,
		"tax": 0, "relief_food": 0, "relief_sick": 0}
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
		var ignored: Array[String] = []
		var record: Dictionary = Month.simulate(slot, plan.freeze(), ignored)
		tally["research_coin"] += int(row["research"]["coin"])
		tally["points"] += int(row["research"]["points"])
		tally["discoveries"] += 1 if row["research"]["discovered"] != Rules.NO_DISCOVERY else 0
		tally["paid"] += int(row["trade"]["paid"])
		tally["earned"] += int(row["trade"]["earned"])
		if int(row["treasury"]["closing"]) < 0:
			tally["debt_months"] += 1
			tally["deepest"] = maxi(int(tally["deepest"]), -int(row["treasury"]["closing"]))
			tally["longest"] = maxi(int(tally["longest"]), int(row["treasury"]["debt_months"]))
		if not record.is_empty():
			tally["tax"] += int(record["tax"]["income"])
			tally["relief_food"] += int(record["research"]["institutions"]["irrigation"].get("relief", 0))
			tally["relief_sick"] += int(record["research"]["institutions"]["infirmary"]["relief"])
		slot = next
	return {"status": slot.status, "total": slot.total, "months": slot.sealed_months(), "people": Strategy._people(slot),
		"buildings": slot.town.buildings.duplicate(), "tally": tally, "coin": slot.town.stocks["coin"]}


## The verified Research route: Improved granaries commissioned in June with
## the 6 scholars, July and August unchanged, in September 2 scholars and a
## Granary upgrade with 4 builders.
static func challenge_route(lines: PackedStringArray, errors: Array[String]) -> Dictionary:
	var codec := Codec.new("research")
	var slot: Variant = SlotScript.open_p15("research", 0, 1, Legacy.empty_ranks())
	var coins := []
	for i in SlotScript.RESEARCH_MONTHS:
		var plan: Variant = Month.open_plan(slot, errors)
		if plan == null:
			errors.append("research: no plan")
			return {}
		if i == 0 and not plan.apply_edits({Rules.RESEARCH_COMMISSION_ID: "granaries", Rules.RESEARCH_FOCUS_ID: "granaries"}, errors):
			errors.append("research: the discovery was rejected")
			return {}
		if i == 3 and not plan.apply_edits({Rules.SCHOLARS_ID: 2, Rules.COMMISSION_PREFIX + "kind": Rules.GRANARY_UPGRADE_KIND,
				Rules.COMMISSION_PREFIX + "workers": 4}, errors):
			errors.append("research: the Granary upgrade was rejected")
			return {}
		var next: Variant = seal(slot, plan, codec, lines, errors)
		if next == null:
			return {}
		slot = next
		coins.append(slot.town.stocks["coin"])
	return {"status": slot.status, "coins": coins, "debt": slot.objective.get("debt", 0), "upgraded": slot.objective.get("upgraded", 0),
		"discovered": slot.objective.get("discovered", 0), "months": slot.sealed_months(), "date": slot.month_index()}


## A P13 Normal slot, its P14 Normal twin and its P15 Normal twin for
## strategy name and seed (P14ReplayDiagnostic.twins plus the P15 slot with
## the same seed variants).
static func triplets(name: String, seed: int) -> Array:
	var pair := P14Diagnostic.twins(name, seed)
	var slot: Variant = SlotScript.open_p15("normal", 0, 1, P13Strategy.talents_of(name))
	if seed != 1250:
		slot.calendar["seed"] = seed
		slot.events = RngScript.from_seed(seed, CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed, P13Slot.POLITICAL_STREAM)
	return [pair[0], pair[1], slot]


## The P14 choices transplanted onto the P15 slot with the committed P15
## choices (no scholars, no cover, the committed focus, no new discovery):
## the P15 plan of a player who never studies.
static func twin_choices(p14_choices: Dictionary, slot: Variant) -> Dictionary:
	var choices: Dictionary = p14_choices.duplicate(true)
	choices[Rules.SCHOLARS_ID] = slot.town.research["scholars"]
	choices[Rules.SCHOLAR_COVER_ID] = 0
	choices[Rules.RESEARCH_FOCUS_ID] = slot.town.research["active"]
	choices[Rules.RESEARCH_COMMISSION_ID] = Rules.NO_DISCOVERY
	return choices


## One paired month: [P13 after, P14 after, P15 after, P14 record, P15
## record] or [] with errors. The P14 and P15 records and slots must be equal
## without the P15 wrapper (P14 itself is checked against P13 by P14's own
## identity_step).
static func identity_step(name: String, twin: Variant, p14: Variant, slot: Variant, errors: Array[String]) -> Array:
	var label := "identity %s month %d" % [name, slot.town.month]
	var p14_step := P14Diagnostic.identity_step(name, twin, p14, errors)
	if p14_step.is_empty():
		return []
	var twin_plan: Variant = null
	# P14's identity_step sealed the P13 plan of the strategy; the P14 choices
	# are recomputed from the same slot (deterministic) for the transplant.
	twin_plan = P13Strategy.plan_for(name, twin)
	var p14_choices := P14Diagnostic.twin_choices(twin_plan, p14)
	var frozen := Month.freeze(slot, twin_choices(p14_choices, slot))
	var draws := [slot.rng.get_draw_count(), slot.events.get_draw_count()]
	var forecast := Month.project(slot, frozen)
	if not forecast.is_ok() or [slot.rng.get_draw_count(), slot.events.get_draw_count()] != draws:
		errors.append(label + ": the P15 forecast failed or drew: %s" % [forecast.get_errors()])
		return []
	var b = Month.resolve(slot, frozen)
	if not b.is_ok():
		errors.append(label + ": the P15 Seal failed: %s" % [b.get_errors()])
		return []
	var ra: Dictionary = p14_step[3]
	var rb: Dictionary = b.get_outcome()["record"]
	if Rules.record_text(forecast.get_record()) != Rules.record_text(rb):
		errors.append(label + ": the P15 forecast differs from its Seal")
		return []
	if int(rb["research"]["work"]["points"]) != 0 or rb["research"]["commission"]["id"] != Rules.NO_DISCOVERY or rb["treasury"]["indebted"]:
		errors.append(label + ": the no-research player studied or went into debt")
		return []
	var next_slot: Variant = b.get_state()
	if JSON.stringify(Rules.strip_wrapper(ra), "", true) != JSON.stringify(Rules.strip_wrapper(rb), "", true):
		errors.append(label + ": the P15 record without research differs from P14")
		return []
	if slot_text(p14_step[1]) != slot_text(next_slot):
		errors.append(label + ": the P15 slot without research differs from P14")
		return []
	return [p14_step[0], p14_step[1], next_slot, ra, rb]


## Strategy name on P14 Normal against the same choices on P15 Normal (no
## research, no debt): equal once the P15 wrapper is removed, every month.
static func identity(months: int, errors: Array[String], name: String = IDENTITY_PLAYER, seed: int = 1250) -> Dictionary:
	var three := triplets(name, seed)
	var twin: Variant = three[0]
	var p14: Variant = three[1]
	var slot: Variant = three[2]
	var compared := 0
	for i in months:
		if twin.is_finished() or p14.is_finished() or slot.is_finished():
			break
		var step := identity_step(name, twin, p14, slot, errors)
		if step.is_empty():
			return {}
		twin = step[0]
		p14 = step[1]
		slot = step[2]
		compared += 1
	if p14.is_finished() != slot.is_finished() or p14.status != slot.status or int(p14.total) != int(slot.total):
		errors.append("identity %s: the runs end differently" % name)
		return {}
	return {"months": compared, "status": slot.status, "total": slot.total, "survived": slot.score["survived"]}


## The comparable part of a P14 or P15 slot without the P15 wrapper (P14's
## slot_text pieces; the P14 wrapper is kept, both sides have it).
static func slot_text(slot: Variant) -> String:
	return JSON.stringify(Rules.strip_wrapper([slot.chronicle.back() if not slot.chronicle.is_empty() else {}, slot.town.to_opening(), slot.score,
		slot.political, slot.politics, slot.crises, slot.crisis, slot.policy, slot.memory, slot.eligible, slot.total, slot.status,
		slot.rng.to_dict(), slot.events.to_dict(), slot.carry]), "", true)


static func replay() -> Dictionary:
	var errors: Array[String] = []
	var lines := PackedStringArray()
	var routes := {
		"research": play("research", RESEARCH_MONTHS, 1250, lines, errors, Codec.new("normal")),
		"debt": play("debt", DEBT_MONTHS, 1250, lines, errors, Codec.new("normal")),
		"challenge": challenge_route(lines, errors),
		"identity": identity(IDENTITY_MONTHS, errors),
	}
	if errors.is_empty() and routes["challenge"].get("status", "") != "complete":
		errors.append("the Research route did not complete (%s)" % routes["challenge"].get("status", "?"))
	var months := 0
	for key in ["research", "debt", "challenge"]:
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
		return "P15 research replay: FAIL (%s)" % ("; ".join(PackedStringArray(result.errors)) if not (result.errors as Array).is_empty() else "incomplete")
	if not result.agree:
		return "P15 research replay: FAIL (independent runs differ)"
	if not result.pinned:
		return "P15 research replay: SELF-MATCH (%s, not pinned)" % digest.left(8)
	if result.ok:
		return "P15 research replay: MATCH (%s)" % digest.left(8)
	return "P15 research replay: FAIL (%s, expected %s)" % [digest.left(8), (result.expected as String).left(8)]


static func summary(result: Dictionary) -> Dictionary:
	return {
		"run_kind": "p15_research", "ok": result.ok, "complete": result.complete, "agree": result.agree, "pinned": result.pinned,
		"months": result.months, "sha256": result.sha256, "expected": result.expected, "routes": result.routes, "errors": result.errors,
		"status": format_status(result),
	}
