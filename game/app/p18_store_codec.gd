extends "res://persistence/p18_generation_codec.gd"
## The P18 generation codec of one P18 controller's slot store, with a
## one-entry memo of the last text it verified. The file format and every
## rule are the codec's, unchanged.
##
## Why. GenerationStore.write_generation() encodes a generation (encode()
## already decodes the new text in full to check its round trip: both slots
## strictly decoded and validated, every card hand redrawn, the month or card
## commit re-applied) and then decodes the same text again only to read its
## digest. The memo returns the envelope of that first full decode for the
## byte-identical text instead of replaying it all a second time; the cost of
## that replay grows with the Chronicle and the card history.
##
## Safety. Decoding is a pure function of the text, so the same text gives the
## same envelope. Only a valid envelope is kept, only for exactly the same
## text (full string comparison, not a hash), and it is never changed after
## decode (its getters return copies). Any other text, in particular every
## file read when a slot is opened or looked up, is decoded in full as before.

var _memo_text := ""
var _memo: Variant = null
var _encoding := false
## Decodes answered from the memo (instrumentation for the P18 probe/tests).
var memo_hits := 0


## Only the encode-then-digest-read pair may reuse one fully verified decode.
## Any other read (including the next identical on-disk read) strictly decodes.
func encode(state: Variant, outcome: Dictionary, errors: Array[String]) -> String:
	_memo_text = ""
	_memo = null
	_encoding = true
	var text := super.encode(state, outcome, errors)
	_encoding = false
	if text.is_empty():
		_memo_text = ""
		_memo = null
	return text


func decode(text: String) -> Variant:
	if not _encoding and _memo != null:
		var prior: Variant = _memo
		var same := text == _memo_text
		_memo = null
		_memo_text = ""
		if same:
			memo_hits += 1
			return prior
	var envelope: Variant = super.decode(text)
	if _encoding and envelope.is_valid():
		_memo_text = text
		_memo = envelope
	return envelope
