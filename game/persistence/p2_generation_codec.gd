class_name P2GenerationCodec
extends "res://persistence/generation_codec.gd"
## GenerationStore codec for P2 resources/households runs
## (P2GenerationEnvelope). Every P1 file is reported as unsupported.

const P2EnvelopeScript := preload("res://persistence/p2_generation_envelope.gd")
const P2StateScript := preload("res://domain/p2_month_state.gd")


func get_run_kind() -> String:
	return P2EnvelopeScript.RUN_KIND


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not (state is P2StateScript):
		errors.append("envelope: state is missing or not a P2 month state")
		return ""
	return P2EnvelopeScript.encode(state, outcome, errors)


func decode(text: String) -> Variant:
	return P2EnvelopeScript.decode(text)
