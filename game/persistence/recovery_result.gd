class_name RecoveryResult
extends RefCounted
## Result of GenerationStore.recover().
##
## EMPTY   no generation or unrecognised files (an interrupted generation-0
##         temp is allowed): the only case where a new run may start.
## LOADED  newest valid compatible generation chosen (diagnostics list every
##         ignored file).
## FAILED  fail closed: storage error, unsupported version, conflicting
##         generations/runs, or no valid generation among existing files.

const EnvelopeScript := preload("res://persistence/generation_envelope.gd")

enum Status { EMPTY, LOADED, FAILED }

var status: int = Status.FAILED
var envelope: EnvelopeScript = null
var path: String = ""
var errors: Array[String] = []
var diagnostics: Array[String] = []
