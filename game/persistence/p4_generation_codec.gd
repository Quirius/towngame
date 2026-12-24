class_name P4GenerationCodec
extends "res://persistence/generation_codec.gd"
## GenerationStore codec for P4 construction-project runs
## (P4GenerationEnvelope). Every P1, P2 and P3 file is reported as unsupported.

const P4EnvelopeScript := preload("res://persistence/p4_generation_envelope.gd")
const P4StateScript := preload("res://domain/p4_month_state.gd")


func get_run_kind() -> String:
	return P4EnvelopeScript.RUN_KIND


func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not (state is P4StateScript):
		errors.append("envelope: state is missing or not a P4 month state")
		return ""
	return P4EnvelopeScript.encode(state, outcome, errors)


func decode(text: String) -> Variant:
	return P4EnvelopeScript.decode(text)
