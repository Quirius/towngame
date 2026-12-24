extends "res://app/p6_transaction.gd"
## P6 slot transaction with the P7 opening for a confirmed restart: a fresh
## opening (fixed political values and the fixed political stream) in the next
## immutable slot generation, written through the same write, retry, discard
## and reconciliation path as a Seal.
const PoliticalSlot := preload("res://domain/p7_state.gd")


func restart_confirmed(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or expected_token != get_seal_token():
		return false
	_busy = true
	_errors.clear()
	_pending_state = PoliticalSlot.start(_baseline.scenario, expected_token + 1)
	_pending_outcome = {}
	var saved := _save_pending()
	_busy = false
	return saved
