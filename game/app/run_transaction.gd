class_name RunTransaction
extends RefCounted
## Shared monthly transaction for every run kind (P1 contract).
##
## Owns the committed baseline (a private copy), the live plan, forecasts and
## the single commit state machine. Rules come from a RunKind (P1 fixture or
## P2 resources); file text from the GenerationStore's codec, which must match
## that kind. Typed run-kind facades (MonthController for P1, P2MonthController
## for P2) expose the commands; views never touch the store, the resolver or the
## live plan directly.
##
## Phases:
##   CLOSED              not opened, or opening a new run failed (retry open)
##   READY               plan editable; Seal allowed with the current token
##   SAVE_FAILED         the resolved month was definitely not saved; the old
##                       baseline and plan remain; retry_save() writes the same
##                       resolution again, discard_failed_save() drops it
##   RECONCILE_REQUIRED  the save may or may not have been promoted;
##                       reconcile() must compare storage with the exact
##                       resolution before anything else
##   FAILED_CLOSED       storage cannot be trusted (unsupported version,
##                       conflict, nothing valid); nothing is played or written
##
## A resolution is computed once per accepted Seal and is never rerolled:
## retries and reconciliation reuse the same state/outcome/digest. The next
## month is exposed only after the store verified the promoted file.

const StoreScript := preload("res://persistence/generation_store.gd")
const WriteResultScript := preload("res://persistence/write_result.gd")
const RecoveryResultScript := preload("res://persistence/recovery_result.gd")
const RunKindScript := preload("res://app/run_kind.gd")

enum Phase { CLOSED, READY, SAVE_FAILED, RECONCILE_REQUIRED, FAILED_CLOSED }

var _store: StoreScript
var _kind: RunKindScript
var _phase: int = Phase.CLOSED
var _busy: bool = false
var _baseline: Variant = null
var _plan: Variant = null
var _last_outcome: Dictionary = {}
var _pending_state: Variant = null
var _pending_outcome: Dictionary = {}
var _pending_digest: String = ""
var _errors: Array[String] = []
var _diagnostics: Array[String] = []


func _init(store: StoreScript, kind: RunKindScript) -> void:
	_store = store
	_kind = kind


# --- Lifecycle ----------------------------------------------------------------

## Cold start / reopen: discards any provisional plan and pending result and
## loads the latest validated generation. Creates the initial generation only
## when storage holds no generation files at all.
func open() -> bool:
	if _busy:
		_errors.append("open ignored: commit in progress")
		return false
	_errors.clear()
	_diagnostics.clear()
	_baseline = null
	_plan = null
	_last_outcome = {}
	_clear_pending()
	_phase = Phase.CLOSED

	var recovery := _store.recover()
	_diagnostics.append_array(recovery.diagnostics)
	if recovery.status == RecoveryResultScript.Status.FAILED:
		_errors.append_array(recovery.errors)
		_phase = Phase.FAILED_CLOSED
		return false
	if recovery.status == RecoveryResultScript.Status.LOADED:
		return _expose(recovery.envelope.get_state(), recovery.envelope.get_outcome())

	var initial: Variant = _kind.make_initial_state()
	var write := _store.write_generation(initial, {})
	_diagnostics.append_array(write.diagnostics)
	if write.status == WriteResultScript.Status.COMMITTED:
		return _expose(initial, {})
	_errors.append_array(write.errors)
	_errors.append("could not create the initial generation; reopen to retry")
	_phase = Phase.FAILED_CLOSED if write.status == WriteResultScript.Status.CONFLICT else Phase.CLOSED
	return false


## Refuses to play without touching storage (used by facades for invalid
## configuration, e.g. a P2 controller pointed at the P1 save directory).
func fail_closed(message: String) -> void:
	if _busy:
		_errors.append("fail_closed ignored: commit in progress")
		return
	_errors.clear()
	_errors.append(message)
	_baseline = null
	_plan = null
	_last_outcome = {}
	_clear_pending()
	_phase = Phase.FAILED_CLOSED


func get_phase() -> int:
	return _phase


func is_busy() -> bool:
	return _busy


## Errors of the most recent command (copy).
func get_errors() -> Array[String]:
	return _errors.duplicate()


## Recovery/storage notes from the last open or save, e.g. ignored files.
func get_diagnostics() -> Array[String]:
	return _diagnostics.duplicate()


## Copy of the committed baseline (header state); null before a successful open.
func get_baseline() -> Variant:
	return _baseline.duplicate_state() if _baseline != null else null


## Outcome summary that produced the committed baseline; empty for month 1.
func get_last_outcome() -> Dictionary:
	return _last_outcome.duplicate(true)


## Token a view passes to seal(); changes whenever a month is committed.
func get_seal_token() -> int:
	if _baseline == null:
		return -1
	return _baseline.generation


func can_seal() -> bool:
	return _phase == Phase.READY and not _busy


# --- Planning -----------------------------------------------------------------

## Starts a plan-editing command: returns the live plan when editing is allowed
## (errors cleared), otherwise null with the reason recorded. Facades apply the
## kind-specific edit to the returned plan and report its errors via
## add_errors(); they must not keep the reference.
func begin_plan_command() -> Variant:
	if _busy:
		_errors.append("edit ignored: commit in progress")
		return null
	_errors.clear()
	if _phase != Phase.READY or _plan == null:
		_errors.append("plan is not editable in the current state")
		return null
	return _plan


func add_errors(errors: Array[String]) -> void:
	_errors.append_array(errors)


## Live plan for read-only facade queries (values, pending changes, undo
## availability); null when no plan is open. Never edit it through this.
func peek_plan() -> Variant:
	return _plan


## Forecast of the current plan; null when no plan is open.
func get_forecast() -> Variant:
	if _plan == null:
		return null
	return _kind.project(_baseline, _plan.freeze())


# --- Commit -------------------------------------------------------------------

## Seals the month shown with expected_token. Stale tokens (repeated taps after
## a commit), reentrant calls and calls outside READY are rejected without
## resolving. Returns true only when the next month was saved and exposed.
func seal(expected_token: int) -> bool:
	if _busy:
		_errors.append("seal ignored: commit in progress")
		return false
	_errors.clear()
	if _phase != Phase.READY:
		_errors.append("seal not allowed in the current state")
		return false
	if expected_token != _baseline.generation:
		_errors.append("seal ignored: stale token %d (current %d)" % [expected_token, _baseline.generation])
		return false
	_busy = true
	var resolution: Variant = _kind.resolve(_baseline, _plan.freeze())
	if resolution == null or not resolution.is_ok():
		if resolution != null:
			_errors.append_array(resolution.get_errors())
		else:
			_errors.append("resolve: no resolution")
		_busy = false
		return false
	_pending_state = resolution.get_state()
	_pending_outcome = resolution.get_outcome()
	var committed := _save_pending()
	_busy = false
	return committed


## Writes the same pending resolution again after a definite save failure.
func retry_save() -> bool:
	if _busy:
		_errors.append("retry ignored: commit in progress")
		return false
	_errors.clear()
	if _phase != Phase.SAVE_FAILED:
		_errors.append("nothing to retry")
		return false
	_busy = true
	var committed := _save_pending()
	_busy = false
	return committed


## Drops a pending resolution that storage confirmed was not saved; the plan is
## kept and can be sealed again.
func discard_failed_save() -> bool:
	if _busy or _phase != Phase.SAVE_FAILED:
		_errors.append("nothing to discard")
		return false
	_errors.clear()
	_clear_pending()
	_phase = Phase.READY
	return true


## After an uncertain promotion: compares storage with the exact pending
## resolution. MATCH exposes it, ABSENT allows a safe retry of the same
## resolution, CONFLICT fails closed, a storage error keeps reconciliation
## required. Returns true only when the next month was exposed.
func reconcile() -> bool:
	if _busy:
		_errors.append("reconcile ignored: commit in progress")
		return false
	_errors.clear()
	if _phase != Phase.RECONCILE_REQUIRED:
		_errors.append("nothing to reconcile")
		return false
	_busy = true
	var found := _store.lookup(_pending_state.generation, _pending_digest, _errors)
	var status: int = found["status"]
	var exposed := false
	if status == StoreScript.Lookup.MATCH:
		exposed = _expose(_pending_state, _pending_outcome)
	elif status == StoreScript.Lookup.ABSENT:
		_errors.append("month was not saved; retry saving the same result")
		_phase = Phase.SAVE_FAILED
	elif status == StoreScript.Lookup.CONFLICT:
		_errors.append("storage holds a different result for this month")
		_phase = Phase.FAILED_CLOSED
	else:
		_errors.append("storage could not be checked; reconcile again")
	_busy = false
	return exposed


func _save_pending() -> bool:
	var write := _store.write_generation(_pending_state, _pending_outcome)
	_diagnostics.append_array(write.diagnostics)
	if not write.digest.is_empty():
		_pending_digest = write.digest
	if write.status == WriteResultScript.Status.COMMITTED:
		return _expose(_pending_state, _pending_outcome)
	_errors.append_array(write.errors)
	if write.status == WriteResultScript.Status.UNCERTAIN:
		_phase = Phase.RECONCILE_REQUIRED
	elif write.status == WriteResultScript.Status.CONFLICT:
		_phase = Phase.FAILED_CLOSED
	else:
		_phase = Phase.SAVE_FAILED
	return false


## Makes a verified saved generation the committed baseline with a fresh plan.
func _expose(state: Variant, outcome: Dictionary) -> bool:
	var plan_errors: Array[String] = []
	var plan: Variant = _kind.open_plan(state, plan_errors)
	if plan == null:
		_errors.append_array(plan_errors)
		_phase = Phase.FAILED_CLOSED
		return false
	_baseline = state.duplicate_state()
	_last_outcome = outcome.duplicate(true)
	_plan = plan
	_clear_pending()
	_phase = Phase.READY
	return true


func _clear_pending() -> void:
	_pending_state = null
	_pending_outcome = {}
	_pending_digest = ""
