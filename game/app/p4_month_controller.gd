class_name P4MonthController
extends RefCounted
## Application controller of a P4 construction-project run (core API for the
## later UI stage; no UI in this packet).
##
## Typed P4 facade over the same RunTransaction as P1-P3
## (app/run_transaction.gd) with the P4 rules (app/p4_run_kind.gd) and the P4
## codec: identical phases, validated generations, recovery without reroll,
## immutable baseline, plan/forecast separation, stale-token and busy guards
## and seal-once. A month's forecast and its Seal run the same simulation.
##
## Storage isolation: a P4 run lives only in its own directory (default
## user://towngame/p4_active_run). The P1, P2 and P3 directories (and anything
## inside or above them) are refused before any storage access, so P4
## startup never lists, reads or writes older saves; there is no migration.
## A malformed P4 save is never silently replaced: recovery falls back only to
## an older validated P4 generation, otherwise the run fails closed.
##
## Plan policy: job assignments and committed project workers/priorities
## persist; the pending commission, cancellations and overrides are per month.
## Every command is all-or-nothing and returns false with reasons in
## get_errors() when rejected (the plan is then unchanged).

const StateScript := preload("res://domain/p4_month_state.gd")
const PlanScript := preload("res://domain/p4_plan.gd")
const ForecastScript := preload("res://domain/p4_forecast.gd")
const RulesScript := preload("res://domain/p4_rules.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const CodecScript := preload("res://persistence/p4_generation_codec.gd")
const RunTransactionScript := preload("res://app/run_transaction.gd")
const RunKindScript := preload("res://app/p4_run_kind.gd")
const P2ControllerScript := preload("res://app/p2_month_controller.gd")
const P3ControllerScript := preload("res://app/p3_month_controller.gd")

const DEFAULT_DIRECTORY := "user://towngame/p4_active_run"

## Same values as RunTransaction.Phase.
enum Phase { CLOSED, READY, SAVE_FAILED, RECONCILE_REQUIRED, FAILED_CLOSED }

## Plain seal status per phase for views.
const SEAL_STATUS := {
	Phase.CLOSED: "not_open", Phase.READY: "ready", Phase.SAVE_FAILED: "save_failed",
	Phase.RECONCILE_REQUIRED: "check_required", Phase.FAILED_CLOSED: "unavailable",
}

var _directory: String
var _tx: RunTransactionScript


## directory and io are injectable for tests.
func _init(directory: String = DEFAULT_DIRECTORY, io: StorageIOScript = null) -> void:
	_directory = directory.trim_suffix("/")
	_tx = RunTransactionScript.new(StoreScript.new(_directory, io, CodecScript.new()), RunKindScript.new())


## False for the P1, P2 or P3 save directory, anything inside one or any
## parent of one (compared case-insensitively after path simplification).
static func is_allowed_directory(directory: String) -> bool:
	var dir := _normalized(directory)
	if dir.is_empty() or dir.ends_with(":/") or dir.ends_with("://"):
		return false
	for other in [StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY, P3ControllerScript.DEFAULT_DIRECTORY]:
		var taken := _normalized(other)
		if dir == taken or dir.begins_with(taken + "/") or taken.begins_with(dir + "/"):
			return false
	return true


static func _normalized(directory: String) -> String:
	return directory.simplify_path().trim_suffix("/").to_lower()


func get_directory() -> String:
	return _directory


# --- Lifecycle ----------------------------------------------------------------

## Cold start / reopen of the P4 run (see RunTransaction.open()).
func open() -> bool:
	if not is_allowed_directory(_directory):
		_tx.fail_closed("P4 run refuses directory %s: it overlaps the P1, P2 or P3 save location" % _directory)
		return false
	return _tx.open()


func get_phase() -> int:
	return _tx.get_phase()


func is_busy() -> bool:
	return _tx.is_busy()


func get_errors() -> Array[String]:
	return _tx.get_errors()


func get_diagnostics() -> Array[String]:
	return _tx.get_diagnostics()


## Copy of the committed baseline; null before a successful open.
func get_baseline() -> StateScript:
	return _tx.get_baseline()


## Outcome (with the month record) that produced the committed baseline;
## empty for month 1.
func get_last_outcome() -> Dictionary:
	return _tx.get_last_outcome()


func get_seal_token() -> int:
	return _tx.get_seal_token()


func can_seal() -> bool:
	return _tx.can_seal()


# --- Planning: generic --------------------------------------------------------

## Atomic multi-edit of choice ids (get_choice_ids()).
func apply_edits(edits: Dictionary) -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	var errors: Array[String] = []
	var ok := plan.apply_edits(edits, errors)
	_tx.add_errors(errors)
	return ok


func undo() -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	return plan.undo()


## Subpages: "commission", "projects", "protection", "workforce".
func reset_subpage(subpage: String) -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	var errors: Array[String] = []
	var ok := plan.reset_subpage(subpage, errors)
	_tx.add_errors(errors)
	return ok


func reset_all() -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	plan.reset_all()
	return true


## Sorted choice ids of the current month; empty when no plan is open.
func get_choice_ids() -> Array[String]:
	var plan: PlanScript = _tx.peek_plan()
	var empty: Array[String] = []
	return plan.get_choice_ids() if plan != null else empty


func get_plan_values() -> Dictionary:
	var plan: PlanScript = _tx.peek_plan()
	return plan.get_values() if plan != null else {}


func pending_changes() -> Array[Dictionary]:
	var plan: PlanScript = _tx.peek_plan()
	var empty: Array[Dictionary] = []
	return plan.pending_changes() if plan != null else empty


func has_override() -> bool:
	var plan: PlanScript = _tx.peek_plan()
	return plan != null and plan.has_override()


func can_undo() -> bool:
	var plan: PlanScript = _tx.peek_plan()
	return plan != null and plan.can_undo()


# --- Planning: workforce ------------------------------------------------------

## Sets the workers of one job (rejected beyond its capacity or the adults
## not already planned elsewhere).
func set_assignment(job: String, workers: int) -> bool:
	return apply_edits({RulesScript.ASSIGN_PREFIX + job: workers})


## Sets several jobs as one transaction ({job: workers}).
func set_assignments(workers_by_job: Dictionary) -> bool:
	var edits := {}
	for job in workers_by_job:
		edits[RulesScript.ASSIGN_PREFIX + str(job)] = workers_by_job[job]
	return apply_edits(edits)


# --- Planning: commission (the month's action point) --------------------------

## Plans commissioning a new project of kind (one per month: it reserves the
## month's action point). Rejected when a commission is already planned, when
## the opening stock lacks the whole upfront bundle, or when the workers do
## not fit. Nothing is paid until a Seal funds it.
func commission_project(kind: String, workers: int = 0, priority: String = "normal") -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	var errors: Array[String] = []
	if plan.has_pending_commission():
		errors.append("plan: no action point left this month: %s is already planned (cancel it first)" % plan.get_pending_commission()["label"])
		_tx.add_errors(errors)
		return false
	var ok := plan.apply_edits({
		RulesScript.COMMISSION_PREFIX + "kind": kind, RulesScript.COMMISSION_PREFIX + "workers": workers,
		RulesScript.COMMISSION_PREFIX + "priority": priority,
	}, errors)
	_tx.add_errors(errors)
	return ok


## Cancels the pending proposal and returns the action point (also clears its
## workers, priority and override).
func cancel_commission() -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	var errors: Array[String] = []
	if not plan.has_pending_commission():
		errors.append("plan: no new project is planned this month")
		_tx.add_errors(errors)
		return false
	var ok := plan.apply_edits({
		RulesScript.COMMISSION_PREFIX + "kind": RulesScript.NO_KIND, RulesScript.COMMISSION_PREFIX + "workers": 0,
		RulesScript.COMMISSION_PREFIX + "priority": "normal", RulesScript.COMMISSION_PREFIX + "reserve": false,
	}, errors)
	_tx.add_errors(errors)
	return ok


func set_commission_workers(workers: int) -> bool:
	return apply_edits({RulesScript.COMMISSION_PREFIX + "workers": workers})


func set_commission_priority(priority: String) -> bool:
	return apply_edits({RulesScript.COMMISSION_PREFIX + "priority": priority})


## Deliberate per-month override: the new project's materials come before
## household protection (may create visible household hardship).
func set_commission_override(reserved: bool) -> bool:
	return apply_edits({RulesScript.COMMISSION_PREFIX + "reserve": reserved})


# --- Planning: committed projects (free actions) ------------------------------

func set_project_workers(project_id: String, workers: int) -> bool:
	return apply_edits({project_id + "_workers": workers})


## Pauses a project by assigning zero workers; progress is kept indefinitely.
func pause_project(project_id: String) -> bool:
	return set_project_workers(project_id, 0)


## Persistent material priority ("high", "normal", "low").
func set_project_priority(project_id: String, priority: String) -> bool:
	return apply_edits({project_id + "_priority": priority})


## Deliberate per-month override: this project's materials come before
## household protection (may create visible household hardship).
func set_project_override(project_id: String, reserved: bool) -> bool:
	return apply_edits({project_id + "_reserve": reserved})


## Plans cancelling a committed project: at Seal it is removed, its progress
## is discarded and spent materials stay spent. Its workers are freed in this
## plan at once (they may be reassigned this month). Reversible until Seal
## with restore_project() or undo().
func cancel_project(project_id: String) -> bool:
	return apply_edits({project_id + "_cancel": true, project_id + "_workers": 0, project_id + "_reserve": false})


## Withdraws a planned cancellation. The project stays paused (0 workers)
## until workers are assigned again; undo() restores the previous workers.
func restore_project(project_id: String) -> bool:
	return apply_edits({project_id + "_cancel": false})


## Clears every per-month override (projects and the new project).
func restore_default_protection() -> bool:
	return reset_subpage(RulesScript.SUBPAGE_PROTECTION)


# --- Queries for views --------------------------------------------------------

## The month's action point as planned: {per_month, reserved, available} plus
## "spent_at_seal" (1 when the current plan's Seal would fund the commission,
## per the exact forecast). Empty when no plan is open.
func get_action_points() -> Dictionary:
	var plan: PlanScript = _tx.peek_plan()
	if plan == null:
		return {}
	var points := plan.get_action_points()
	var forecast := get_forecast()
	points["spent_at_seal"] = forecast.get_action_points()["spent"] if forecast != null and forecast.is_ok() else 0
	return points


## Project catalogue with availability this month (P4Plan.commission_options():
## costs, work units, max workers, capacity bonus, eligible, reasons,
## pending). Empty when no plan is open.
func get_commission_options() -> Array[Dictionary]:
	var plan: PlanScript = _tx.peek_plan()
	var empty: Array[Dictionary] = []
	return plan.commission_options() if plan != null else empty


## The planned (not yet sealed) commission, or {} (P4Plan.get_pending_commission()).
func get_pending_commission() -> Dictionary:
	var plan: PlanScript = _tx.peek_plan()
	return plan.get_pending_commission() if plan != null else {}


## Shared workforce of the current plan: {adults, capacity, jobs, projects
## {id: workers}, commission_workers, assigned_total, unassigned}.
func get_workforce_plan() -> Dictionary:
	var plan: PlanScript = _tx.peek_plan()
	if plan == null:
		return {}
	var values := plan.get_values()
	var jobs := {}
	for job in RulesScript.JOB_IDS:
		jobs[job] = values[RulesScript.ASSIGN_PREFIX + job]
	var projects := {}
	for pid in plan.get_project_ids():
		projects[pid] = values[pid + "_workers"]
	return {
		"adults": plan.get_workforce(), "capacity": plan.get_job_capacity(), "jobs": jobs, "projects": projects,
		"commission_workers": values[RulesScript.COMMISSION_PREFIX + "workers"] if plan.has_pending_commission() else 0,
		"assigned_total": plan.get_assigned_total(), "unassigned": plan.get_unassigned(),
	}


## Committed projects with their planned settings and forecast, in id order:
## {id, label, kind, job, commissioned_month, progress, work_units,
## remaining_units, max_workers, unit_cost, committed {workers, priority},
## planned {workers, priority, reserve, cancel, paused}, forecast
## (P4Rules.project_view of this month, {} when the forecast fails)}.
func get_projects() -> Array[Dictionary]:
	var out: Array[Dictionary] = []
	var plan: PlanScript = _tx.peek_plan()
	if plan == null:
		return out
	var baseline := plan.get_baseline()
	var values := plan.get_values()
	var forecast := get_forecast()
	var views := {}
	if forecast != null and forecast.is_ok():
		for res in forecast.get_project_results():
			views[res["id"]] = RulesScript.project_view(res, baseline.fixture_inputs)
	for p in baseline.projects:
		var pid: String = p["id"]
		var spec: Dictionary = baseline.fixture_inputs["project_kinds"][p["kind"]]
		out.append({
			"id": pid, "label": RulesScript.project_label(p["kind"], pid), "kind": p["kind"], "job": spec["job"],
			"commissioned_month": p["commissioned_month"], "progress": p["progress"], "work_units": spec["work_units"],
			"remaining_units": spec["work_units"] - p["progress"], "max_workers": spec["max_workers"],
			"unit_cost": (spec["unit_cost"] as Dictionary).duplicate(),
			"committed": {"workers": p["workers"], "priority": p["priority"]},
			"planned": {
				"workers": values[pid + "_workers"], "priority": values[pid + "_priority"],
				"reserve": values[pid + "_reserve"], "cancel": values[pid + "_cancel"],
				"paused": values[pid + "_workers"] == 0 and not values[pid + "_cancel"],
			},
			"forecast": views.get(pid, {}),
		})
	return out


## Completed buildings and the job capacity they give this month:
## {buildings, capacity, base_capacity}. Empty before open.
func get_buildings() -> Dictionary:
	var baseline := get_baseline()
	if baseline == null:
		return {}
	return {
		"buildings": baseline.buildings.duplicate(),
		"capacity": RulesScript.effective_capacity(baseline.fixture_inputs, baseline.buildings),
		"base_capacity": (baseline.fixture_inputs["job_capacity"] as Dictionary).duplicate(),
	}


## Exact forecast of the current plan (same simulation as Seal); null when no
## plan is open.
func get_forecast() -> ForecastScript:
	return _tx.get_forecast()


## Compact view model for the UI stage: the forecast summary
## (P4Forecast.get_summary(): planned outcome incl. projects, commission,
## action points, buildings, capacity, warnings, events) plus "seal"
## {status, can_seal, token}, "forecast_errors", "pending_commission" and
## "unassigned". Status is one of SEAL_STATUS. Without an open plan only
## "seal" and "forecast_errors" are present.
func get_overview() -> Dictionary:
	var overview := {}
	var forecast := get_forecast()
	var forecast_errors: Array[String] = []
	if forecast != null:
		if forecast.is_ok():
			overview = forecast.get_summary()
		else:
			forecast_errors = forecast.get_errors()
	var plan: PlanScript = _tx.peek_plan()
	if plan != null:
		overview["pending_commission"] = plan.get_pending_commission()
		overview["unassigned"] = plan.get_unassigned()
	overview["forecast_errors"] = forecast_errors
	overview["seal"] = {"status": SEAL_STATUS[get_phase()], "can_seal": can_seal(), "token": get_seal_token()}
	return overview


## Compact view model of the last sealed month (P4Rules.summarize); empty for
## month 1 or before open.
func get_last_summary() -> Dictionary:
	var outcome := get_last_outcome()
	var baseline := get_baseline()
	if outcome.is_empty() or baseline == null:
		return {}
	var summary := RulesScript.summarize(outcome["record"], baseline.fixture_inputs)
	summary["month"] = outcome["from_month"]
	return summary


# --- Commit -------------------------------------------------------------------

func seal(expected_token: int) -> bool:
	return _tx.seal(expected_token)


func retry_save() -> bool:
	return _tx.retry_save()


func discard_failed_save() -> bool:
	return _tx.discard_failed_save()


func reconcile() -> bool:
	return _tx.reconcile()
