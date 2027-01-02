extends "res://persistence/p21_generation_codec.gd"
## The P21 generation codec of one P21 controller's slot store, with the
## one-entry memo of P18StoreCodec/P19StoreCodec/P20StoreCodec: only the
## encode-then-digest-read pair inside GenerationStore.write_generation()
## reuses the envelope of the encode's own full decode of the byte-identical
## text. Every other decode (every file read when a slot is opened, looked up
## or reconciled) is strict and full. The file format and every rule are the
## codec's, unchanged.

var _memo_text := ""
var _memo: Variant = null
var _encoding := false
## Decodes answered from the memo (instrumentation for tests and probes).
var memo_hits := 0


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
