extends "res://app/p19_run_kind.gd"
## P20 rules for the shared RunTransaction: the P20 opening (the P19 opening,
## region and opening hand drawn and so written with the opening generation,
## plus the founding gates: the difficulty pending when Hard is open, the
## Ambition pending when the Ambitions are open), the plan, forecast and Seal
## through P20Month (Normal exactly P19's) and the two decision commits. A
## P19 kind subclass only so the P11-P19 controller and transaction drive
## it; nothing of the P4-P19 simulation is changed for a Normal slot.
##
## Set first_serial, talents, progression, ambition_unlocks and gates (what
## the verified P20 profile opens; everything open for the practice trial)
## before a new run.
const P20MonthScript := preload("res://domain/p20_month.gd")
const P20Slot := preload("res://domain/p20_state.gd")
const P20Codec := preload("res://persistence/p20_generation_codec.gd")
const DifficultyRules := preload("res://domain/p20_difficulty.gd")

const P20_ROOT := "user://towngame/p20"

var gates: Dictionary = DifficultyRules.closed_gates()


func _init(key: String = "normal") -> void:
	super(key)


func make_codec() -> Variant:
	return P20Codec.new("normal")


func make_initial_state() -> Variant:
	return P20Slot.open_p20(0, fixed_serial if fixed_serial > 0 else first_serial, talents, progression, ambition_unlocks, gates)


func make_run(token: int, run_serial: int) -> Variant:
	return P20Slot.open_p20(token, fixed_serial if fixed_serial > 0 else run_serial, talents, progression, ambition_unlocks, gates)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P20MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P20MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P20MonthScript.project(baseline, plan)


## Refused while the difficulty, the Ambition or a milestone card is waiting.
func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P20MonthScript.resolve(baseline, plan)


func offer_view(baseline: Variant) -> Dictionary:
	return P20MonthScript.offer_view(baseline)


func choose_card(baseline: Variant, token: Dictionary, card_id: String) -> Variant:
	return P20MonthScript.choose(baseline, token, card_id)


func reroll_offer(baseline: Variant, token: Dictionary) -> Variant:
	return P20MonthScript.reroll(baseline, token)


func apply_card(baseline: Variant, event: Dictionary) -> Variant:
	return P20MonthScript.apply_event(baseline, event)


func select_ambition(baseline: Variant, event: Dictionary) -> Variant:
	return P20MonthScript.select_ambition(baseline, event)


## The Step of the difficulty decision event on baseline.
func select_difficulty(baseline: Variant, event: Dictionary) -> Variant:
	return P20MonthScript.select_difficulty(baseline, event)
