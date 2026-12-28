class_name P16MonthController
extends "res://app/p15_month_controller.gd"
## One P16 slot: the P15 controller API (calendar, climate, politics, crises,
## policies, storage, cover, taxes, score, Chronicle, runs, records, Legacy
## profile, purchases, the Regional Market, production, research and the
## treasury) over a P16 slot, plus the run's fixed region: the reveal before
## the first month, the region overview and the month's regional effects
## (output yield and carry, trade capacity and availability, crisis
## severity) in every view that shows them.
##
## Slots live in user://towngame/p16/<normal|geography>; the P16 Normal
## records and the real P16 profile in user://towngame/p16/records and
## user://towngame/p16/profile. The P1-P4 directories and the P5-P15 roots
## are refused before any storage access; nothing is migrated, imported, read
## or written there, so no earlier save can change the P16 profile, and the
## P15 and earlier profiles stay exactly as saved.
##
## Region reveal. open() writes (or loads) the run's opening generation, which
## already holds the region, before any view can show it; the reveal is
## pending while the run has no sealed month and the player has not pressed
## Begin in this session, so an exit, a stale token, a retry or a cold reopen
## shows the same region again. Nothing here can change a region: a new
## region only comes with a new run number (start_new_run with abandon, the
## existing abandonment rule: the abandoned run earns nothing).
const P16Slot := preload("res://domain/p16_state.gd")
const P16Kind := preload("res://app/p16_run_kind.gd")
const P16Codec := preload("res://persistence/p16_generation_codec.gd")
const P16Book := preload("res://app/p16_record_book.gd")
const P16R := preload("res://domain/p16_rules.gd")
const P16MonthScript := preload("res://domain/p16_month.gd")
const Geo := preload("res://domain/p16_geography.gd")
const P16_ROOT := "user://towngame/p16"

var _p16_key := "normal"
## Begin pressed on the reveal of this run (run id + serial), this session.
var _acknowledged := ""


func _init(key: String = "normal", root: String = P16_ROOT, io: StorageIOScript = null) -> void:
	super(key, root, io)
	_p16_key = key
	_p15_key = key
	_p14_key = key
	_p13_key = key
	_p12_key = key
	_profile_key = str(P16Slot.P16_PROFILES.get(key, "invalid"))
	_slot_key = "normal"
	_scenario = key
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_legacy_kind = P16Kind.new(key if P16Slot.P16_SLOTS.has(key) else "normal")
	_kind = _legacy_kind
	_slot_store = StoreScript.new(_directory, io, P16Codec.new(key))
	_legacy_tx = LegacyTransaction.new(_slot_store, _legacy_kind)
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P16Book.new(_root + "/" + RECORD_DIRS["normal"], io)
	_profile = Profile.new(_root + "/" + PROFILE_DIRS["normal"], "normal", io)


static func p16_records_directory(root: String = P16_ROOT) -> String:
	return root.trim_suffix("/") + "/" + RECORD_DIRS["normal"]


static func p16_profile_directory(root: String = P16_ROOT) -> String:
	return root.trim_suffix("/") + "/" + PROFILE_DIRS["normal"]


func get_p16_key() -> String:
	return _p16_key


func _p16() -> P16Slot:
	return _legacy_slot() as P16Slot


func _valid_location() -> bool:
	if not P16Slot.P16_SLOTS.has(_p16_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT, P12_ROOT_DIR,
			P13_ROOT_DIR, P14_ROOT_DIR, P15_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


func purchase_blocker(talent: String) -> String:
	if _p16_key != "normal":
		return "Talents are bought on the Legacy screen of your P16 Normal settlement."
	return super.purchase_blocker(talent)


# --- Region ---------------------------------------------------------------------------

func _run_tag(slot: P16Slot) -> String:
	return "%s:%d:%d" % [slot.run_id, slot.serial, slot.started]


## True while the committed run has no sealed month and Begin was not pressed
## for it in this session (an exit or a reopen shows the same region again).
func is_region_reveal_pending() -> bool:
	var slot := _p16()
	if slot == null or slot.is_finished() or slot.sealed_months() > 0:
		return false
	return _acknowledged != _run_tag(slot)


## Begin on the reveal: the region is already saved with the opening; this
## only hides the reveal for this run. False without a committed run.
func acknowledge_region() -> bool:
	var slot := _p16()
	if slot == null:
		return false
	_acknowledged = _run_tag(slot)
	return true


## No month is sealed before the region is revealed and Begin is pressed.
## A fresh Normal settlement cannot be abandoned until its first sealed month.
## This prevents a zero-cost reroll even after Begin has been acknowledged.
func region_restart_blocked() -> bool:
	var slot := _p16()
	return slot != null and not slot.is_challenge() and not slot.is_finished() and slot.sealed_months() == 0


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	if region_restart_blocked():
		_chronicle_tx.refuse(["Seal the first month before abandoning this region."] as Array[String])
		return false
	return super.start_new_run(expected_token, abandon)


func can_seal() -> bool:
	return super.can_seal() and not is_region_reveal_pending()


func seal(expected_token: int) -> bool:
	if is_region_reveal_pending():
		return false
	return super.seal(expected_token)


## The run's region: P16Geography.view (labels, blurbs, coefficients, pros
## and cons) plus pending (the reveal), the carry and the challenge flag;
## {} without a slot.
func get_region_view() -> Dictionary:
	var slot := _p16()
	if slot == null:
		return {}
	var view := Geo.view(slot.region())
	view["pending"] = is_region_reveal_pending()
	view["carry"] = slot.town.geo_carry()
	view["challenge"] = slot.is_challenge()
	view["serial"] = slot.serial
	view["trade_capacity"] = slot.town.trade_capacity()
	view["trade_base"] = P16R.P15.trade_capacity(slot.town.fixture_inputs, slot.town.buildings)
	return view


## The forecast month's geography block ({} without a forecast).
func get_geography_forecast() -> Dictionary:
	var forecast := get_forecast()
	if forecast == null or not forecast.is_ok():
		return {}
	return (forecast.get_record()["geography"] as Dictionary).duplicate(true)


## The sealed geography block of the last month ({} before the first Seal).
func get_last_geography() -> Dictionary:
	var outcome := get_last_outcome()
	if outcome.is_empty() or not (outcome["record"] as Dictionary).has("geography"):
		return {}
	return (outcome["record"]["geography"] as Dictionary).duplicate(true)


# --- P15 views with the region ------------------------------------------------------------

## P14's market view; without a forecast the quotes are the regional ones.
func get_market_view() -> Dictionary:
	var view := super.get_market_view()
	var slot := _p16()
	if slot == null or view.is_empty() or view.get("forecast", false):
		return view
	var quotes: Dictionary = P16MonthScript.quotes_for(slot)
	quotes[P16R.PLANKS] = P16MonthScript.plank_quote_for(slot)
	view["quotes"] = quotes
	view["capacity"] = slot.town.trade_capacity()
	return view


func get_buildings() -> Dictionary:
	var view := super.get_buildings()
	var baseline: Variant = get_baseline()
	if view.is_empty() or baseline == null:
		return view
	view["trade_capacity"] = baseline.trade_capacity()
	return view


func get_last_summary() -> Dictionary:
	var outcome := get_last_outcome()
	var baseline: Variant = get_baseline()
	if outcome.is_empty() or baseline == null:
		return {}
	var summary := P16R.summarize(outcome["record"], baseline.fixture_inputs)
	summary["month"] = outcome["from_month"]
	return summary


func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _p16()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var frozen := P16MonthScript.freeze(slot, values)
	var forecast: Variant = P16MonthScript.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	return {
		"effects": P12Tax.effects(forecast.get_record(), slot.policy, slot.town.fixture_inputs, slot.crisis_modifiers()), "policy": policy,
		"politics": P15PoliticsRules.project_politics(slot.political, forecast.get_record(), policy) if not policy.is_empty() else {},
	}


## The planned month's modifiers with the regional crisis severity.
func get_policy_modifiers() -> Dictionary:
	var slot := _p16()
	return P16MonthScript.regional_modifiers_for(slot, get_planned_policies()) if slot != null else {}


func get_world_pressure() -> Dictionary:
	var slot := _p16()
	return P12CrisisRules.outlook(slot.month_index(), slot.town, P16Slot.allows_new_crises_p16(_p16_key)) if slot != null else {}


func _last_crisis_modifiers() -> Dictionary:
	var base := super._last_crisis_modifiers()
	var slot := _p16()
	return Geo.scale_crisis(slot.region(), base) if slot != null and not base.is_empty() else base


## Exact regional output of job with workers (sick and cover as planned,
## the region's yield and this month's carry); -1 without a plan.
func preview_job_output(job: String, workers: int) -> int:
	var made := super.preview_job_output(job, workers)
	var slot := _p16()
	if made < 0 or slot == null:
		return made
	var resource: String = P16R.P3.JOB_RESOURCES[job]
	var yielded := Geo.produce(made, Geo.production_pct(slot.region(), resource), int(slot.town.geo_carry().get(resource, 0)))
	return yielded[0] if not yielded.is_empty() else -1
