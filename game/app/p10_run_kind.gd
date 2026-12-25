extends "res://app/p9_run_kind.gd"
## P9 plan, forecast and resolver with the P10 Chronicle and score. The
## nested P9 settlement is resolved exactly as in P9 (same plan, modifiers,
## single political roll and single crisis generation), so every P1-P9 rule
## and stream is unchanged. Only resolve(), an actual Seal, then appends the
## month's Chronicle row (P10Chronicle.row) to the pending state, adds its
## points and sets the run status, so the score and the history are saved in
## the same atomic generation as the month and retry or reconciliation reuse
## them. The forecast never computes a sealed score; get the contingent
## estimate from P10Chronicle.estimate().
##
## Construct with the nested P9 key and set slot_key (and first_serial for a
## new slot): P10Kind.new(P10State.NESTED[key]) then kind.slot_key = key.
const ChronicleSlot := preload("res://domain/p10_state.gd")
const Chronicle := preload("res://domain/p10_chronicle.gd")

var slot_key: String = "normal"
## Run number of the generation 0 opening of an empty slot.
var first_serial: int = 1


func make_initial_state() -> Variant:
	return ChronicleSlot.begin(slot_key, 0, first_serial)


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	if not baseline is ChronicleSlot or baseline.is_finished():
		var errors: Array[String] = ["chronicle: this run has ended"]
		return P4ResolutionScript.failed(errors)
	var step: Variant = super.resolve(baseline, plan)
	if not step.is_ok():
		return step
	var state: ChronicleSlot = step.state
	var month := Chronicle.row(state, step.outcome, baseline.total)
	if month.is_empty():
		var errors: Array[String] = ["chronicle: the month's score is out of bounds"]
		return P4ResolutionScript.failed(errors)
	Chronicle.append(state.chronicle, state.folded, month)
	state.total = month.total
	state.status = Chronicle.status_of(slot_key, state.chronicle, state.folded)
	return step
