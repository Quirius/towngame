extends SceneTree
## Godot side of the P4 replay comparison (no storage, no UI): runs
## P4ReplayDiagnostic and prints the coverage counts, the canonical final
## state JSON and its SHA-256 in the same layout as
## tests/reference/p4_replay_reference.py, for an external comparison.
##
##   godot --headless --path . --script res://tests/run_p4_replay.gd
##
## Exit code 0 when all 100 months resolved (and, once pinned, the digest
## matches the pin); 1 otherwise. It never claims a match by itself while the
## pin is empty.

const ReplayScript := preload("res://app/p4_replay_diagnostic.gd")


func _initialize() -> void:
	var result := ReplayScript.run()
	var coverage: Dictionary = result["coverage"]
	var parts := PackedStringArray()
	for key in coverage:
		parts.append("%s %d" % [key, coverage[key]])
	print("months: %d" % result["months"])
	print("coverage: " + ", ".join(parts))
	print(result["state"].to_json_text())
	print(result["sha256"])
	for error in result["errors"]:
		printerr("replay error: " + str(error))
	var status := "PENDING (not pinned; compare with the Python reference)"
	if result["pinned"]:
		status = "MATCH" if result["ok"] else "MISMATCH (expected %s)" % result["expected"]
	print("P4 replay diagnostic: " + status)
	var passed: bool = result["complete"] and (not result["pinned"] or result["ok"])
	quit(0 if passed else 1)
