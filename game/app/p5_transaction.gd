extends "res://app/run_transaction.gd"
## A confirmed restart is a fresh opening in the next immutable generation.
## Use the same write, retry, discard and reconciliation path as a Seal.
const Slot := preload("res://domain/p5_state.gd")


func is_terminal() -> bool:
	return _baseline != null and _baseline.objective.status != "active"


func can_seal() -> bool:
	return super.can_seal() and not is_terminal()


func begin_plan_command() -> Variant:
	if is_terminal():
		_errors.assign(["This attempt has ended."])
		return null
	return super.begin_plan_command()


func seal(expected_token: int) -> bool:
	if is_terminal():
		_errors.assign(["This attempt has ended."])
		return false
	return super.seal(expected_token)


func restarting() -> bool:
	return _pending_state != null and _pending_outcome.is_empty()


func restart_confirmed(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or expected_token != get_seal_token():
		return false
	_busy = true
	_errors.clear()
	_pending_state = Slot.start(_baseline.scenario, expected_token + 1)
	_pending_outcome = {}
	var saved := _save_pending()
	_busy = false
	return saved
