extends SceneTree
## Godot side of the P7 political reference comparison (no storage, no UI).
## Prints, in the layout of tests/reference/p7_politics_reference.py, the risk
## table digest, the first rolls of the fixed political stream and both
## Political crisis routes resolved by the P7 run kind on the real P4 months.
##
##   godot --headless --path . --script res://tests/run_p7_reference.gd
##
## Exit code 0 when both routes resolved; the comparison itself is done by
## scripts/verify_p7.ps1 against the Python output.

const Politics := preload("res://domain/p7_politics.gd")
const Slot := preload("res://domain/p7_state.gd")
const Kind := preload("res://app/p7_run_kind.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const PREPARED := {"assign_food": 10, "assign_stone": 0, "assign_wood": 6}


func _initialize() -> void:
	var table := PackedStringArray()
	for unrest in 101:
		for legitimacy in 101:
			table.append("%d,%d,%d" % [unrest, legitimacy, Politics.risk_bp(unrest, legitimacy)])
	var rng := RngScript.from_seed(Slot.POLITICAL_SEED, Slot.POLITICAL_STREAM)
	var rolls := PackedStringArray()
	for i in 6:
		rolls.append(str(Politics.draw_roll(rng)))
	var lines := PackedStringArray(["risk table " + "\n".join(table).sha256_text(), "rolls " + ",".join(rolls)])
	var ok := _route("prepared", PREPARED, lines) and _route("unchanged", {}, lines)
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0 if ok else 1)


func _route(name: String, first: Dictionary, lines: PackedStringArray) -> bool:
	var kind := Kind.new("crisis")
	var slot: Slot = kind.make_initial_state()
	var errors: Array[String] = []
	for i in 24:
		if slot.objective.status != "active":
			return true
		var plan: Variant = kind.open_plan(slot, errors)
		if i == 0 and not first.is_empty() and not plan.apply_edits(first, errors):
			printerr("reference: %s plan rejected %s" % [name, errors])
			return false
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			printerr("reference: %s month failed %s" % [name, step.get_errors()])
			return false
		slot = step.get_state()
		var month: Dictionary = slot.politics
		lines.append("%s month=%d unrest=%d legitimacy=%d risk=%d roll=%d overthrown=%s met=%d status=%s" % [
			name, i + 1, month.unrest_after, month.legitimacy_after, month.risk_bp, month.roll,
			"true" if month.overthrown else "false", slot.objective.met, slot.objective.status])
	return slot.objective.status != "active"
