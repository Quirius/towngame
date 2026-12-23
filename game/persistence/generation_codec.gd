class_name GenerationCodec
extends RefCounted
## Envelope dispatch used by GenerationStore (shared P1/P2 framework).
##
## The store owns the write protocol and recovery rules; the codec owns the
## file text of one run kind. This base class is the P1 codec and simply
## delegates to GenerationEnvelope, so a store built without a codec behaves
## exactly as in P1. Other run kinds subclass it (persistence/p2_generation_codec.gd).
##
## decode() returns an envelope object with: is_valid(), is_unsupported(),
## get_errors(), get_state(), get_outcome(), get_digest(), get_text().
## Every codec limits files to GenerationEnvelope.MAX_FILE_BYTES.

const EnvelopeScript := preload("res://persistence/generation_envelope.gd")
const MonthStateScript := preload("res://domain/month_state.gd")

const RUN_KIND := "p1_fixture"


func get_run_kind() -> String:
	return RUN_KIND


## Canonical file text for state and its outcome, or "" (appending to errors).
func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	if not (state is MonthStateScript):
		errors.append("envelope: state is missing or not a P1 month state")
		return ""
	return EnvelopeScript.encode(state, outcome, errors)


func decode(text: String) -> Variant:
	return EnvelopeScript.decode(text)
