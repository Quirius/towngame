extends "res://app/p9_transaction.gd"
## P9 slot transaction for a P10 slot. A run ends by its P10 status (an
## overthrow; for the Score challenge also completion or failure), and a new
## run is a fresh opening with the next run number in the next immutable slot
## generation, written through the same write, retry, discard and
## reconciliation path as a Seal. Whether a new run may start (abandonment
## confirmed, or an ended Normal run's record saved first) is decided by the
## controller before calling begin_run().
const ChronicleSlot := preload("res://domain/p10_state.gd")


func is_terminal() -> bool:
	return _baseline != null and _baseline.is_finished()


## P9's restart would open a P9 slot; P10 always goes through begin_run().
func restart_confirmed(_expected_token: int) -> bool:
	_errors.assign(["Start a new run through the settlement controller."])
	return false


## Records why the controller refused a command (replaces the last errors).
func refuse(reasons: Array[String]) -> void:
	_errors.assign(reasons)


func begin_run(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or expected_token != get_seal_token():
		return false
	var next: int = _baseline.serial + 1
	if next > ChronicleSlot.SERIAL_MAX:
		_errors.assign(["No run numbers are left in this slot."])
		return false
	_busy = true
	_errors.clear()
	_pending_state = ChronicleSlot.begin(_baseline.slot_key, expected_token + 1, next)
	_pending_outcome = {}
	var saved := _save_pending()
	_busy = false
	return saved
