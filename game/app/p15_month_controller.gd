class_name P15MonthController
extends "res://app/p14_month_controller.gd"
## One P15 slot: the P14 controller API (calendar, climate, politics, crises,
## policies, storage, cover, taxes, score, Chronicle, runs, records, Legacy
## profile, purchases, the Regional Market and production) over a P15 slot,
## plus research and the treasury: the standing scholars and their cover, the
## research focus (pause, switch, resume), the month's new discovery (the one
## action point shared with Projects), the discoveries and their reasons, the
## P15 kinds, the signed treasury with its debt duration and the expected
## political pressure of a debt.
##
## Slots live in user://towngame/p15/<normal|research>; the P15 Normal
## records and the real P15 profile in user://towngame/p15/records and
## user://towngame/p15/profile. The P1-P4 directories and the P5-P14 roots
## are refused before any storage access; nothing is migrated, imported, read
## or written there, so no earlier save can change the P15 profile, and the
## P14, P13, P12 and P11 profiles stay exactly as saved.
##
## Finalization (Normal) is P12's (the terminal slot, then the record, then
## floor(final score / 100) LP once per run id). The Research challenge is
## practice: no record and no LP; Restart starts it again.
const P15Slot := preload("res://domain/p15_state.gd")
const P15Kind := preload("res://app/p15_run_kind.gd")
const P15Codec := preload("res://persistence/p15_generation_codec.gd")
const P15Book := preload("res://app/p15_record_book.gd")
const P15R := preload("res://domain/p15_rules.gd")
const P15PoliticsRules := preload("res://domain/p15_politics.gd")
const P15MonthScript := preload("res://domain/p15_month.gd")
const P14_ROOT_DIR := "user://towngame/p14"
const P15_ROOT := "user://towngame/p15"

var _p15_key := "normal"


func _init(key: String = "normal", root: String = P15_ROOT, io: StorageIOScript = null) -> void:
	super(key, root, io)
	_p15_key = key
	_p14_key = key
	_p13_key = key
	_p12_key = key
	_profile_key = str(P15Slot.P15_PROFILES.get(key, "invalid"))
	_slot_key = "normal"
	_scenario = key
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_legacy_kind = P15Kind.new(key if P15Slot.P15_SLOTS.has(key) else "normal")
	_kind = _legacy_kind
	_slot_store = StoreScript.new(_directory, io, P15Codec.new(key))
	_legacy_tx = LegacyTransaction.new(_slot_store, _legacy_kind)
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P15Book.new(_root + "/" + RECORD_DIRS["normal"], io)
	_profile = Profile.new(_root + "/" + PROFILE_DIRS["normal"], "normal", io)


static func p15_records_directory(root: String = P15_ROOT) -> String:
	return root.trim_suffix("/") + "/" + RECORD_DIRS["normal"]


static func p15_profile_directory(root: String = P15_ROOT) -> String:
	return root.trim_suffix("/") + "/" + PROFILE_DIRS["normal"]


func get_p15_key() -> String:
	return _p15_key


func _p15() -> P15Slot:
	return _legacy_slot() as P15Slot


func _valid_location() -> bool:
	if not P15Slot.P15_SLOTS.has(_p15_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


func purchase_blocker(talent: String) -> String:
	if _p15_key != "normal":
		return "Talents are bought on the Legacy screen of your P15 Normal settlement."
	return super.purchase_blocker(talent)


# --- Research ------------------------------------------------------------------------------

## Standing scholars; their cover request never exceeds them. Free.
func set_scholars(workers: int) -> bool:
	var values := _plan_values()
	var edits := {P15R.SCHOLARS_ID: workers}
	if values.has(P15R.SCHOLAR_COVER_ID) and int(values[P15R.SCHOLAR_COVER_ID]) > workers:
		edits[P15R.SCHOLAR_COVER_ID] = maxi(0, workers)
	return apply_edits(edits)


## The research focus: a funded discovery (resume or switch, free) or "none"
## (pause; the paid progress is kept).
func set_research_focus(id: String) -> bool:
	return apply_edits({P15R.RESEARCH_FOCUS_ID: id})


## Commissions a new discovery this month (the one action point and its
## up-front Coin); it becomes the month's focus. "none" cancels the plan and
## restores the committed focus.
func commission_research(id: String) -> bool:
	if id == P15R.NO_DISCOVERY:
		var slot := _p15()
		if slot == null:
			return false
		return apply_edits({P15R.RESEARCH_COMMISSION_ID: P15R.NO_DISCOVERY, P15R.RESEARCH_FOCUS_ID: slot.town.research["active"]})
	return apply_edits({P15R.RESEARCH_COMMISSION_ID: id, P15R.RESEARCH_FOCUS_ID: id})


## The three discoveries of this plan (P15Plan.research_options) with the
## month's forecast work; [] without a plan.
func get_research_options() -> Array[Dictionary]:
	var plan: Variant = _tx.peek_plan()
	var none: Array[Dictionary] = []
	if plan == null:
		return none
	return plan.research_options()


## Research of this plan: {places, halls, planned, committed, cover, focus,
## commission, committed_focus, rate, action_points, forecast, work (the
## forecast work block), institutions, scholars_next}; {} without a slot.
func get_research_view() -> Dictionary:
	var slot := _p15()
	var plan: Variant = _tx.peek_plan()
	if slot == null or plan == null:
		return {}
	var town: Variant = slot.town
	var values: Dictionary = plan.get_values()
	var view := {
		"places": town.scholar_places(), "halls": town.buildings.get(P15R.HALL_KIND, 0), "planned": plan.get_scholars(),
		"committed": town.research["scholars"], "cover": values[P15R.SCHOLAR_COVER_ID], "focus": plan.get_research_focus(),
		"commission": plan.get_research_commission(), "committed_focus": town.research["active"],
		"rate": int(town.fixture_inputs["research"]["scholar_rate"]), "hall_places": int(town.fixture_inputs["research"]["hall_places"]),
		"action_points": plan.get_action_points(), "forecast": false,
	}
	var forecast := get_forecast()
	if forecast != null and forecast.is_ok():
		var research: Dictionary = forecast.get_record()["research"]
		view["forecast"] = true
		view["work"] = (research["work"] as Dictionary).duplicate(true)
		view["institutions"] = (research["institutions"] as Dictionary).duplicate(true)
		view["scholars_next"] = (research["scholars_next"] as Dictionary).duplicate()
	return view


## The signed treasury of this plan: {coin (opening), debt_months, forecast,
## treasury (the forecast block: closing, research charges, debt depth,
## duration, pressure, erosion), politics (expected political month with the
## debt, no draw)}; {} without a slot.
func get_treasury_view() -> Dictionary:
	var slot := _p15()
	if slot == null:
		return {}
	var view := {"coin": slot.town.stocks["coin"], "debt_months": slot.town.research["debt_months"], "forecast": false}
	var forecast := get_forecast()
	if forecast != null and forecast.is_ok():
		view["forecast"] = true
		view["treasury"] = (forecast.get_record()["treasury"] as Dictionary).duplicate()
		view["politics"] = get_political_forecast()
	return view


## The sealed research and treasury of the last month ({} before the first Seal).
func get_last_research() -> Dictionary:
	var outcome := get_last_outcome()
	if outcome.is_empty() or not (outcome["record"] as Dictionary).has("research"):
		return {}
	var record: Dictionary = outcome["record"]
	return {"research": (record["research"] as Dictionary).duplicate(true), "treasury": (record["treasury"] as Dictionary).duplicate()}


# --- P14 views with the P15 kinds, scholars and politics ---------------------------------

func get_cover_view() -> Dictionary:
	var view := super.get_cover_view()
	var forecast := get_forecast()
	if view.is_empty() or forecast == null or not forecast.is_ok():
		return view
	var record: Dictionary = forecast.get_record()
	for role in view["roles"]:
		var id: String = role["id"]
		if id == P15R.SCHOLAR_ROLE:
			role["label"] = "Scholars"
		elif id == P15R.COMMISSION_STEP:
			role["label"] = "New " + str(P15R.KIND_LABELS.get(record["plan"]["commission"]["kind"], "project")).to_lower()
		elif id != P15R.MILL_ROLE and not P15R.JOB_IDS.has(id):
			for p in record["opening"]["projects"]:
				if p["id"] == id:
					role["label"] = P15R.project_label(p["kind"], id)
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
			views[res["id"]] = P15R.project_view(res, baseline.fixture_inputs)
	for p in baseline.projects:
		var pid: String = p["id"]
		var spec: Dictionary = baseline.fixture_inputs["project_kinds"][p["kind"]]
		var planks := P15R.plank_cost_at(baseline.fixture_inputs, p["kind"], p["tier"])
		out.append({
			"id": pid, "label": P15R.project_label(p["kind"], pid), "kind": p["kind"], "job": spec["job"],
			"commissioned_month": p["commissioned_month"], "progress": p["progress"], "work_units": p["work_units"],
			"remaining_units": int(p["work_units"]) - int(p["progress"]), "max_workers": spec["max_workers"], "tier": p["tier"],
			"unit_cost": (spec["unit_cost"] as Dictionary).duplicate(), "storage": P15R.is_storage(p["kind"]), "market": p["kind"] == P15R.MARKET_KIND,
			"sawmill": p["kind"] == P15R.SAWMILL_KIND, "upgrade": p["kind"] == P15R.UPGRADE_KIND, "hall": P15R.is_hall(p["kind"]),
			"new_kind": P15R.is_new_kind(p["kind"]), "plank_unit": planks["unit"], "bonus_text": P15R.bonus_text(baseline.fixture_inputs, p["kind"]),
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
	var opening: Dictionary = baseline.to_opening()
	var per_building := {}
	for kind in P15R.UPGRADE_BASES:
		per_building[kind] = P15R.per_building_counts(opening, kind)
	return {
		"buildings": baseline.buildings.duplicate(), "capacity": P15R.job_capacity(baseline.fixture_inputs, baseline.buildings),
		"base_capacity": (baseline.fixture_inputs["job_capacity"] as Dictionary).duplicate(),
		"storage": P15R.storage_capacity(baseline.fixture_inputs, baseline.buildings),
		"trade_capacity": P15R.trade_capacity(baseline.fixture_inputs, baseline.buildings),
		"plank_storage": P15R.plank_storage(baseline.fixture_inputs, baseline.buildings),
		"mill_places": P15R.mill_places(baseline.fixture_inputs, baseline.buildings),
		"scholar_places": P15R.scholar_places(baseline.fixture_inputs, baseline.buildings),
		"irrigated_places": P15R.irrigated_places(baseline.fixture_inputs, baseline.buildings),
		"upgrades": P15R.upgrade_counts(opening), "per_building": per_building,
	}


func get_last_summary() -> Dictionary:
	var outcome := get_last_outcome()
	var baseline: Variant = get_baseline()
	if outcome.is_empty() or baseline == null:
		return {}
	var summary := P15R.summarize(outcome["record"], baseline.fixture_inputs)
	summary["month"] = outcome["from_month"]
	return summary


func get_political_forecast() -> Dictionary:
	if is_terminal():
		return {}
	var forecast := get_forecast()
	var policy := get_policy_forecast()
	var slot := _p15()
	if forecast == null or not forecast.is_ok() or policy.is_empty() or slot == null:
		return {}
	return P15PoliticsRules.project_politics(slot.political, forecast.get_record(), policy)


func get_political_breakdown() -> Dictionary:
	var forecast := get_forecast()
	var policy := get_policy_forecast()
	var slot := _p15()
	if forecast == null or not forecast.is_ok() or policy.is_empty() or slot == null:
		return {}
	return P15PoliticsRules.breakdown(slot.political, forecast.get_record(), policy)


func get_last_political_breakdown() -> Dictionary:
	var slot := _p15()
	var outcome := get_last_outcome()
	if slot == null or outcome.is_empty() or slot.policy_record.is_empty() or slot.politics.is_empty():
		return {}
	var before := {"legitimacy": slot.politics["legitimacy_before"], "unrest": slot.politics["unrest_before"]}
	return P15PoliticsRules.breakdown(before, outcome["record"], slot.policy_record)


func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _p15()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var frozen := P15MonthScript.freeze(slot, values)
	var forecast: Variant = P15MonthScript.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	return {
		"effects": P12Tax.effects(forecast.get_record(), slot.policy, slot.town.fixture_inputs, slot.crisis_modifiers()), "policy": policy,
		"politics": P15PoliticsRules.project_politics(slot.political, forecast.get_record(), policy) if not policy.is_empty() else {},
	}


func get_policy_modifiers() -> Dictionary:
	var slot := _p15()
	return P15MonthScript.modifiers_for(slot, get_planned_policies()) if slot != null else {}


func get_world_pressure() -> Dictionary:
	var slot := _p15()
	return P12CrisisRules.outlook(slot.month_index(), slot.town, P15Slot.allows_new_crises_p15(_p15_key)) if slot != null else {}
