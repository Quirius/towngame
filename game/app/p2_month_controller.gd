class_name P2MonthController
extends RefCounted
## Application controller of a P2 resources/households run.
##
## Typed P2 facade over the same RunTransaction as P1 (app/run_transaction.gd)
## with the P2 rules (app/p2_run_kind.gd) and the P2 codec: identical phases,
## validated generations, recovery without reroll, immutable baseline,
## plan/forecast separation, stale-token and busy guards and seal-once.
##
## Storage isolation: a P2 run lives only in its own directory (default
## user://towngame/p2_active_run). The P1 directory user://towngame/active_run
## (and anything inside or above it) is refused before any storage access, so
## P2 startup never lists, reads or writes P1 files; there is no migration.
## A malformed P2 save is never silently replaced: recovery falls back only to
## an older validated P2 generation, otherwise the run fails closed.
##
## Override policy: claim settings (subpage "claims") persist like P1 plan
## values. The deliberate override (subpage "protection", <claim>_reserve) is
## per month: every new month, also after reopening, starts with default
## household protection, so an override is never inherited by accident.

const StateScript := preload("res://domain/p2_month_state.gd")
const PlanScript := preload("res://domain/p2_plan.gd")
const ForecastScript := preload("res://domain/p2_forecast.gd")
const RulesScript := preload("res://domain/p2_rules.gd")
const StoreScript := preload("res://persistence/generation_store.gd")
const StorageIOScript := preload("res://persistence/storage_io.gd")
const CodecScript := preload("res://persistence/p2_generation_codec.gd")
const RunTransactionScript := preload("res://app/run_transaction.gd")
const RunKindScript := preload("res://app/p2_run_kind.gd")

const DEFAULT_DIRECTORY := "user://towngame/p2_active_run"

## Same values as RunTransaction.Phase.
enum Phase { CLOSED, READY, SAVE_FAILED, RECONCILE_REQUIRED, FAILED_CLOSED }

var _directory: String
var _tx: RunTransactionScript


## directory and io are injectable for tests.
func _init(directory: String = DEFAULT_DIRECTORY, io: StorageIOScript = null) -> void:
	_directory = directory.trim_suffix("/")
	_tx = RunTransactionScript.new(StoreScript.new(_directory, io, CodecScript.new()), RunKindScript.new())


## False for the P1 save directory, anything inside it or any parent of it
## (compared case-insensitively after path simplification, because desktop
## file systems may alias case variants).
static func is_allowed_directory(directory: String) -> bool:
	var dir := directory.simplify_path().trim_suffix("/").to_lower()
	var p1 := StoreScript.DEFAULT_DIRECTORY.simplify_path().trim_suffix("/").to_lower()
	if dir.is_empty() or dir.ends_with(":/") or dir.ends_with("://"):
		return false
	return dir != p1 and not dir.begins_with(p1 + "/") and not p1.begins_with(dir + "/")


func get_directory() -> String:
	return _directory


# --- Lifecycle ----------------------------------------------------------------

## Cold start / reopen of the P2 run (see RunTransaction.open()).
func open() -> bool:
	if not is_allowed_directory(_directory):
		_tx.fail_closed("P2 run refuses directory %s: it overlaps the P1 save location" % _directory)
		return false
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


## Copy of the committed baseline; null before a successful open.
func get_baseline() -> StateScript:
	return _tx.get_baseline()


## Outcome (with the month's allocation) that produced the committed baseline;
## empty for month 1.
func get_last_outcome() -> Dictionary:
	return _tx.get_last_outcome()


## Token a view passes to seal(); changes whenever a month is committed.
func get_seal_token() -> int:
	return _tx.get_seal_token()


func can_seal() -> bool:
	return _tx.can_seal()


# --- Planning -----------------------------------------------------------------

## Atomic multi-edit of choice ids (P2Rules.choice_ids()).
func apply_edits(edits: Dictionary) -> bool:
	var plan: PlanScript = _tx.begin_plan_command()
	if plan == null:
		return false
	var errors: Array[String] = []
	var ok := plan.apply_edits(edits, errors)
	_tx.add_errors(errors)
	return ok


## Sets all settings of one sample claim as one transaction.
func set_claim(claim_id: String, resource: String, amount: int, priority: String) -> bool:
	return apply_edits({claim_id + "_resource": resource, claim_id + "_amount": amount, claim_id + "_priority": priority})


## Deliberate per-month override: reserved claims are paid before household
## basic needs this month only.
func set_override(claim_id: String, reserved: bool) -> bool:
	return apply_edits({claim_id + "_reserve": reserved})


## Restores default household protection (clears every override) as one
## undoable transaction.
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


## Net planned edits versus the committed baseline: {id, from, to}.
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


## Exact forecast of the current plan (same allocation as Seal); null when no
## plan is open.
func get_forecast() -> ForecastScript:
	return _tx.get_forecast()


# --- Commit -------------------------------------------------------------------

## Seals the month shown with expected_token (see RunTransaction.seal()).
func seal(expected_token: int) -> bool:
	return _tx.seal(expected_token)


func retry_save() -> bool:
	return _tx.retry_save()


func discard_failed_save() -> bool:
	return _tx.discard_failed_save()


func reconcile() -> bool:
	return _tx.reconcile()
