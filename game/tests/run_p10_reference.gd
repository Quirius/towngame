extends SceneTree
## Godot side of the P10 Chronicle reference comparison (no storage, no UI).
## Prints, in the layout of tests/reference/p10_chronicle_reference.py, the
## score table digest from P10Chronicle's own arithmetic and the three Score
## challenge routes resolved by the P10 run kind from real P4 month records
## (their saved Chronicle rows).
##
##   godot --headless --path . --script res://tests/run_p10_reference.gd
##
## Exit code 0 when every month resolved; the comparison itself is done by
## scripts/verify_p10.ps1 against the Python output.

const Chronicle := preload("res://domain/p10_chronicle.gd")
const Replay := preload("res://app/p10_replay_diagnostic.gd")

var _ok := true


func _initialize() -> void:
	var lines := PackedStringArray()
	lines.append(_table())
	_scoring("unchanged", {}, lines)
	_scoring("prepared", Replay.PREPARED, lines)
	_scoring("underfed", Replay.UNDERFED, lines)
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(0 if _ok else 1)


func _table() -> String:
	var rows := PackedStringArray()
	for people in [0, 1, 7, 40, 123]:
		for development in [0, 6, 17]:
			for food in [[0, 0], [5, 0], [0, 12], [11, 12], [12, 12], [6, 15]]:
				for heating in [[0, 0], [3, 4]]:
					for places in [0, 30, 40, 48]:
						for pressure in [-3, 0, 27, 100, 150]:
							var cover := mini(Chronicle.coverage_bp(food[0], food[1]), mini(Chronicle.coverage_bp(heating[0], heating[1]),
								Chronicle.shelter_bp(places, people)))
							var base: int = people + development if people > 0 else 0
							var value := Chronicle.points_of(base, cover, Chronicle.multiplier_bp(pressure))
							rows.append("%d,%d,%d/%d,%d/%d,%d,%d:%d,%d" % [people, development, food[0], food[1], heating[0], heating[1],
								places, pressure, cover, value])
	return "score table %d %s" % [rows.size(), "\n".join(rows).sha256_text()]


func _scoring(name: String, first: Dictionary, lines: PackedStringArray) -> void:
	var kind := Replay.make_kind("scoring")
	var slot: Variant = kind.make_initial_state()
	var errors: Array[String] = []
	for month in range(1, 7):
		if slot.is_finished():
			return
		var plan: Variant = kind.open_plan(slot, errors)
		if month == 1 and not first.is_empty() and not plan.apply_edits(first, errors):
			printerr("reference: %s plan rejected %s" % [name, errors])
			_ok = false
			return
		var step: Variant = kind.resolve(slot, plan.freeze())
		if not step.is_ok():
			printerr("reference: %s month failed %s" % [name, step.get_errors()])
			_ok = false
			return
		slot = step.get_state()
		var row: Dictionary = slot.chronicle.back()
		lines.append("scoring %s month=%d people=%d food=%d/%d heating=%d/%d homes=%d pressure=%d coverage=%d points=%d total=%d status=%s" % [
			name, month, row.population, row.food_supplied, row.food_required, row.heating_supplied, row.heating_required, row.homes,
			row.pressure, row.coverage_bp, row.points, row.total, slot.status])
