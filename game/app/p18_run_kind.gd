extends "res://app/p16_run_kind.gd"
## P18 rules for the shared RunTransaction (Stage A interface for the Stage B
## controller): the P18 Normal opening (region and opening hand drawn and so
## written with the opening generation, before anything is shown), the P15
## plan over the P18 town, the exact P18 forecast, the Seal of P18Month and
## the two card commits. It is a P16 kind subclass only so the P11-P16
## controller and transaction (runs, records, profile, finalization) can
## drive it; nothing of the P4-P16 simulation runs for a P18 slot.
##
## Set first_serial, talents (the four P11 ranks) and progression (the three
## P18 ranks) from the P18 profile before a new run, like P11-P16.
## Card commits are written exactly like a Seal: write_generation(step.state,
## step.outcome) with the P18 codec; the outcome carries "before" and
## "card_event", which the codec replays on decode.
const P18MonthScript := preload("res://domain/p18_month.gd")
const P18Slot := preload("res://domain/p18_state.gd")
const P18Prog := preload("res://domain/p18_progression.gd")
const P18Codec := preload("res://persistence/p18_generation_codec.gd")
const P18ProfileCodec := preload("res://persistence/p18_profile_codec.gd")

## Separate P18 root: no P1-P16 directory is read or written.
const P18_ROOT := "user://towngame/p18"
const P18_SLOT_DIR := "user://towngame/p18/normal"
const P18_RECORDS_DIR := "user://towngame/p18/records"
const P18_PROFILE_DIR := "user://towngame/p18/profile"

var progression: Dictionary = P18Prog.empty_ranks()
## Stage B: a run number every new run of this kind uses (0 = the next
## serial). The Charter Year practice slot sets it, so every attempt has the
## same region and the same hands.
var fixed_serial: int = 0


func _init(key: String = "normal") -> void:
	super("normal")
	p16_key = key
	profile = "normal"


func make_codec() -> Variant:
	return P18Codec.new("normal")


func make_initial_state() -> Variant:
	return P18Slot.open_p18(0, fixed_serial if fixed_serial > 0 else first_serial, talents, progression)


func make_run(token: int, run_serial: int) -> Variant:
	return P18Slot.open_p18(token, fixed_serial if fixed_serial > 0 else run_serial, talents, progression)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P18MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P18MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P18MonthScript.project(baseline, plan)


## Refused while a milestone card is waiting.
func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P18MonthScript.resolve(baseline, plan)


func offer_view(baseline: Variant) -> Dictionary:
	return P18MonthScript.offer_view(baseline)


## Step of choosing card_id from the pending offer named by token.
func choose_card(baseline: Variant, token: Dictionary, card_id: String) -> Variant:
	return P18MonthScript.choose(baseline, token, card_id)


## Step of spending one reroll on the pending offer named by token.
func reroll_offer(baseline: Variant, token: Dictionary) -> Variant:
	return P18MonthScript.reroll(baseline, token)


## Stage B: the Step of one card event ({action, card, generation, index,
## hand}) on baseline, for the P18 transaction.
func apply_card(baseline: Variant, event: Dictionary) -> Variant:
	return P18MonthScript.apply_event(baseline, event)
