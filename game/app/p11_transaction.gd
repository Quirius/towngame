extends "res://app/p10_transaction.gd"
## P10 slot transaction for a P11 slot. A new run is a fresh opening with the
## next run number and the profile's current talent ranks (set on the kind by
## the controller), or the Legacy challenge's prepared start; both are
## written in the next immutable slot generation(s) through the same write,
## retry, discard and reconciliation path as a Seal. Whether a new run may
## start (abandonment confirmed, or an ended run's record and award saved
## first) is decided by the controller.
const LegacySlot := preload("res://domain/p11_state.gd")


func begin_run(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or expected_token != get_seal_token():
		return false
	var next: int = _baseline.serial + 1
	if next > LegacySlot.SERIAL_MAX:
		_errors.assign(["No run numbers are left in this slot."])
		return false
	var kind: Variant = _kind
	_busy = true
	_errors.clear()
	_pending_state = kind.make_run(expected_token + 1, next)
	_pending_outcome = {}
	var saved := _save_pending()
	_busy = false
	return saved


## Writes a prepared start (state and the outcome of its last sealed month;
## its run number must be the next one and its generation later than now).
func begin_prepared(expected_token: int, state: Variant, outcome: Dictionary) -> bool:
	if _busy or _phase != Phase.READY or expected_token != get_seal_token():
		return false
	if not state is LegacySlot or state.serial != _baseline.serial + 1 or state.started != expected_token + 1 \
			or state.generation <= expected_token:
		_errors.assign(["The prepared start does not follow this slot."])
		return false
	_busy = true
	_errors.clear()
	_pending_state = state.duplicate_state()
	_pending_outcome = outcome.duplicate(true)
	var saved := _save_pending()
	_busy = false
	return saved
