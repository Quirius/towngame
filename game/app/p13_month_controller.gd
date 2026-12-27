class_name P13MonthController
extends "res://app/p12_month_controller.gd"
## One P13 slot: the P12 controller API (calendar, climate, politics, crises,
## policies, storage, cover, taxes, score, Chronicle, runs, records, Legacy
## profile and purchases) over a P13 slot, plus the Regional Market: the
## planned standing orders, the month's quotes, the shared trade capacity
## and every order's forecast fill with its reasons.
##
## Slots live in user://towngame/p13/<normal|trade>; the P13 Normal records
## and the real P13 profile in user://towngame/p13/records and
## user://towngame/p13/profile. The P1-P4 directories and the P5-P12 roots
## are refused before any storage access; nothing is migrated, imported, read
## or written there, so no earlier save can change the P13 profile, and the
## P12 and P11 profiles stay exactly as saved.
##
## Finalization (Normal) is P12's (the terminal slot, then the record, then
## floor(final score / 100) LP once per run id). The Trade challenge is
## practice: no record and no LP; Restart starts it again.
const P13Slot := preload("res://domain/p13_state.gd")
const P13Kind := preload("res://app/p13_run_kind.gd")
const P13Codec := preload("res://persistence/p13_generation_codec.gd")
const P13Book := preload("res://app/p13_record_book.gd")
const P13R := preload("res://domain/p13_rules.gd")
const P13MarketRules := preload("res://domain/p13_market.gd")
const P13MonthScript := preload("res://domain/p13_month.gd")
const P12_ROOT_DIR := "user://towngame/p12"
const P13_ROOT := "user://towngame/p13"

var _p13_key := "normal"


func _init(key: String = "normal", root: String = P13_ROOT, io: StorageIOScript = null) -> void:
	super("normal", root, io)
	_p13_key = key
	_p12_key = key
	_profile_key = str(P13Slot.P13_PROFILES.get(key, "invalid"))
	_slot_key = "normal"
	_scenario = key
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_legacy_kind = P13Kind.new(key if P13Slot.P13_SLOTS.has(key) else "normal")
	_kind = _legacy_kind
	_slot_store = StoreScript.new(_directory, io, P13Codec.new(key))
	_legacy_tx = LegacyTransaction.new(_slot_store, _legacy_kind)
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P13Book.new(_root + "/" + RECORD_DIRS["normal"], io)
	_profile = Profile.new(_root + "/" + PROFILE_DIRS["normal"], "normal", io)


static func p13_records_directory(root: String = P13_ROOT) -> String:
	return root.trim_suffix("/") + "/" + RECORD_DIRS["normal"]


static func p13_profile_directory(root: String = P13_ROOT) -> String:
	return root.trim_suffix("/") + "/" + PROFILE_DIRS["normal"]


func get_p13_key() -> String:
	return _p13_key


func _p13() -> P13Slot:
	return _legacy_slot() as P13Slot


func _valid_location() -> bool:
	if not P13Slot.P13_SLOTS.has(_p13_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


func purchase_blocker(talent: String) -> String:
	if _p13_key != "normal":
		return "Talents are bought on the Legacy screen of your P13 Normal settlement."
	return super.purchase_blocker(talent)


# --- Regional Market ---------------------------------------------------------------------

## Planned orders {good: {side, reserve, limit, priority, price}}; {} without a plan.
func get_orders() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	return plan.get_orders() if plan != null else {}


func get_committed_orders() -> Dictionary:
	var slot := _p13()
	if slot == null:
		return {}
	var town: Variant = slot.town
	return (town.market_orders as Dictionary).duplicate(true)


## Edits one field of one standing order (free; never an action point).
func set_order(good: String, field: String, value: Variant) -> bool:
	return apply_edits({P13MarketRules.choice_id(good, field): value})


## Edits several fields of one order as one command.
func set_order_fields(good: String, fields: Dictionary) -> bool:
	var edits := {}
	for field in fields:
		edits[P13MarketRules.choice_id(good, str(field))] = fields[field]
	return apply_edits(edits) if not edits.is_empty() else false


## Restores every order to the committed standing orders.
func reset_orders() -> bool:
	return reset_subpage(P13R.SUBPAGE_MARKET)


## The market of this plan: the forecast's market block (capacity, quotes,
## entries with wanted, filled, Coin and reasons, momentum) plus the opening
## Coin, the planned and committed orders; quotes and capacity only without a
## forecast.
func get_market_view() -> Dictionary:
	var slot := _p13()
	if slot == null:
		return {}
	var town: Variant = slot.town
	var forecast := get_forecast()
	var view: Dictionary = {}
	if forecast != null and forecast.is_ok():
		view = (forecast.get_record()["market"] as Dictionary).duplicate(true)
		view["forecast"] = true
	else:
		view = {"capacity": town.trade_capacity(), "quotes": P13MonthScript.quotes_for(slot), "forecast": false,
			"momentum_before": (town.market_momentum as Dictionary).duplicate()}
	view["coin"] = town.stocks["coin"]
	view["planned"] = get_orders()
	view["committed"] = get_committed_orders()
	return view


## The sealed market of the last month ({} before the first Seal).
func get_last_market() -> Dictionary:
	var outcome := get_last_outcome()
	if outcome.is_empty() or not (outcome["record"] as Dictionary).has("market"):
		return {}
	return (outcome["record"]["market"] as Dictionary).duplicate(true)


# --- P12 views with the P13 kinds ---------------------------------------------------------

func get_cover_view() -> Dictionary:
	var view := super.get_cover_view()
	var forecast := get_forecast()
	if view.is_empty() or forecast == null or not forecast.is_ok():
		return view
	var record: Dictionary = forecast.get_record()
	for role in view["roles"]:
		var id: String = role["id"]
		if id == P13R.COMMISSION_STEP:
			role["label"] = "New " + str(P13R.KIND_LABELS.get(record["plan"]["commission"]["kind"], "project")).to_lower()
		elif not P13R.JOB_IDS.has(id):
			for p in record["opening"]["projects"]:
				if p["id"] == id:
					role["label"] = P13R.project_label(p["kind"], id)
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
			views[res["id"]] = P13R.project_view(res, baseline.fixture_inputs)
	for p in baseline.projects:
		var pid: String = p["id"]
		var spec: Dictionary = baseline.fixture_inputs["project_kinds"][p["kind"]]
		out.append({
			"id": pid, "label": P13R.project_label(p["kind"], pid), "kind": p["kind"], "job": spec["job"],
			"commissioned_month": p["commissioned_month"], "progress": p["progress"], "work_units": p["work_units"],
			"remaining_units": int(p["work_units"]) - int(p["progress"]), "max_workers": spec["max_workers"], "tier": p["tier"],
			"unit_cost": (spec["unit_cost"] as Dictionary).duplicate(), "storage": P13R.is_storage(p["kind"]), "market": P13R.is_market(p["kind"]),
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
		"buildings": baseline.buildings.duplicate(), "capacity": P13R.job_capacity(baseline.fixture_inputs, baseline.buildings),
		"base_capacity": (baseline.fixture_inputs["job_capacity"] as Dictionary).duplicate(),
		"storage": P13R.storage_capacity(baseline.fixture_inputs, baseline.buildings),
		"trade_capacity": P13R.trade_capacity(baseline.fixture_inputs, baseline.buildings),
	}


func get_last_summary() -> Dictionary:
	var outcome := get_last_outcome()
	var baseline: Variant = get_baseline()
	if outcome.is_empty() or baseline == null:
		return {}
	var summary := P13R.summarize(outcome["record"], baseline.fixture_inputs)
	summary["month"] = outcome["from_month"]
	return summary


func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _p13()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var frozen := P13MonthScript.freeze(slot, values)
	var forecast: Variant = P13MonthScript.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	return {
		"effects": P12Tax.effects(forecast.get_record(), slot.policy, slot.town.fixture_inputs, slot.crisis_modifiers()), "policy": policy,
		"politics": P12Tax.project_politics(slot.political, forecast.get_record(), policy) if not policy.is_empty() else {},
	}


func get_policy_modifiers() -> Dictionary:
	var slot := _p13()
	return P13MonthScript.modifiers_for(slot, get_planned_policies()) if slot != null else {}


func get_world_pressure() -> Dictionary:
	var slot := _p13()
	return P12CrisisRules.outlook(slot.month_index(), slot.town, P13Slot.allows_new_crises_p13(_p13_key)) if slot != null else {}
