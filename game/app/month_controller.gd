class_name MonthController
extends RefCounted
## Shared application controller for the monthly transaction (P1 contract).
##
## Typed P1 facade over the shared RunTransaction (app/run_transaction.gd) with
## the P1 fixture rules (app/p1_run_kind.gd). The transaction owns the committed
## baseline (a private copy), the live Plan, forecasts and the single commit
## state machine; its phases and guarantees are documented there and are the
## same for every run kind. Views call these commands and read copies; they
## never touch the store or resolver directly.
##
## A resolution is computed once per accepted Seal and is never rerolled:
## retries and reconciliation reuse the same state/outcome/digest. The next
## month is exposed only after the store verified the promoted file.

const MonthStateScript := preload("res://domain/month_state.gd")
const PlanScript := preload("res://domain/plan.gd")
const ForecastScript := preload("res://domain/forecast.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const RunTransactionScript := preload("res://app/run_transaction.gd")
const P1RunKindScript := preload("res://app/p1_run_kind.gd")

## Same values as RunTransaction.Phase.
enum Phase { CLOSED, READY, SAVE_FAILED, RECONCILE_REQUIRED, FAILED_CLOSED }

var _tx: RunTransactionScript


func _init(store: StoreScript) -> void:
	_tx = RunTransactionScript.new(store, P1RunKindScript.new())


# --- Lifecycle ----------------------------------------------------------------

## Cold start / reopen: discards any provisional plan and pending result and
## loads the latest validated generation. Creates the initial generation only
## when storage holds no generation files at all.
func open() -> bool:
	return _tx.open()


func get_phase() -> int:
	return _tx.get_phase()


func is_busy() -> bool:
	return _tx.is_busy()


## Errors of the most recent command (copy).
func get_errors() -> Array[String]:
	return _tx.get_errors()


## Recovery/storage notes from the last open or save, e.g. ignored files.
func get_diagnostics() -> Array[String]:
	return _tx.get_diagnostics()


## Copy of the committed baseline (header state); null before a successful open.
func get_baseline() -> MonthStateScript:
	return _tx.get_baseline()


## Outcome summary that produced the committed baseline; empty for month 1.
func get_last_outcome() -> Dictionary:
	return _tx.get_last_outcome()


## Token a view passes to seal(); changes whenever a month is committed.
func get_seal_token() -> int:
	return _tx.get_seal_token()


func can_seal() -> bool:
	return _tx.can_seal()


# --- Planning -----------------------------------------------------------------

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


func get_plan_values() -> Dictionary[String, int]:
	var plan: PlanScript = _tx.peek_plan()
	var empty: Dictionary[String, int] = {}
	return plan.get_values() if plan != null else empty


func pending_changes() -> Array[Dictionary]:
	var plan: PlanScript = _tx.peek_plan()
	var empty: Array[Dictionary] = []
	return plan.pending_changes() if plan != null else empty


func can_undo() -> bool:
	var plan: PlanScript = _tx.peek_plan()
	return plan != null and plan.can_undo()


## Forecast of the current plan; null when no plan is open.
func get_forecast() -> ForecastScript:
	return _tx.get_forecast()


# --- Commit -------------------------------------------------------------------

## Seals the month shown with expected_token. Stale tokens (repeated taps after
## a commit), reentrant calls and calls outside READY are rejected without
## resolving. Returns true only when the next month was saved and exposed.
func seal(expected_token: int) -> bool:
	return _tx.seal(expected_token)


## Writes the same pending resolution again after a definite save failure.
func retry_save() -> bool:
	return _tx.retry_save()


## Drops a pending resolution that storage confirmed was not saved; the plan is
## kept and can be sealed again.
func discard_failed_save() -> bool:
	return _tx.discard_failed_save()


## After an uncertain promotion: compares storage with the exact pending
## resolution. MATCH exposes it, ABSENT allows a safe retry of the same
## resolution, CONFLICT fails closed, a storage error keeps reconciliation
## required. Returns true only when the next month was exposed.
func reconcile() -> bool:
	return _tx.reconcile()
