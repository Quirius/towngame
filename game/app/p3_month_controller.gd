class_name P3MonthController
extends RefCounted
## Application controller of a P3 workforce/production/population run.
##
## Typed P3 facade over the same RunTransaction as P1/P2
## (app/run_transaction.gd) with the P3 rules (app/p3_run_kind.gd) and the P3
## codec: identical phases, validated generations, recovery without reroll,
## immutable baseline, plan/forecast separation, stale-token and busy guards
## and seal-once.
##
## Storage isolation: a P3 run lives only in its own directory (default
## user://towngame/p3_active_run). The P1 directory user://towngame/active_run
## and the P2 directory user://towngame/p2_active_run (and anything inside or
## above either) are refused before any storage access, so P3 startup never
## lists, reads or writes P1/P2 files; there is no migration. A malformed P3
## save is never silently replaced: recovery falls back only to an older
## validated P3 generation, otherwise the run fails closed.
##
## Plan policy: job assignments (subpage "workforce") and claim settings
## (subpage "claims") persist like P1 plan values; the deliberate override
## (subpage "protection") is per month and never inherited.

const StateScript := preload("res://domain/p3_month_state.gd")
const PlanScript := preload("res://domain/p3_plan.gd")
const ForecastScript := preload("res://domain/p3_forecast.gd")
const RulesScript := preload("res://domain/p3_rules.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const CodecScript := preload("res://persistence/p3_generation_codec.gd")
const RunTransactionScript := preload("res://app/run_transaction.gd")
const RunKindScript := preload("res://app/p3_run_kind.gd")
const P2ControllerScript := preload("res://app/p2_month_controller.gd")

const DEFAULT_DIRECTORY := "user://towngame/p3_active_run"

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


## False for the P1 or P2 save directory, anything inside either or any
## parent of either (compared case-insensitively after path simplification).
static func is_allowed_directory(directory: String) -> bool:
	var dir := _normalized(directory)
	if dir.is_empty() or dir.ends_with(":/") or dir.ends_with("://"):
		return false
	for other in [StoreScript.DEFAULT_DIRECTORY, P2ControllerScript.DEFAULT_DIRECTORY]:
		var taken := _normalized(other)
		if dir == taken or dir.begins_with(taken + "/") or taken.begins_with(dir + "/"):
			return false
	return true


static func _normalized(directory: String) -> String:
	return directory.simplify_path().trim_suffix("/").to_lower()


func get_directory() -> String:
	return _directory


# --- Lifecycle ----------------------------------------------------------------

## Cold start / reopen of the P3 run (see RunTransaction.open()).
func open() -> bool:
	if not is_allowed_directory(_directory):
		_tx.fail_closed("P3 run refuses directory %s: it overlaps the P1 or P2 save location" % _directory)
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


# --- Planning -----------------------------------------------------------------

## Atomic multi-edit of choice ids (P3Rules.choice_ids()).
func apply_edits(edits: Dictionary) -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	var errors: Array[String] = []
	var ok := plan.apply_edits(edits, errors)
	_tx.add_errors(errors)
	return ok


## Sets the workers of one job (rejected beyond its capacity or the adults
## available).
func set_assignment(job: String, workers: int) -> bool:
	return apply_edits({RulesScript.ASSIGN_PREFIX + job: workers})


## Sets several jobs as one transaction ({job: workers}), e.g. to move
## workers between jobs.
func set_assignments(workers_by_job: Dictionary) -> bool:
	var edits := {}
	for job in workers_by_job:
		edits[RulesScript.ASSIGN_PREFIX + str(job)] = workers_by_job[job]
	return apply_edits(edits)


func set_claim(claim_id: String, resource: String, amount: int, priority: String) -> bool:
	return apply_edits({claim_id + "_resource": resource, claim_id + "_amount": amount, claim_id + "_priority": priority})


func set_override(claim_id: String, reserved: bool) -> bool:
	return apply_edits({claim_id + "_reserve": reserved})


func restore_default_protection() -> bool:
	return reset_subpage(RulesScript.SUBPAGE_PROTECTION)


func undo() -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	return plan.undo()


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


## Exact forecast of the current plan (same simulation as Seal); null when no
## plan is open.
func get_forecast() -> ForecastScript:
	return _tx.get_forecast()


## Compact view model for the game UI: the forecast summary
## (P3Forecast.get_summary()) plus "seal" {status, can_seal, token} and
## "forecast_errors". Status is one of SEAL_STATUS. Without an open plan only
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
	overview["forecast_errors"] = forecast_errors
	overview["seal"] = {"status": SEAL_STATUS[get_phase()], "can_seal": can_seal(), "token": get_seal_token()}
	return overview


## Compact view model of the last sealed month (P3Rules.summarize); empty for
## month 1 or before open.
func get_last_summary() -> Dictionary:
	var outcome := get_last_outcome()
	if outcome.is_empty():
		return {}
	var summary := RulesScript.summarize(outcome["record"])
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
