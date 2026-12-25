extends "res://app/p7_transaction.gd"
## P7 slot transaction with the P8 opening for a confirmed restart: a fresh
## opening (fixed crises, political values and both fixed streams) in the
## next immutable slot generation, written through the same write, retry,
## discard and reconciliation path as a Seal.
const CrisisSlot := preload("res://domain/p8_state.gd")


func restart_confirmed(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or expected_token != get_seal_token():
		return false
	_busy = true
	_errors.clear()
	_pending_state = CrisisSlot.create(_baseline.scenario, expected_token + 1)
	_pending_outcome = {}
	var saved := _save_pending()
	_busy = false
	return saved
