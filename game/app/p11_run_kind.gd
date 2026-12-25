extends "res://app/p10_run_kind.gd"
## P10 plan, forecast, resolver, Chronicle and score with the P11 Legacy
## talents of the run. The run's talent snapshot and the carried bonus
## fractions enter the shared P4 simulation as exact extra modifier keys
## (P4Rules.LEGACY_MODIFIER_KEYS) at both the forecast and the Seal, so a
## forecast and its Seal agree exactly; with no ranks the month is the P10
## month exactly. The forecast changes nothing; only resolve(), an actual
## Seal, commits the next carry (P11Legacy.carry_after) in the same pending
## state as the month, so retry and reconciliation reuse it once.
##
## Construct like the P10 kind with the nested key "normal" (slot_key
## "normal") and set profile, first_serial and the talents of the next run.
## The Legacy challenge's prepared turn opens with the prepared plan: the
## P9 Normal schedule's choices for that month (P11LegacyChallenge).
const LegacySlot := preload("res://domain/p11_state.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Challenge := preload("res://app/p11_legacy_challenge.gd")

var profile: String = "normal"
## Ranks of the next run this kind opens (the profile's ranks at that moment).
var talents: Dictionary = {}


func _init(key: String = "normal") -> void:
	super(key)
	talents = Legacy.empty_ranks()


func make_initial_state() -> Variant:
	return LegacySlot.open_run(profile, 0, first_serial, talents)


## A fresh opening of run run_serial at generation token with talents.
func make_run(token: int, run_serial: int) -> Variant:
	return LegacySlot.open_run(profile, token, run_serial, talents)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	if not baseline is LegacySlot:
		return {}
	var modifiers := super.month_modifiers_for(baseline, stances)
	if modifiers.is_empty():
		return modifiers
	modifiers.merge(Legacy.modifiers(baseline.talents, baseline.carry))
	return modifiers


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	var plan: Variant = super.open_plan(baseline, errors)
	if plan == null or not baseline is LegacySlot or not baseline.is_prepared_turn():
		return plan
	var ignored: Array[String] = []
	plan.apply_edits(Challenge.schedule_edits(baseline), ignored)
	return plan


func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	if not baseline is LegacySlot:
		var errors: Array[String] = ["legacy: not a P11 slot"]
		return P4ResolutionScript.failed(errors)
	var step: Variant = super.resolve(baseline, plan)
	if not step.is_ok():
		return step
	var carry := Legacy.carry_after(step.outcome.record, baseline.talents, baseline.carry)
	if carry.is_empty():
		var errors: Array[String] = ["legacy: the talent bonus is out of range"]
		return P4ResolutionScript.failed(errors)
	var state: LegacySlot = step.state
	state.carry_before = (baseline.carry as Dictionary).duplicate()
	state.carry = carry
	return step
