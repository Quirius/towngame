class_name P5State
extends RefCounted
## The slot's generation is also its Seal token. It advances across restarts.
## The town uses P4's own timeline, including the opening commission months.
const Town := preload("res://domain/p4_month_state.gd")
const Rules := preload("res://domain/p4_rules.gd")
const TITLES := {"normal": "Normal", "heating": "Heating shortage", "construction": "Construction"}

var scenario: String
var generation: int
var run_id: String
var town: Town
var objective: Dictionary
var previous: Dictionary = {}


static func start(key: String, token: int = 0) -> P5State:
	var state := P5State.new()
	state.scenario = key
	state.run_id = "p5-" + key
	state.generation = token
	state.town = Town.make_fixture()
	state.town.run_id = state.run_id
	state.objective = {"streak": 0, "status": "active", "targets": {}}
	if key != "normal":
		state.town.stocks.wood = 0
		state.town.assignments.wood = 0
		state._add_target("farm", 4)
		if key == "construction":
			state.town.assignments = {"food": 8, "wood": 2, "stone": 5}
			state._add_target("quarry", 5)
	return state


func _add_target(kind: String, workers: int) -> void:
	var id := Rules.project_id(town.next_project_seq)
	town.projects.append({"id": id, "kind": kind, "commissioned_month": town.month,
		"workers": workers, "priority": "normal", "progress": 0})
	town.next_project_seq += 1
	town.month += 1
	town.generation += 1
	objective.targets[id] = "open"


func duplicate_state() -> P5State:
	var copy := P5State.new()
	copy.scenario = scenario
	copy.run_id = run_id
	copy.generation = generation
	copy.town = town.duplicate_state()
	copy.objective = objective.duplicate(true)
	copy.previous = previous.duplicate(true)
	return copy


## Called only on a resolved month or when validating the saved transition.
static func advance(key: String, before: Dictionary, record: Dictionary) -> Dictionary:
	var result := before.duplicate(true)
	if key == "normal":
		return result
	for project in record.projects:
		if result.targets.has(project.id) and project.status in [Rules.STATUS_COMPLETED, Rules.STATUS_CANCELLED]:
			result.targets[project.id] = project.status
	if key == "heating":
		var supplied: bool = record.needs.food.unmet == 0 and record.needs.heating.unmet == 0
		result.streak = mini(3, before.streak + 1) if supplied else 0
	var statuses: Array = result.targets.values()
	if statuses.has(Rules.STATUS_CANCELLED):
		result.status = "cancelled"
	elif key == "construction" and record.migration.hardship:
		result.status = "hardship"
	elif not statuses.has("open") and (key == "construction" or result.streak == 3):
		result.status = "complete"
	return result
