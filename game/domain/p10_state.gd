class_name P10State
extends "res://domain/p9_state.gd"
## One P10 slot: an unchanged P9 slot (the nested P9 settlement it resolves
## and saves as its own canonical version 9 content) plus the run it belongs
## to and that run's Chronicle and score.
##
## The P9 fields keep their P9 meaning; scenario is the nested P9 settlement
## ("normal" for Normal, "governance" for the Score challenge). P10 adds:
##   slot_key  P10 slot ("normal" or "scoring")
##   serial    run number in this slot (1, 2, ...): a new run takes the next
##             one, so run ids stay distinct across restarts; never feeds
##             the simulation, its streams or its outcomes
##   started   slot generation at which this run opened
##   status    P10Chronicle.STATUSES[slot_key]
##   total     exact score of the run
##   chronicle one P10Chronicle row per sealed month (bounded, see folded)
##   folded    P10Chronicle.folded_schema() of the oldest folded months
const Chronicle := preload("res://domain/p10_chronicle.gd")
const P3Rules := preload("res://domain/p3_rules.gd")
const P10_SLOTS := {"normal": "Normal", "scoring": "Score challenge"}
const NESTED := {"normal": "normal", "scoring": "governance"}
const SERIAL_MAX := 999999
const RECORD_PREFIX := "normal_run_"

var slot_key: String = "normal"
var serial: int = 1
var started: int = 0
var status: String = "active"
var total: int = 0
var chronicle: Array = []
var folded: Dictionary = {}


## Fixed opening of run number run_serial of slot key at slot generation token.
static func begin(key: String, token: int = 0, run_serial: int = 1) -> P10State:
	var state := P10State.new()
	state._copy_from(P9State.establish(NESTED[key], token))
	state.slot_key = key
	state.serial = run_serial
	state.started = token
	state.status = "active"
	state.total = 0
	state.chronicle = []
	state.folded = Chronicle.empty_folded()
	return state


## P10 slot around a decoded P9 slot (fields deep-copied).
static func wrap(nested: P9State, key: String, run_serial: int, run_started: int) -> P10State:
	var state := P10State.new()
	state._copy_from(nested)
	state.slot_key = key
	state.serial = run_serial
	state.started = run_started
	state.folded = Chronicle.empty_folded()
	return state


func _copy_from(other: P9State) -> void:
	scenario = other.scenario
	run_id = other.run_id
	generation = other.generation
	town = other.town.duplicate_state()
	calendar = other.calendar.duplicate(true)
	objective = other.objective.duplicate(true)
	previous = other.previous.duplicate(true)
	political = other.political.duplicate(true)
	rng = other.rng.duplicate_rng() if other.rng != null else null
	politics = other.politics.duplicate(true)
	crises = other.crises.duplicate(true)
	crisis = other.crisis.duplicate(true)
	events = other.events.duplicate_rng() if other.events != null else null
	policy = other.policy.duplicate(true)
	eligible = other.eligible.duplicate(true)
	memory = other.memory.duplicate(true)
	policy_record = other.policy_record.duplicate(true)


func duplicate_state() -> P6State:
	var copy := P10State.new()
	copy._copy_from(self)
	copy.slot_key = slot_key
	copy.serial = serial
	copy.started = started
	copy.status = status
	copy.total = total
	copy.chronicle = chronicle.duplicate(true)
	copy.folded = folded.duplicate(true)
	return copy


## Stable id of this run, distinct across restarts of the slot ("normal_run_000003").
func run_name() -> String:
	return run_name_of(slot_key, serial)


static func run_name_of(key: String, run_serial: int) -> String:
	return ("%s%06d" % [RECORD_PREFIX, run_serial]) if key == "normal" else ("scoring_run_%06d" % run_serial)


## Months sealed in this run (folded ones included).
func sealed_months() -> int:
	return chronicle.size() + int(folded.get("months", 0))


## The fixed opening facts the first Chronicle row must start from.
func opening_facts() -> Dictionary:
	var first := P9State.establish(NESTED[slot_key])
	var inputs: Dictionary = first.town.fixture_inputs
	return {
		"development": Chronicle.development(first.town.buildings, inputs), "generation": started,
		"homes": first.town.housing_units * int(inputs.residents_per_unit), "index": first.calendar.origin,
		"population": P3Rules.population_total(first.town.population), "stocks": first.town.stocks.duplicate(),
	}


func is_finished() -> bool:
	return Chronicle.is_terminal_status(status)
