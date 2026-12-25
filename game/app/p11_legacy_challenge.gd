class_name P11LegacyChallenge
extends RefCounted
## The fixed, repeatable start of the Legacy challenge (practice only).
##
## A real P11 Normal run of the practice profile, without talents, is sealed
## month by month from March 1250 with the P9 Normal schedule (the
## deterministic P4 replay choices and the fixed policy schedule, exactly the
## scheduled route of the P10 replay) through the actual P11 run kind: every
## month is a legitimate Seal with its political roll, crisis generation,
## Chronicle row and score. The schedule's next Seal is an overthrow, so the
## start is the state just before it: prepared = the months sealed so far.
## The challenge opens there with the schedule's plan for that month
## prefilled, and sealing it deterministically ends the run (the same roll
## against the same risk). A changed plan may survive; the run then simply
## continues (or the challenge is restarted).
const LegacySlot := preload("res://domain/p11_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const PolicySchedule := preload("res://app/p9_replay_diagnostic.gd")
const Choices := preload("res://app/p4_replay_diagnostic.gd")
const LIMIT := 96


## The schedule's choices for the open month of slot.
static func schedule_edits(slot: Variant) -> Dictionary:
	var edits := Choices.choices_for_month(slot.town.month, slot.town)
	edits.merge(PolicySchedule.normal_policy_edits(slot.town.month, slot))
	return edits


## Seals the scheduled practice run through kind (a P11 run kind of the
## challenge profile with no ranks) from generation token as run run_serial
## until its next Seal would overthrow. Returns {state, outcome} of the
## prepared start, or {errors} when the schedule does not reach a defeat.
static func prepare(kind: Variant, token: int, run_serial: int) -> Dictionary:
	var slot: LegacySlot = LegacySlot.open_run("challenge", token, run_serial, Legacy.empty_ranks())
	var outcome := {}
	var errors: Array[String] = []
	for i in LIMIT:
		var plan: Variant = kind.open_plan(slot, errors)
		if plan == null or not plan.apply_edits(schedule_edits(slot), errors):
			errors.append("prepared month %d choices rejected" % slot.town.month)
			return {"errors": errors}
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			errors.append_array(step.get_errors())
			return {"errors": errors}
		var next: LegacySlot = step.get_state()
		if next.is_finished():
			if slot.sealed_months() == 0:
				errors.append("the schedule ends at once")
				return {"errors": errors}
			slot.prepared = slot.sealed_months()
			return {"state": slot, "outcome": outcome}
		slot = next
		outcome = step.get_outcome()
	errors.append("the schedule did not reach a defeat in %d months" % LIMIT)
	return {"errors": errors}
