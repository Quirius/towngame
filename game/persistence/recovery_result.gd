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

enum Status { EMPTY, LOADED, FAILED }

var status: int = Status.FAILED
## Decoded envelope of the store's codec (GenerationEnvelope for P1,
## P2GenerationEnvelope for P2); null unless LOADED.
var envelope: Variant = null
var path: String = ""
var errors: Array[String] = []
var diagnostics: Array[String] = []
