extends "res://app/p16_run_kind.gd"
## P17 rules for the shared RunTransaction (Stage A interface for the Stage B
## controller): the P17 Normal opening (region and opening hand drawn and so
## written with the opening generation, before anything is shown), the P15
## plan over the P17 town, the exact P17 forecast, the Seal of P17Month and
## the two card commits. It is a P16 kind subclass only so the P11-P16
## controller and transaction (runs, records, profile, finalization) can
## drive it; nothing of the P4-P16 simulation runs for a P17 slot.
##
## Set first_serial, talents (the four P11 ranks) and progression (the three
## P17 ranks) from the P17 profile before a new run, like P11-P16.
## Card commits are written exactly like a Seal: write_generation(step.state,
## step.outcome) with the P17 codec; the outcome carries "before" and
## "card_event", which the codec replays on decode.
const P17MonthScript := preload("res://domain/p17_month.gd")
const P17Slot := preload("res://domain/p17_state.gd")
const P17Prog := preload("res://domain/p17_progression.gd")
const P17Codec := preload("res://persistence/p17_generation_codec.gd")
const P17ProfileCodec := preload("res://persistence/p17_profile_codec.gd")

## Separate P17 root: no P1-P16 directory is read or written.
const P17_ROOT := "user://towngame/p17"
const P17_SLOT_DIR := "user://towngame/p17/normal"
const P17_RECORDS_DIR := "user://towngame/p17/records"
const P17_PROFILE_DIR := "user://towngame/p17/profile"

var progression: Dictionary = P17Prog.empty_ranks()
## Stage B: a run number every new run of this kind uses (0 = the next
## serial). The Charter Year practice slot sets it, so every attempt has the
## same region and the same hands.
var fixed_serial: int = 0


func _init(key: String = "normal") -> void:
	super("normal")
	p16_key = key
	profile = "normal"


func make_codec() -> Variant:
	return P17Codec.new("normal")


func make_initial_state() -> Variant:
	return P17Slot.open_p17(0, fixed_serial if fixed_serial > 0 else first_serial, talents, progression)


func make_run(token: int, run_serial: int) -> Variant:
	return P17Slot.open_p17(token, fixed_serial if fixed_serial > 0 else run_serial, talents, progression)


func open_plan(baseline: Variant, errors: Array[String]) -> Variant:
	return P17MonthScript.open_plan(baseline, errors)


func month_modifiers_for(baseline: Variant, stances: Dictionary) -> Dictionary:
	return P17MonthScript.modifiers_for(baseline, stances)


func project(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P17MonthScript.project(baseline, plan)


## Refused while a milestone card is waiting.
func resolve(baseline: Variant, plan: FrozenPlanScript) -> Variant:
	return P17MonthScript.resolve(baseline, plan)


func offer_view(baseline: Variant) -> Dictionary:
	return P17MonthScript.offer_view(baseline)


## Step of choosing card_id from the pending offer named by token.
func choose_card(baseline: Variant, token: Dictionary, card_id: String) -> Variant:
	return P17MonthScript.choose(baseline, token, card_id)


## Step of spending one reroll on the pending offer named by token.
func reroll_offer(baseline: Variant, token: Dictionary) -> Variant:
	return P17MonthScript.reroll(baseline, token)


## Stage B: the Step of one card event ({action, card, generation, index,
## hand}) on baseline, for the P17 transaction.
func apply_card(baseline: Variant, event: Dictionary) -> Variant:
	return P17MonthScript.apply_event(baseline, event)
