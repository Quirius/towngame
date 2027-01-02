extends "res://app/p20_run_kind.gd"
## P21 rules for the shared RunTransaction: the P21 opening (P20's, with the
## P21 card rules and no Church), the plan and forecast (P20's economy), the
## Seal through P21Month (the Church month before the one political roll),
## the P21 card commits, the two founding decisions and the Church subsidy
## commit. A P20 kind subclass only so the P11-P20 controller and
## transaction drive it; nothing of the P4-P20 simulation is changed.
##
## Set first_serial, talents, progression, ambition_unlocks and gates (what
## the verified P21 profile opens) before a new run.
const P21MonthScript := preload("res://domain/p21_month.gd")
const P21Slot := preload("res://domain/p21_state.gd")
const P21Codec := preload("res://persistence/p21_generation_codec.gd")

const P21_ROOT := "user://towngame/p21"


func _init(key: String = "normal") -> void:
	super(key)


func make_codec() -> Variant:
	return P21Codec.new("normal")


func make_initial_state() -> Variant:
	return P21Slot.open_p21(0, fixed_serial if fixed_serial > 0 else first_serial, talents, progression, ambition_unlocks, gates)


func make_run(token: int, run_serial: int) -> Variant:
	return P21Slot.open_p21(token, fixed_serial if fixed_serial > 0 else run_serial, talents, progression, ambition_unlocks, gates)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P21MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P21MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P21MonthScript.project(baseline, plan)


## Refused while the difficulty, the Ambition or a milestone card is waiting.
func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P21MonthScript.resolve(baseline, plan)


func offer_view(baseline: Variant) -> Dictionary:
	return P21MonthScript.offer_view(baseline)


func choose_card(baseline: Variant, token: Dictionary, card_id: String) -> Variant:
	return P21MonthScript.choose(baseline, token, card_id)


func reroll_offer(baseline: Variant, token: Dictionary) -> Variant:
	return P21MonthScript.reroll(baseline, token)


func apply_card(baseline: Variant, event: Dictionary) -> Variant:
	return P21MonthScript.apply_event(baseline, event)


func select_ambition(baseline: Variant, event: Dictionary) -> Variant:
	return P21MonthScript.select_ambition(baseline, event)


func select_difficulty(baseline: Variant, event: Dictionary) -> Variant:
	return P21MonthScript.select_difficulty(baseline, event)


## The Step of the Church subsidy change event on baseline.
func set_subsidy(baseline: Variant, event: Dictionary) -> Variant:
	return P21MonthScript.set_subsidy(baseline, event)
