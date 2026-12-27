class_name P14MonthController
extends "res://app/p13_month_controller.gd"
## One P14 slot: the P13 controller API (calendar, climate, politics, crises,
## policies, storage, cover, taxes, score, Chronicle, runs, records, Legacy
## profile, purchases and the Regional Market) over a P14 slot, plus
## production: the standing Sawmill workers and their cover, the milling
## reserve, the Plank order and quote, the month's exact milling and Plank
## forecast and the Market upgrades.
##
## Slots live in user://towngame/p14/<normal|production>; the P14 Normal
## records and the real P14 profile in user://towngame/p14/records and
## user://towngame/p14/profile. The P1-P4 directories and the P5-P13 roots
## are refused before any storage access; nothing is migrated, imported, read
## or written there, so no earlier save can change the P14 profile, and the
## P13, P12 and P11 profiles stay exactly as saved.
##
## Finalization (Normal) is P12's (the terminal slot, then the record, then
## floor(final score / 100) LP once per run id). The Production challenge is
## practice: no record and no LP; Restart starts it again.
const P14Slot := preload("res://domain/p14_state.gd")
const P14Kind := preload("res://app/p14_run_kind.gd")
const P14Codec := preload("res://persistence/p14_generation_codec.gd")
const P14Book := preload("res://app/p14_record_book.gd")
const P14R := preload("res://domain/p14_rules.gd")
const P14PlankMarket := preload("res://domain/p14_market.gd")
const P14MonthScript := preload("res://domain/p14_month.gd")
const P13_ROOT_DIR := "user://towngame/p13"
const P14_ROOT := "user://towngame/p14"

var _p14_key := "normal"


func _init(key: String = "normal", root: String = P14_ROOT, io: StorageIOScript = null) -> void:
	super(key, root, io)
	_p14_key = key
	_p13_key = key
	_p12_key = key
	_profile_key = str(P14Slot.P14_PROFILES.get(key, "invalid"))
	_slot_key = "normal"
	_scenario = key
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_legacy_kind = P14Kind.new(key if P14Slot.P14_SLOTS.has(key) else "normal")
	_kind = _legacy_kind
	_slot_store = StoreScript.new(_directory, io, P14Codec.new(key))
	_legacy_tx = LegacyTransaction.new(_slot_store, _legacy_kind)
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P14Book.new(_root + "/" + RECORD_DIRS["normal"], io)
	_profile = Profile.new(_root + "/" + PROFILE_DIRS["normal"], "normal", io)


static func p14_records_directory(root: String = P14_ROOT) -> String:
	return root.trim_suffix("/") + "/" + RECORD_DIRS["normal"]


static func p14_profile_directory(root: String = P14_ROOT) -> String:
	return root.trim_suffix("/") + "/" + PROFILE_DIRS["normal"]


func get_p14_key() -> String:
	return _p14_key


func _p14() -> P14Slot:
	return _legacy_slot() as P14Slot


func _valid_location() -> bool:
	if not P14Slot.P14_SLOTS.has(_p14_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


func purchase_blocker(talent: String) -> String:
	if _p14_key != "normal":
		return "Talents are bought on the Legacy screen of your P14 Normal settlement."
	return super.purchase_blocker(talent)


# --- Regional Market with Planks -------------------------------------------------------

## Planned orders {food, planks, stone, wood}; {} without a plan.
func get_orders() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	if plan == null:
		return {}
	var orders: Dictionary = plan.get_orders()
	orders[P14R.PLANKS] = plan.get_plank_order()
	return orders


func get_committed_orders() -> Dictionary:
	var slot := _p14()
	if slot == null:
		return {}
	var town: Variant = slot.town
	var orders: Dictionary = (town.market_orders as Dictionary).duplicate(true)
	orders[P14R.PLANKS] = (town.works["plank_order"] as Dictionary).duplicate()
	return orders


## P13's market view with the Plank entry and quote under "planks" (the
## entries, quotes, bought and sold then hold four goods).
func get_market_view() -> Dictionary:
	var slot := _p14()
	if slot == null:
		return {}
	var town: Variant = slot.town
	var forecast := get_forecast()
	var view: Dictionary = {}
	if forecast != null and forecast.is_ok():
		var record: Dictionary = forecast.get_record()
		view = (record["market"] as Dictionary).duplicate(true)
		view["entries"][P14R.PLANKS] = (record["works"]["plank_entry"] as Dictionary).duplicate(true)
		view["quotes"][P14R.PLANKS] = (record["works"]["plank_quote"] as Dictionary).duplicate(true)
		view["bought"][P14R.PLANKS] = record["works"]["planks"]["market_bought"]
		view["sold"][P14R.PLANKS] = record["works"]["planks"]["market_sold"]
		view["forecast"] = true
	else:
		var quotes: Dictionary = P14MonthScript.quotes_for(slot)
		quotes[P14R.PLANKS] = P14MonthScript.plank_quote_for(slot)
		view = {"capacity": town.trade_capacity(), "quotes": quotes, "forecast": false,
			"momentum_before": (town.market_momentum as Dictionary).duplicate()}
	view["coin"] = town.stocks["coin"]
	view["planned"] = get_orders()
	view["committed"] = get_committed_orders()
	return view


## The sealed market of the last month with the Plank entry ({} before the
## first Seal).
func get_last_market() -> Dictionary:
	var outcome := get_last_outcome()
	if outcome.is_empty() or not (outcome["record"] as Dictionary).has("works"):
		return {}
	var record: Dictionary = outcome["record"]
	var market: Dictionary = (record["market"] as Dictionary).duplicate(true)
	market["entries"][P14R.PLANKS] = (record["works"]["plank_entry"] as Dictionary).duplicate(true)
	return market


# --- Production ------------------------------------------------------------------------

func set_mill_workers(workers: int) -> bool:
	var values := _plan_values()
	var edits := {P14R.MILL_WORKERS_ID: workers}
	if values.has(P14R.MILL_COVER_ID) and int(values[P14R.MILL_COVER_ID]) > workers:
		edits[P14R.MILL_COVER_ID] = maxi(0, workers)
	return apply_edits(edits)


## The Wood the Sawmill always leaves (and a Wood export keeps while a
## Sawmill stands). Free; never an action point.
func set_mill_reserve(reserve: int) -> bool:
	return apply_edits({P14R.MILL_RESERVE_ID: reserve})


## Production of this plan: {places, planned, committed, reserve, rate,
## planks (stock), plank_capacity, upgrades {markets, upgraded, queued,
## eligible}, trade_capacity, trade_next, forecast, mill (the forecast mill
## block), plank (the forecast Plank ledger), plank_storage}; {} without a slot.
func get_works_view() -> Dictionary:
	var slot := _p14()
	var plan: Variant = _tx.peek_plan()
	if slot == null or plan == null:
		return {}
	var town: Variant = slot.town
	var opening: Dictionary = town.to_opening()
	var view := {
		"committed": town.works["mill_workers"], "places": town.mill_places(), "planned": plan.get_mill_workers(),
		"rate": int(town.fixture_inputs["works"]["mill_rate"]), "jobs": int(town.fixture_inputs["works"]["mill_jobs"]), "reserve": plan.get_mill_reserve(),
		"committed_reserve": town.works["mill_reserve"], "planks": town.works["planks"], "plank_capacity": town.plank_storage(),
		"sawmills": town.buildings.get(P14R.SAWMILL_KIND, 0), "upgrades": P14R.upgrade_counts(opening),
		"trade_capacity": town.trade_capacity(), "upgrade_bonus": int(town.fixture_inputs["works"]["upgrade_capacity_bonus"]),
		"forecast": false,
	}
	var forecast := get_forecast()
	if forecast != null and forecast.is_ok():
		var works: Dictionary = forecast.get_record()["works"]
		view["forecast"] = true
		view["mill"] = (works["mill"] as Dictionary).duplicate(true)
		view["plank"] = (works["planks"] as Dictionary).duplicate()
		view["plank_storage"] = (works["plank_storage"] as Dictionary).duplicate()
		view["trade_next"] = forecast.get_record()["market"]["capacity_next"]
	return view


## The sealed works of the last month ({} before the first Seal).
func get_last_works() -> Dictionary:
	var outcome := get_last_outcome()
	if outcome.is_empty() or not (outcome["record"] as Dictionary).has("works"):
		return {}
	return (outcome["record"]["works"] as Dictionary).duplicate(true)


# --- P13 views with the P14 kinds ---------------------------------------------------------

func get_cover_view() -> Dictionary:
	var view := super.get_cover_view()
	var forecast := get_forecast()
	if view.is_empty() or forecast == null or not forecast.is_ok():
		return view
	var record: Dictionary = forecast.get_record()
	for role in view["roles"]:
		var id: String = role["id"]
		if id == P14R.MILL_ROLE:
			role["label"] = "Sawmill"
		elif id == P14R.COMMISSION_STEP:
			role["label"] = "New " + str(P14R.KIND_LABELS.get(record["plan"]["commission"]["kind"], "project")).to_lower()
		elif not P14R.JOB_IDS.has(id):
			for p in record["opening"]["projects"]:
				if p["id"] == id:
					role["label"] = P14R.project_label(p["kind"], id)
	return view


func get_projects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan: Variant = _tx.peek_plan()
	if plan == null:
		return out
	var baseline: Variant = plan.get_baseline()
	var values: Dictionary = plan.get_values()
	var forecast := get_forecast()
	var views := {}
	if forecast != null and forecast.is_ok():
		for res in forecast.get_project_results():
			views[res["id"]] = P14R.project_view(res, baseline.fixture_inputs)
	for p in baseline.projects:
		var pid: String = p["id"]
		var spec: Dictionary = baseline.fixture_inputs["project_kinds"][p["kind"]]
		var planks := P14R.plank_cost_at(baseline.fixture_inputs, p["kind"], p["tier"])
		out.append({
			"id": pid, "label": P14R.project_label(p["kind"], pid), "kind": p["kind"], "job": spec["job"],
			"commissioned_month": p["commissioned_month"], "progress": p["progress"], "work_units": p["work_units"],
			"remaining_units": int(p["work_units"]) - int(p["progress"]), "max_workers": spec["max_workers"], "tier": p["tier"],
			"unit_cost": (spec["unit_cost"] as Dictionary).duplicate(), "storage": P14R.is_storage(p["kind"]), "market": P14R.is_market(p["kind"]),
			"sawmill": P14R.is_sawmill(p["kind"]), "upgrade": P14R.is_upgrade(p["kind"]), "plank_unit": planks["unit"],
			"committed": {"workers": p["workers"], "priority": p["priority"]},
			"planned": {
				"workers": values[pid + "_workers"], "priority": values[pid + "_priority"], "reserve": values[pid + "_reserve"],
				"cancel": values[pid + "_cancel"], "paused": values[pid + "_workers"] == 0 and not values[pid + "_cancel"],
				"cover": values[pid + "_cover"],
			},
			"forecast": views.get(pid, {}),
		})
	return out


func get_buildings() -> Dictionary:
	var baseline: Variant = get_baseline()
	if baseline == null:
		return {}
	return {
		"buildings": baseline.buildings.duplicate(), "capacity": P14R.job_capacity(baseline.fixture_inputs, baseline.buildings),
		"base_capacity": (baseline.fixture_inputs["job_capacity"] as Dictionary).duplicate(),
		"storage": P14R.storage_capacity(baseline.fixture_inputs, baseline.buildings),
		"trade_capacity": P14R.trade_capacity(baseline.fixture_inputs, baseline.buildings),
		"plank_storage": P14R.plank_storage(baseline.fixture_inputs, baseline.buildings),
		"mill_places": P14R.mill_places(baseline.fixture_inputs, baseline.buildings),
		"upgrades": P14R.upgrade_counts(baseline.to_opening()),
	}


func get_last_summary() -> Dictionary:
	var outcome := get_last_outcome()
	var baseline: Variant = get_baseline()
	if outcome.is_empty() or baseline == null:
		return {}
	var summary := P14R.summarize(outcome["record"], baseline.fixture_inputs)
	summary["month"] = outcome["from_month"]
	return summary


func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _p14()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var frozen := P14MonthScript.freeze(slot, values)
	var forecast: Variant = P14MonthScript.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	return {
		"effects": P12Tax.effects(forecast.get_record(), slot.policy, slot.town.fixture_inputs, slot.crisis_modifiers()), "policy": policy,
		"politics": P12Tax.project_politics(slot.political, forecast.get_record(), policy) if not policy.is_empty() else {},
	}


func get_policy_modifiers() -> Dictionary:
	var slot := _p14()
	return P14MonthScript.modifiers_for(slot, get_planned_policies()) if slot != null else {}


func get_world_pressure() -> Dictionary:
	var slot := _p14()
	return P12CrisisRules.outlook(slot.month_index(), slot.town, P14Slot.allows_new_crises_p14(_p14_key)) if slot != null else {}
