extends "res://app/p18_run_kind.gd"
## P19 rules for the shared RunTransaction: the P19 Normal opening (the P18
## opening, region and opening hand drawn and so written with the opening
## generation, plus the pending Ambition and the founding unlock snapshot),
## the P18 plan, forecast and Seal through P19Month (the Seal and the cards
## gated on the decision) and the decision commit. A P18 kind subclass only so
## the P11-P18 controller and transaction drive it; nothing of the P4-P18
## simulation is changed for a P19 slot.
##
## Set first_serial, talents, progression and ambition_unlocks (the tiers the
## verified P19 profile opens; all Tier I for practice) before a new run.
const P19MonthScript := preload("res://domain/p19_month.gd")
const P19Slot := preload("res://domain/p19_state.gd")
const P19Codec := preload("res://persistence/p19_generation_codec.gd")
const Ambitions := preload("res://domain/p19_ambitions.gd")

const P19_ROOT := "user://towngame/p19"

var ambition_unlocks: Dictionary = Ambitions.all_tier_one()


func _init(key: String = "normal") -> void:
	super(key)


func make_codec() -> Variant:
	return P19Codec.new("normal")


func make_initial_state() -> Variant:
	return P19Slot.open_p19(0, fixed_serial if fixed_serial > 0 else first_serial, talents, progression, ambition_unlocks)


func make_run(token: int, run_serial: int) -> Variant:
	return P19Slot.open_p19(token, fixed_serial if fixed_serial > 0 else run_serial, talents, progression, ambition_unlocks)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P19MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P19MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P19MonthScript.project(baseline, plan)


## Refused while the Ambition or a milestone card is waiting.
func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P19MonthScript.resolve(baseline, plan)


func offer_view(baseline: Variant) -> Dictionary:
	return P19MonthScript.offer_view(baseline)


func choose_card(baseline: Variant, token: Dictionary, card_id: String) -> Variant:
	return P19MonthScript.choose(baseline, token, card_id)


func reroll_offer(baseline: Variant, token: Dictionary) -> Variant:
	return P19MonthScript.reroll(baseline, token)


func apply_card(baseline: Variant, event: Dictionary) -> Variant:
	return P19MonthScript.apply_event(baseline, event)


## The Step of the Ambition decision event on baseline.
func select_ambition(baseline: Variant, event: Dictionary) -> Variant:
	return P19MonthScript.select(baseline, event)
