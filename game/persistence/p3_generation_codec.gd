class_name P3GenerationCodec
extends "res://persistence/generation_codec.gd"
## GenerationStore codec for P3 workforce runs (P3GenerationEnvelope). Every
## P1 and P2 file is reported as unsupported.

const P3EnvelopeScript := preload("res://persistence/p3_generation_envelope.gd")
const P3StateScript := preload("res://domain/p3_month_state.gd")


func get_run_kind() -> String:
	return P3EnvelopeScript.RUN_KIND


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not (state is P3StateScript):
		errors.append("envelope: state is missing or not a P3 month state")
		return ""
	return P3EnvelopeScript.encode(state, outcome, errors)


func decode(text: String) -> Variant:
	return P3EnvelopeScript.decode(text)
