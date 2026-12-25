extends "res://app/p8_transaction.gd"
## P8 slot transaction with the P9 opening for a confirmed restart: a fresh
## opening (fixed policies, eligibility and policy memory, crises, political
## values and both fixed streams) in the next immutable slot generation,
## written through the same write, retry, discard and reconciliation path as
## a Seal.
const PolicySlot := preload("res://domain/p9_state.gd")


func restart_confirmed(expected_token: int) -> bool:
	if _busy or _phase != Phase.READY or expected_token != get_seal_token():
		return false
	_busy = true
	_errors.clear()
	_pending_state = PolicySlot.establish(_baseline.scenario, expected_token + 1)
	_pending_outcome = {}
	var saved := _save_pending()
	_busy = false
	return saved
