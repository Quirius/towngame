class_name P9State
extends "res://domain/p8_state.gd"
## One P9 governing slot: the P8 slot (unchanged P4 town, precommitted
## calendar, Unrest, Legitimacy, political and event streams, crises) plus the
## governing policies in force, each family's eligibility month, the policy
## memory (expectations and shocks) at the opening and the policy record of
## the last sealed month (P9Policy.record_schema(); {} at an opening).
##
## State and plan are separate: the policies here are the committed ones; the
## open month's planned stances live only in the plan until its Seal.
##
## Objective {met, status}. status: active, complete (Governance only) or
## overthrown (both slots; always takes precedence). met counts, up to
## SAFE_MONTHS, the consecutive sealed Governance months that were safe and
## fully supplied (P7Politics.is_safe_supplied) with no crisis active in the
## month or at the following opening; any other month resets it to 0. The
## challenge completes at the first such month that brings met to
## SAFE_MONTHS (or keeps it there) while the treasury closes with at least
## TREASURY_GOAL Coin. Normal keeps met 0 and is endless until an overthrow.
const Policy := preload("res://domain/p9_policy.gd")
const POLICY_SETTLEMENTS := {"normal": "Normal", "governance": "Governance"}
## June 1252: 27 months after March 1250 (world pressure 27).
const GOVERNANCE_ORIGIN := 1252 * 12 + 5
const GOVERNANCE_POLITICS := {"legitimacy": 30, "unrest": 85}
## The previous lord's last decree, imposed the month before the opening:
## taxes two steps above and food support two steps below what people are
## used to, so both shocks are fresh (2 x 6). Every family may change at once.
const GOVERNANCE_POLICY := {"immigration": "closed", "rationing": "strict", "taxation": "very_high"}
const GOVERNANCE_MEMORY := {"rationing": {"expectation": 0, "shock": 12}, "taxation": {"expectation": 24, "shock": 12}}
const TREASURY_GOAL := 24

var policy: Dictionary = {}
var eligible: Dictionary = {}
var memory: Dictionary = {}
var policy_record: Dictionary = {}


## Fixed opening of a P9 slot at slot generation token.
static func establish(key: String, token: int = 0) -> P9State:
	var state := P9State.new()
	# Normal is the P8 Normal opening: March 1250, the P6 Normal spring, the
	# P7 values and both fixed streams, with the default policies.
	var base := P8State.create("normal", token)
	state.scenario = key
	state.run_id = "p9-" + key
	state.generation = token
	state.town = base.town
	state.town.run_id = state.run_id
	state.objective = {"met": 0, "status": "active"}
	state.calendar = base.calendar
	state.political = base.political
	state.crises = []
	state.policy = Policy.DEFAULTS.duplicate()
	state.memory = Policy.default_memory()
	if key == "governance":
		# 40 people (20 adults) in 12 homes with room for 8 more, two on food,
		# four on stone; one food and 15 Coin in store, no wood or stone. Summer
		# and autumn 1252 are precommitted (no heating until September).
		state.town.stocks = {"coin": 15, "food": 1, "stone": 0, "wood": 0}
		state.town.population = {"adults": 20, "children": 12, "elderly": 8}
		state.town.housing_units = 12
		state.town.assignments = {"food": 2, "stone": 4, "wood": 0}
		var summer := Climate.season_index(GOVERNANCE_ORIGIN)
		state.calendar = {"origin": GOVERNANCE_ORIGIN, "seed": 1252, "fixed": [
			{"season": summer, "outlook": "typical", "months": ["normal", "normal", "normal"]},
			{"season": summer + 1, "outlook": "typical", "months": ["normal", "normal", "normal"]},
		]}
		state.political = GOVERNANCE_POLITICS.duplicate()
		state.policy = GOVERNANCE_POLICY.duplicate()
		state.memory = GOVERNANCE_MEMORY.duplicate(true)
	state.eligible = Policy.open_eligibility(state.calendar.origin)
	state.rng = base.rng
	state.events = base.events
	return state


func duplicate_state() -> P6State:
	var copy := P9State.new()
	copy.scenario = scenario
	copy.run_id = run_id
	copy.generation = generation
	copy.town = town.duplicate_state()
	copy.calendar = calendar.duplicate(true)
	copy.objective = objective.duplicate(true)
	copy.previous = previous.duplicate(true)
	copy.political = political.duplicate(true)
	copy.rng = rng.duplicate_rng() if rng != null else null
	copy.politics = politics.duplicate(true)
	copy.crises = crises.duplicate(true)
	copy.crisis = crisis.duplicate(true)
	copy.events = events.duplicate_rng() if events != null else null
	copy.policy = policy.duplicate(true)
	copy.eligible = eligible.duplicate(true)
	copy.memory = memory.duplicate(true)
	copy.policy_record = policy_record.duplicate(true)
	return copy


## Governance starts no new crisis (its documented routes stay deterministic,
## the nine event draws are still made); Normal generates them every month.
static func allows_policy_crises(key: String) -> bool:
	return key != "governance"


## Called only on a resolved month or when validating the saved transition.
## month: the political month; during: crises the month was resolved with;
## after: crises of the following opening; coin: the closing treasury.
static func advance_policy_objective(key: String, before: Dictionary, month: Dictionary, during: Array, after: Array, coin: int) -> Dictionary:
	var result := before.duplicate(true)
	if before.status != "active":
		return result
	if month.overthrown:
		result.status = "overthrown"
		return result
	if key != "governance":
		return result
	if Politics.is_safe_supplied(month) and during.is_empty() and after.is_empty():
		result.met = mini(SAFE_MONTHS, before.met + 1)
		if result.met >= SAFE_MONTHS and coin >= TREASURY_GOAL:
			result.status = "complete"
	else:
		result.met = 0
	return result
