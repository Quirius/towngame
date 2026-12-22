class_name WriteResult
extends RefCounted
## Result of GenerationStore.write_generation().
##
## COMMITTED  the generation is in a final file whose re-read text matched.
## FAILED     definitely not promoted; prior generation remains the latest.
## UNCERTAIN  promotion may have happened but could not be verified; the
##            caller must reconcile against storage before any new Seal.
## CONFLICT   a different valid file already holds this generation; fail closed.

enum Status { COMMITTED, FAILED, UNCERTAIN, CONFLICT }

var status: int = Status.FAILED
## Final file path (when known).
var path: String = ""
## Payload digest of the envelope that was (or was to be) written.
var digest: String = ""
var errors: Array[String] = []
var diagnostics: Array[String] = []


func is_committed() -> bool:
	return status == Status.COMMITTED
