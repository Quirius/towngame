class_name P12MonthController
extends "res://app/p11_month_controller.gd"
## One P12 slot: the P11 controller API (calendar, climate, politics, crises,
## policies, score, Chronicle, runs, records, Legacy profile and purchases)
## over a P12 slot, plus the P12 views: storage and overflow, cover for the
## sick, taxes and burden, tiered costs and the milestone score.
##
## Slots live in user://towngame/p12/<normal|harvest>; the P12 Normal records
## and the real P12 profile in user://towngame/p12/records and
## user://towngame/p12/profile. The P1-P4 directories and the P5-P11 roots
## are refused before any storage access; nothing is migrated, imported, read
## or written there, so no earlier save (and no old-rule run) can change the
## P12 profile, and the P11 profile and balance stay exactly as saved.
##
## Finalization (Normal): an actual overthrow saves the terminal slot first
## (the Seal), then the P12 record, then the award in the P12 profile
## (floor(final score / 100) LP, once per run id), exactly as P11. The Sick
## harvest challenge is practice: no record and no LP; it ends by
## completion, failure or an overthrow, and Restart starts it again.
const P12Slot := preload("res://domain/p12_state.gd")
const P12Kind := preload("res://app/p12_run_kind.gd")
const P12Codec := preload("res://persistence/p12_generation_codec.gd")
const P12Book := preload("res://app/p12_record_book.gd")
const P12R := preload("res://domain/p12_rules.gd")
const P12Tax := preload("res://domain/p12_policy.gd")
const P12CrisisRules := preload("res://domain/p12_crises.gd")
const P12ScoreRules := preload("res://domain/p12_score.gd")
const P12MonthScript := preload("res://domain/p12_month.gd")
const P12PlanScript := preload("res://domain/p12_plan.gd")
const P12_ROOT := "user://towngame/p12"

var _p12_key := "normal"


func _init(key: String = "normal", root: String = P12_ROOT, io: StorageIOScript = null) -> void:
	super("normal", P11_ROOT, io)
	_p12_key = key
	_profile_key = str(P12Slot.SLOT_PROFILES.get(key, "invalid"))
	_slot_key = "normal"
	_scenario = key
	_root = root.trim_suffix("/")
	_directory = _root + "/" + key
	_legacy_kind = P12Kind.new(key if P12Slot.P12_SLOTS.has(key) else "normal")
	_kind = _legacy_kind
	_slot_store = StoreScript.new(_directory, io, P12Codec.new(key))
	_legacy_tx = LegacyTransaction.new(_slot_store, _legacy_kind)
	_chronicle_tx = _legacy_tx
	_slot_tx = _legacy_tx
	_tx = _legacy_tx
	_records = P12Book.new(_root + "/" + RECORD_DIRS["normal"], io)
	_profile = Profile.new(_root + "/" + PROFILE_DIRS["normal"], "normal", io)


static func p12_records_directory(root: String = P12_ROOT) -> String:
	return root.trim_suffix("/") + "/" + RECORD_DIRS["normal"]


static func p12_profile_directory(root: String = P12_ROOT) -> String:
	return root.trim_suffix("/") + "/" + PROFILE_DIRS["normal"]


func get_p12_key() -> String:
	return _p12_key


func _p12() -> P12Slot:
	return _legacy_slot() as P12Slot


func _valid_location() -> bool:
	if not P12Slot.P12_SLOTS.has(_p12_key):
		return false
	var overlaps := false
	for other in [DEFAULT_DIRECTORY, P5ControllerScript.ROOT, P6ControllerScript.ROOT, P7_ROOT, P8_ROOT, P9_ROOT, P10_ROOT, P11_ROOT]:
		var taken := _normalized(other)
		for mine in [_normalized(_directory), _normalized(_root)]:
			if mine == taken or mine.begins_with(taken + "/") or taken.begins_with(mine + "/"):
				overlaps = true
	return not overlaps and is_allowed_directory(_directory) and _directory.begins_with("user://") and _directory == _directory.simplify_path()


func _load_books() -> bool:
	if _p12_key != "normal":
		_book_errors.clear()
		_books_ok = true
		return true
	return super._load_books()


func open() -> bool:
	_opened = true
	_inspected = null
	_final_state = "none"
	_final_errors.clear()
	_record_state = "none"
	_record_errors.clear()
	if not _valid_location():
		_tx.fail_closed("Invalid settlement or save directory.")
		return false
	if not _load_books():
		_tx.fail_closed(_book_errors[0])
		return false
	_kind.first_serial = _records.next_serial() if _p12_key == "normal" else 1
	_legacy_kind.talents = _profile.ranks() if _p12_key == "normal" else Legacy.empty_ranks()
	var opened := _tx.open()
	if opened:
		_sync_record()
	return opened


func is_practice() -> bool:
	return _p12_key != "normal"


func _finalize(slot: LegacySlot) -> void:
	_final_errors.clear()
	_record_errors.clear()
	if slot == null or not slot.is_finished():
		_final_state = "none"
		_record_state = "none"
		return
	if _p12_key != "normal":
		# Practice: nothing to record or award.
		_final_state = "saved"
		_record_state = "saved"
		return
	var record := P12Book.record_of_p12(slot)
	var appended := _records.append(record)
	if appended != RecordBook.Append.ADDED and appended != RecordBook.Append.ALREADY:
		_final_state = "pending"
		_record_state = "pending"
		_record_errors = _records.get_errors()
		_final_errors = _records.get_errors()
		return
	_record_state = "saved"
	var claimed := _profile.claim(record)
	if claimed == Profile.Result.ADDED or claimed == Profile.Result.ALREADY:
		_final_state = "saved"
		_books_ok = true
	else:
		_final_state = "pending"
		_final_errors = _profile.get_errors()


func get_award() -> Dictionary:
	return super.get_award() if _p12_key == "normal" else {}


func get_award_preview() -> int:
	return super.get_award_preview() if _p12_key == "normal" else -1


func get_records() -> Array:
	return _records.get_records() if _p12_key == "normal" else []


func get_best_record() -> Dictionary:
	return _records.best() if _p12_key == "normal" else {}


func purchase_blocker(talent: String) -> String:
	if _p12_key != "normal":
		return "Talents are bought on the Legacy screen of your P12 Normal settlement."
	return super.purchase_blocker(talent)


func start_new_run(expected_token: int, abandon: bool = false) -> bool:
	var slot := _legacy_slot()
	if not _opened or slot == null or get_phase() != Phase.READY or is_busy():
		return false
	if slot.is_finished():
		_sync_record()
		if _final_state != "saved":
			var reasons: Array[String] = ["This run's record and Legacy Points are not saved yet; retry before starting the next settlement."]
			reasons.append_array(_final_errors)
			_chronicle_tx.refuse(reasons)
			return false
	elif not abandon:
		var reasons: Array[String] = ["An active run can only be left by confirming that it is abandoned."]
		_chronicle_tx.refuse(reasons)
		return false
	if not _load_books():
		_chronicle_tx.refuse(_book_errors)
		return false
	_legacy_kind.talents = _profile.ranks() if _p12_key == "normal" else Legacy.empty_ranks()
	var started := _chronicle_tx.begin_run(expected_token)
	if started:
		_final_state = "none"
		_record_state = "none"
		_final_errors.clear()
		_record_errors.clear()
	return started


## The challenge restarts freely (practice); Normal never through this.
func restart_challenge(expected_token: int) -> bool:
	if _p12_key == "normal" or expected_token != get_seal_token():
		return false
	return start_new_run(expected_token, true)


# --- Planning with cover (P12) ----------------------------------------------------------

func _plan_values() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	return plan.get_values() if plan != null else {}


## A job's workers; its cover request never exceeds them.
func set_assignment(job: String, workers: int) -> bool:
	var values := _plan_values()
	var edits := {P12R.ASSIGN_PREFIX + job: workers}
	var cover_key := P12R.COVER_PREFIX + job
	if values.has(cover_key) and int(values[cover_key]) > workers:
		edits[cover_key] = maxi(0, workers)
	return apply_edits(edits)


func set_assignments(workers_by_job: Dictionary) -> bool:
	var values := _plan_values()
	var edits := {}
	for job in workers_by_job:
		var workers: int = workers_by_job[job]
		edits[P12R.ASSIGN_PREFIX + str(job)] = workers
		var cover_key := P12R.COVER_PREFIX + str(job)
		if values.has(cover_key) and int(values[cover_key]) > workers:
			edits[cover_key] = maxi(0, workers)
	return apply_edits(edits)


func set_project_workers(project_id: String, workers: int) -> bool:
	var values := _plan_values()
	var edits := {project_id + "_workers": workers}
	if values.has(project_id + "_cover") and int(values[project_id + "_cover"]) > workers:
		edits[project_id + "_cover"] = maxi(0, workers)
	return apply_edits(edits)


func set_commission_workers(workers: int) -> bool:
	var values := _plan_values()
	var edits := {P12R.COMMISSION_PREFIX + "workers": workers}
	if values.has(P12R.COMMISSION_PREFIX + "cover") and int(values[P12R.COMMISSION_PREFIX + "cover"]) > workers:
		edits[P12R.COMMISSION_PREFIX + "cover"] = maxi(0, workers)
	return apply_edits(edits)


func cancel_commission() -> bool:
	var plan: Variant = _tx.begin_plan_command()
	if plan == null:
		return false
	var errors: Array[String] = []
	if not plan.has_pending_commission():
		errors.append("plan: no new project is planned this month")
		_tx.add_errors(errors)
		return false
	var ok: bool = plan.apply_edits({
		P12R.COMMISSION_PREFIX + "kind": P12R.NO_KIND, P12R.COMMISSION_PREFIX + "workers": 0,
		P12R.COMMISSION_PREFIX + "priority": "normal", P12R.COMMISSION_PREFIX + "reserve": false,
		P12R.COMMISSION_PREFIX + "cover": 0,
	}, errors)
	_tx.add_errors(errors)
	return ok


func cancel_project(project_id: String) -> bool:
	return apply_edits({project_id + "_cancel": true, project_id + "_workers": 0, project_id + "_reserve": false, project_id + "_cover": 0})


## Requests temporary cover for the sick of one role this month (a job, a
## committed project id or "commission"); applied from the healthy free
## adults in the fixed role order, never above the role's sick workers.
func set_cover(role: String, workers: int) -> bool:
	return apply_edits({P12PlanScript.cover_id(role): workers})


## Requests cover for every sick worker of every role (the forecast shows how
## many healthy free adults can actually cover them).
func cover_all_sick() -> bool:
	var plan: Variant = _tx.peek_plan()
	var forecast := get_forecast()
	if plan == null or forecast == null or not forecast.is_ok():
		return false
	var edits := {}
	for role in forecast.get_record()["cover"]["roles"]:
		edits[P12PlanScript.cover_id(role["id"])] = int(role["absent"])
	return apply_edits(edits) if not edits.is_empty() else false


func clear_cover() -> bool:
	return reset_subpage(P12R.SUBPAGE_COVER)


## Cover of the current plan per role {id, label, planned, sick, requested,
## applied}, the healthy free pool and what is left for homes; {} without a
## forecast.
func get_cover_view() -> Dictionary:
	var forecast := get_forecast()
	var slot := _p12()
	if forecast == null or not forecast.is_ok() or slot == null:
		return {}
	var record: Dictionary = forecast.get_record()
	var cover: Dictionary = record["cover"]
	var roles := []
	for role in cover["roles"]:
		var id: String = role["id"]
		var label := ""
		if P12R.JOB_IDS.has(id):
			label = str(P12R.JOB_LABELS[id])
		elif id == P12R.COMMISSION_STEP:
			label = "New " + str(P12R.KIND_LABELS.get(record["plan"]["commission"]["kind"], "project")).to_lower()
		else:
			var kind := ""
			for p in record["opening"]["projects"]:
				if p["id"] == id:
					kind = p["kind"]
			label = P12R.project_label(kind, id)
		roles.append({"id": id, "label": label, "planned": role["planned"], "sick": role["absent"], "requested": role["requested"],
			"applied": role["applied"]})
	return {"roles": roles, "pool": cover["pool"], "applied": cover["applied"], "requested": cover["requested"], "unused": cover["unused"],
		"sick": record["workforce"]["sick"], "healthy": record["workforce"]["healthy"], "free_for_homes": int(cover["pool"]) - int(cover["applied"]),
		"absent_pct": get_month_modifiers().get("absent_pct", 0)}


# --- P12 views --------------------------------------------------------------------------

## Storage now and after this plan: {r: {stock, capacity, closing, before_cap,
## lost, next}}; capacity only without a forecast.
func get_storage() -> Dictionary:
	var slot := _p12()
	if slot == null:
		return {}
	var town: Variant = slot.town
	var capacity: Dictionary = town.storage_capacity()
	var forecast := get_forecast()
	var view: Dictionary = (forecast.get_summary()["storage"] as Dictionary) if forecast != null and forecast.is_ok() else {}
	var out := {}
	for r in P12R.STORED:
		var entry := {"capacity": capacity[r], "stock": town.stocks[r]}
		if view.has(r):
			entry.merge(view[r])
		out[r] = entry
	return out


## Taxes of this plan: {stance, income, working, resting, sick, work_rate,
## idle_rate, normal (Coin at Normal from the same work), burden, erosion}.
func get_tax_view() -> Dictionary:
	var forecast := get_forecast()
	var planned := get_planned_policies()
	if forecast == null or not forecast.is_ok() or planned.is_empty():
		return {}
	var record: Dictionary = forecast.get_record()
	var tax: Dictionary = (record["tax"] as Dictionary).duplicate()
	var stance: String = planned["taxation"]
	tax["stance"] = stance
	tax["normal"] = P12Tax.tax_at(record, "normal")
	tax["burden"] = P12Tax.TAX_BURDEN[stance]
	tax["erosion"] = P12Tax.LEGITIMACY_EROSION[stance]
	return tax


## Score of the run: {total, survived, supplied (fully supplied survived
## months), claimed, next {pop, work}, max, year_points (the next survival
## reward), months_to_next_year (fully supplied months still needed), lp}.
func get_score_view() -> Dictionary:
	var slot := _p12()
	if slot == null:
		return {}
	var survived: int = slot.score["survived"]
	var supplied: int = slot.score["supplied"]
	var year: int = supplied / 12 + 1
	return {
		"claimed": (slot.score["claimed"] as Array).duplicate(), "lp": Legacy.award_lp(slot.total), "max": P12ScoreRules.max_total(),
		"months_to_next_year": 12 - supplied % 12, "next": P12ScoreRules.next_milestones(slot.score), "supplied": supplied, "survived": survived,
		"total": slot.total, "year_points": P12ScoreRules.YEAR_POINTS[year - 1] if year <= P12ScoreRules.YEAR_POINTS.size() else 0,
		"windows": {"population": (slot.score["population_window"] as Array).duplicate(), "worked": (slot.score["worked_window"] as Array).duplicate()},
	}


## What the current plan would score if its Seal survives (P12Score.estimate);
## {} without a forecast or at an end.
func get_score_estimate() -> Dictionary:
	var forecast := get_forecast()
	var slot := _p12()
	if forecast == null or not forecast.is_ok() or slot == null or is_terminal():
		return {}
	return P12ScoreRules.estimate(slot.score, forecast.get_record())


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
			views[res["id"]] = P12R.project_view(res, baseline.fixture_inputs)
	for p in baseline.projects:
		var pid: String = p["id"]
		var spec: Dictionary = baseline.fixture_inputs["project_kinds"][p["kind"]]
		out.append({
			"id": pid, "label": P12R.project_label(p["kind"], pid), "kind": p["kind"], "job": spec["job"],
			"commissioned_month": p["commissioned_month"], "progress": p["progress"], "work_units": p["work_units"],
			"remaining_units": int(p["work_units"]) - int(p["progress"]), "max_workers": spec["max_workers"], "tier": p["tier"],
			"unit_cost": (spec["unit_cost"] as Dictionary).duplicate(), "storage": P12R.is_storage(p["kind"]),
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
	var baseline := get_baseline()
	if baseline == null:
		return {}
	return {
		"buildings": baseline.buildings.duplicate(), "capacity": P12R.job_capacity(baseline.fixture_inputs, baseline.buildings),
		"base_capacity": (baseline.fixture_inputs["job_capacity"] as Dictionary).duplicate(),
		"storage": P12R.storage_capacity(baseline.fixture_inputs, baseline.buildings),
	}


func get_last_summary() -> Dictionary:
	var outcome := get_last_outcome()
	var baseline := get_baseline()
	if outcome.is_empty() or baseline == null:
		return {}
	var summary := P12R.summarize(outcome["record"], baseline.fixture_inputs)
	summary["month"] = outcome["from_month"]
	return summary


# --- Crises, policies and politics with the P12 rules ------------------------------------

func get_crisis_views() -> Array:
	var slot := _p12()
	return P12CrisisRules.views(slot.crises, slot.month_index()) if slot != null else []


func get_world_pressure() -> Dictionary:
	var slot := _p12()
	return P12CrisisRules.outlook(slot.month_index(), slot.town, P12Slot.allows_new_crises(_p12_key)) if slot != null else {}


func get_month_modifiers() -> Dictionary:
	var slot := _p12()
	return slot.crisis_modifiers() if slot != null else {}


func get_crisis_effects() -> Dictionary:
	var forecast := get_forecast()
	var slot := _p12()
	if forecast == null or not forecast.is_ok() or slot == null:
		return {}
	return P12CrisisRules.effects(forecast.get_record(), slot.crisis_modifiers(), slot.town.fixture_inputs)


func _last_crisis_modifiers() -> Dictionary:
	var slot := _p12()
	var climate := get_last_climate()
	if slot == null or climate.is_empty() or slot.crisis.is_empty():
		return {}
	return P12CrisisRules.modifiers(Climate.modifiers(climate), slot.crisis["active"])


func get_last_crisis_effects() -> Dictionary:
	var slot := _p12()
	var outcome := get_last_outcome()
	var modifiers := _last_crisis_modifiers()
	if slot == null or outcome.is_empty() or modifiers.is_empty():
		return {}
	return P12CrisisRules.effects(outcome["record"], modifiers, slot.town.fixture_inputs)


func get_last_crisis_views() -> Array:
	var slot := _p12()
	if slot == null or slot.crisis.is_empty():
		return []
	return P12CrisisRules.views(slot.crisis["active"], slot.crisis["index"])


## Exact output of job with workers (sick and cover as planned); -1 without a plan.
func preview_job_output(job: String, workers: int) -> int:
	var plan: Variant = _tx.peek_plan()
	var slot := _p12()
	if plan == null or slot == null:
		return -1
	var modifiers := get_policy_modifiers()
	if modifiers.is_empty():
		return -1
	var values: Dictionary = plan.get_values()
	values[P12R.ASSIGN_PREFIX + job] = workers
	values[P12R.COVER_PREFIX + job] = mini(int(values[P12R.COVER_PREFIX + job]), workers)
	var structured := P12R.plan_from_choices(values, plan.get_project_ids())
	var opening: Dictionary = slot.town.to_opening()
	var adults: int = slot.town.population[P12R.WORKING_GROUP]
	var shares := RulesScript.absent_shares(opening, structured, RulesScript.absent_count(adults, modifiers["absent_pct"]))
	if shares.is_empty():
		return -1
	var assigned := 0
	for j in P12R.JOB_IDS:
		assigned += int(structured["assignments"][j])
	for p in structured["projects"]:
		assigned += int(p["workers"])
	if structured["commission"]["kind"] != P12R.NO_KIND:
		assigned += int(structured["commission"]["workers"])
	var cover := P12R.allocate_cover(structured, shares, adults - assigned)
	var working: int = workers - int(shares[job]) + int(cover["by_role"][job])
	var made := RulesScript.job_output(job, maxi(0, working), slot.town.fixture_inputs, modifiers)
	return made[0] if not made.is_empty() else -1


func get_policy_views() -> Array:
	var slot := _p12()
	var planned := get_planned_policies()
	if slot == null:
		return []
	if planned.is_empty():
		planned = slot.policy
	var out := []
	for family in Policy.FAMILIES:
		out.append(P12Tax.family_view(family, slot.policy, planned, slot.eligible, slot.month_index()))
	return out


func get_policy_effects() -> Dictionary:
	var forecast := get_forecast()
	var slot := _p12()
	if forecast == null or not forecast.is_ok() or slot == null:
		return {}
	return P12Tax.effects(forecast.get_record(), get_planned_policies(), slot.town.fixture_inputs, slot.crisis_modifiers())


func get_political_forecast() -> Dictionary:
	if is_terminal():
		return {}
	var forecast := get_forecast()
	var policy := get_policy_forecast()
	var slot := _p12()
	if forecast == null or not forecast.is_ok() or policy.is_empty() or slot == null:
		return {}
	return P12Tax.project_politics(slot.political, forecast.get_record(), policy)


func get_political_breakdown() -> Dictionary:
	var forecast := get_forecast()
	var policy := get_policy_forecast()
	var slot := _p12()
	if forecast == null or not forecast.is_ok() or policy.is_empty() or slot == null:
		return {}
	return P12Tax.breakdown(slot.political, forecast.get_record(), policy)


func get_committed_comparison() -> Dictionary:
	var plan: Variant = _tx.peek_plan()
	var slot := _p12()
	if plan == null or slot == null or is_terminal():
		return {}
	var values: Dictionary = plan.get_values()
	for family in Policy.FAMILIES:
		values[Policy.choice_id(family)] = slot.policy[family]
	var frozen := P12MonthScript.freeze(slot, values)
	var forecast: Variant = P12MonthScript.project(slot, frozen)
	if forecast == null or not forecast.is_ok():
		return {}
	var policy := PolicyKind.project_policy(slot, slot.policy)
	return {
		"effects": P12Tax.effects(forecast.get_record(), slot.policy, slot.town.fixture_inputs, slot.crisis_modifiers()), "policy": policy,
		"politics": P12Tax.project_politics(slot.political, forecast.get_record(), policy) if not policy.is_empty() else {},
	}


func get_policy_modifiers() -> Dictionary:
	var slot := _p12()
	return P12MonthScript.modifiers_for(slot, get_planned_policies()) if slot != null else {}


func get_last_policy_effects() -> Dictionary:
	var slot := _p12()
	var outcome := get_last_outcome()
	var modifiers := _last_crisis_modifiers()
	if slot == null or outcome.is_empty() or modifiers.is_empty() or slot.policy_record.is_empty():
		return {}
	return P12Tax.effects(outcome["record"], slot.policy_record["plan"], slot.town.fixture_inputs, modifiers)


func get_last_political_breakdown() -> Dictionary:
	var slot := _p12()
	var outcome := get_last_outcome()
	if slot == null or outcome.is_empty() or slot.policy_record.is_empty() or slot.politics.is_empty():
		return {}
	var before := {"legitimacy": slot.politics["legitimacy_before"], "unrest": slot.politics["unrest_before"]}
	return P12Tax.breakdown(before, outcome["record"], slot.policy_record)
