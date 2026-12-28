class_name P17Rules
extends RefCounted
## P17 Milestone cards: the month rules (owner-approved P17 scope,
## 2026-12-28). Pure and deterministic: no RNG, no storage, no UI.
## docs/P17_MILESTONE_CARDS.md is the player-facing statement; the card rules
## are domain/p17_cards.gd.
##
## A P17 month is the P16 month (P16Rules.simulate: the P15 economy with the
## run's fixed region) with every building, upgrade and technology coming
## from milestone cards instead of construction and research:
##   * no project, commission, research, scholar or Scholar's Hall: the plan's
##     commission and research choices must stay at their baseline (refused
##     otherwise), the town never holds a project, a discovery or a scholar,
##     and the action points are never spent;
##   * a claimed building is founded at once (town.works.founded counts it,
##     so the P12-P15 commission bookkeeping is untouched) and works from the
##     next Seal through the existing capacity, storage, trade, milling,
##     irrigation and infirmary rules, one upgrade per building as before;
##   * technologies are permanent deltas on the town's fixture inputs
##     (inputs_for): the saved inputs must equal the ones derived from the
##     run's claimed technologies, never a free value;
##   * automatic housing keeps its materials, idle builders and immigration
##     policy; cards only add homes (Cottage row) or improve housing costs.
## The score is P12's (no card, region or affinity bonus).
const P15 := preload("res://domain/p15_rules.gd")
const P15TownScript := preload("res://domain/p15_town.gd")
const Cards := preload("res://domain/p17_cards.gd")

const RULES_ID := "p17_cards_v1"
## P17-only balance deltas on the P15/P16 inputs ([path ..., signed delta],
## PROVISIONAL). Empty: the P16 economy unchanged until calibration (see
## docs/P17_MILESTONE_CARDS.md, Calibration).
const BALANCE := []


## The P17 inputs before any technology.
static func base_inputs() -> Dictionary:
	var inputs := P15TownScript.p15_inputs()
	for effect in BALANCE:
		apply_effect(inputs, effect)
	return inputs


## Adds the signed delta (last element) at the path (the others) of inputs;
## false (inputs unchanged) when the path is unknown or the result negative.
static func apply_effect(inputs: Dictionary, effect: Array) -> bool:
	if effect.size() < 2 or typeof(effect.back()) != TYPE_INT:
		return false
	var node: Variant = inputs
	for i in range(effect.size() - 2):
		if typeof(node) != TYPE_DICTIONARY or not (node as Dictionary).has(effect[i]):
			return false
		node = node[effect[i]]
	var leaf: Variant = effect[effect.size() - 2]
	if typeof(node) != TYPE_DICTIONARY or not (node as Dictionary).has(leaf) or typeof(node[leaf]) != TYPE_INT:
		return false
	var value: int = int(node[leaf]) + int(effect.back())
	if value < 0:
		return false
	node[leaf] = value
	return true


## The town's fixture inputs with the claimed technologies (catalogue order).
static func inputs_for(technologies: Array) -> Dictionary:
	var inputs := base_inputs()
	for id in Cards.technology_ids():
		if technologies.has(id):
			for effect in Cards.TECH_EFFECTS[id]:
				apply_effect(inputs, effect)
	return inputs


## The plan choices that P17 fixes at their baseline (no construction, no
## research, no scholars).
static func fixed_choices() -> Dictionary:
	return {
		P15.COMMISSION_PREFIX + "cover": 0, P15.COMMISSION_PREFIX + "kind": P15.NO_KIND, P15.COMMISSION_PREFIX + "priority": "normal",
		P15.COMMISSION_PREFIX + "reserve": false, P15.COMMISSION_PREFIX + "workers": 0, P15.RESEARCH_COMMISSION_ID: P15.NO_DISCOVERY,
		P15.RESEARCH_FOCUS_ID: P15.NO_DISCOVERY, P15.SCHOLAR_COVER_ID: 0, P15.SCHOLARS_ID: 0,
	}


static func forbidden_choice_errors(choices: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var fixed := fixed_choices()
	for id in fixed:
		if choices.has(id) and (typeof(choices[id]) != typeof(fixed[id]) or choices[id] != fixed[id]):
			errors.append("P17: '%s' is not a P17 command (buildings, upgrades and technologies come from milestone cards)" % id)
	return errors


## The structural P17 facts of a town: no project, research or scholar,
## every building founded (claimed from a card), no Scholar's Hall.
static func validate_town(town: Variant) -> Array[String]:
	var errors: Array[String] = []
	if not (town.projects as Array).is_empty() or int(town.next_project_seq) != 1:
		errors.append("P17 town: no construction project exists")
	var research: Dictionary = town.research
	var empty := P15.default_research()
	if research.get("active", "") != P15.NO_DISCOVERY or int(research.get("scholars", -1)) != 0 \
			or not Cards.same(research.get("discoveries", {}), empty["discoveries"]):
		errors.append("P17 town: no research, discovery or scholar exists")
	var buildings: Dictionary = town.buildings
	if int(buildings.get(P15.HALL_KIND, -1)) != 0:
		errors.append("P17 town: there is no Scholar's Hall")
	var founded: Dictionary = (town.works as Dictionary).get("founded", {})
	for kind in P15.PROJECT_KIND_IDS:
		if int(founded.get(kind, -1)) != int(buildings.get(kind, -2)):
			errors.append("P17 town: every %s comes from a milestone card" % kind)
			break
	return errors
