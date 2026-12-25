class_name P9Policy
extends RefCounted
## P9 governing policies (owner-approved P9 packet, 2026-12-25 02:10 CET).
## Pure and deterministic: no storage, no clock, no UI, no randomness. Every
## value is PROVISIONAL, to be tuned in play; docs/P9_GOVERNING_POLICIES.md
## is the player-facing statement of the same rules.
##
## Three policy families with discrete stances, all free (no AP):
##   taxation    very_low, low, normal, high, very_high
##   rationing   full, cautious, strict
##   immigration closed, controlled, welcoming
## Defaults normal / full / controlled. A stance planned for a month applies
## to that month's resolution; it is committed only by that month's Seal.
##
## Effects are P4 policy modifiers (P4Rules.POLICY_MODIFIER_KEYS) applied by
## the shared P4 simulation, so stocks, households, migration and the P7
## politics follow from the real month:
##   taxation   coin background = fixture flow + TAX_COIN[stance] - TAX_COIN.normal
##              (the fixture's 3 gives exactly 1/2/3/5/7 Coin a month), and the
##              household food and heating top-up need x TOPUP_PCT[stance]
##              (80/90/100/110/120 %) before the single ceiling. Higher tax
##              moves household means into the Coin abstraction, so households
##              need more from the stockpile; no other Coin appears.
##   rationing  food provided from the stockpile is capped at
##              floor(food need x RATION_PCT[stance] / 100) (100/75/50 %).
##              The need stays the true requirement, so the withheld share is
##              unmet food for hardship, migration and politics. Wood and
##              heating are never rationed. Households keep their place in the
##              allocation order; withheld food simply stays in the store.
##   immigration monthly immigration limit = floor(fixture limit x
##              IMMIGRATION_PCT[stance] / 100) (0/100/200 %: 0/3/6 with the
##              fixture), still only into spare homes after a fully met month.
##              Emigration is unchanged.
##
## Cooldown. Each family has its own saved eligibility month index. A family
## whose planned stance differs from the committed one may be planned only
## when the open month index >= eligible; sealing such a change in month m
## sets eligible = m + COOLDOWN_MONTHS (so a change in March can next be
## changed in June). Planning back to the committed stance is always allowed,
## and nothing locks before the Seal. Several families may change in the same
## month.
##
## Expectations and transition shock (taxation and rationing only; immigration
## has none). Each graded family has a severity index (tax 0..4, normal 2;
## rationing 0..2, full 0), a saved expectation in 1/STEP stance steps and a
## saved shock. At the Seal of a month with opening expectation e and shock k,
## committed stance before b and planned stance p:
##   current  = STEP x severity(p)
##   shock    = min(SHOCK_MAX, k + SHOCK_PER_STEP x (sev(p) - sev(b)))  if worse
##              max(0, k - SHOCK_PER_STEP x (sev(b) - sev(p)))         if better
##              k                                                       otherwise
##   gap      = max(0, current - e)
##   grievance = floor(gap / GAP_DIVISOR) + shock
##   e'       = e moved one unit toward current (one step adapts in 12 months)
##   k'       = max(0, shock - SHOCK_DECAY)
## The month's grievance is taxation + rationing. It only raises the P7
## pressure target: target = min(100, hardship target + grievance). Unrest
## still moves toward the target by at most +10 / -6 and the overthrow risk
## and its single roll are P7's unchanged. A lighter stance than people expect
## gives no grievance and no bonus. Legitimacy is never touched directly.

const WireScript := preload("res://domain/p4_wire.gd")
const Politics := preload("res://domain/p7_politics.gd")
const Climate := preload("res://domain/p6_climate.gd")
const P3Rules := preload("res://domain/p3_rules.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")

## Display order; dictionaries are keyed by family and serialised sorted.
const FAMILIES: Array[String] = ["taxation", "rationing", "immigration"]
const GRADED: Array[String] = ["taxation", "rationing"]
const STANCES := {
	"taxation": ["very_low", "low", "normal", "high", "very_high"],
	"rationing": ["full", "cautious", "strict"],
	"immigration": ["closed", "controlled", "welcoming"],
}
const DEFAULTS := {"immigration": "controlled", "rationing": "full", "taxation": "normal"}
const FAMILY_LABELS := {"taxation": "Taxation", "rationing": "Rationing", "immigration": "Immigration"}
const STANCE_LABELS := {
	"very_low": "Very low", "low": "Low", "normal": "Normal", "high": "High", "very_high": "Very high",
	"full": "Full", "cautious": "Cautious", "strict": "Strict",
	"closed": "Closed", "controlled": "Controlled", "welcoming": "Welcoming",
}
const TAX_COIN := {"very_low": 1, "low": 2, "normal": 3, "high": 5, "very_high": 7}
const TOPUP_PCT := {"very_low": 80, "low": 90, "normal": 100, "high": 110, "very_high": 120}
const RATION_PCT := {"full": 100, "cautious": 75, "strict": 50}
const IMMIGRATION_PCT := {"closed": 0, "controlled": 100, "welcoming": 200}
const CHOICE_PREFIX := "policy_"
const SUBPAGE := "governance"
const COOLDOWN_MONTHS := 3
const STEP := 12
const SHOCK_PER_STEP := 6
const SHOCK_MAX := 24
const SHOCK_DECAY := 2
const GAP_DIVISOR := 3


# --- Schemas --------------------------------------------------------------------

static func stances_schema() -> Dictionary:
	return {"immigration": "id", "rationing": "id", "taxation": "id"}


static func eligible_schema() -> Dictionary:
	return {"immigration": "nat", "rationing": "nat", "taxation": "nat"}


static func memory_schema() -> Dictionary:
	return {"rationing": {"expectation": "nat", "shock": "nat"}, "taxation": {"expectation": "nat", "shock": "nat"}}


## One graded family of one sealed month.
static func family_schema() -> Dictionary:
	return {
		"current": "nat", "expectation": "nat", "expectation_after": "nat", "gap": "nat", "grievance": "nat",
		"improved": "nat", "shock": "nat", "shock_after": "nat", "shock_before": "nat", "worsened": "nat",
	}


## Policy record of one sealed month (transition()).
static func record_schema() -> Dictionary:
	return {
		"before": stances_schema(), "changed": "id_set", "eligible_after": eligible_schema(),
		"eligible_before": eligible_schema(), "grievance": "nat", "index": "nat", "plan": stances_schema(),
		"rationing": family_schema(), "taxation": family_schema(),
	}


# --- Stances --------------------------------------------------------------------

static func choice_id(family: String) -> String:
	return CHOICE_PREFIX + family


static func is_choice(id: Variant) -> bool:
	return typeof(id) == TYPE_STRING and (id as String).begins_with(CHOICE_PREFIX) and FAMILIES.has((id as String).substr(CHOICE_PREFIX.length()))


static func family_of(id: String) -> String:
	return id.substr(CHOICE_PREFIX.length())


static func severity(family: String, stance: String) -> int:
	return (STANCES[family] as Array).find(stance)


static func default_memory() -> Dictionary:
	return {
		"rationing": {"expectation": STEP * severity("rationing", DEFAULTS.rationing), "shock": 0},
		"taxation": {"expectation": STEP * severity("taxation", DEFAULTS.taxation), "shock": 0},
	}


## Every family available from month index origin.
static func open_eligibility(origin: int) -> Dictionary:
	return {"immigration": origin, "rationing": origin, "taxation": origin}


static func validate_stances(stances: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(stances, stances_schema(), "policy", errors)) == TYPE_NIL:
		return errors
	for family in FAMILIES:
		if not (STANCES[family] as Array).has(stances[family]):
			errors.append("policy.%s: unknown stance '%s'" % [family, stances[family]])
	return errors


static func validate_memory(memory: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(memory, memory_schema(), "memory", errors)) == TYPE_NIL:
		return errors
	for family in GRADED:
		var top: int = STEP * ((STANCES[family] as Array).size() - 1)
		if memory[family].expectation > top:
			errors.append("memory.%s.expectation: above %d" % [family, top])
		if memory[family].shock > SHOCK_MAX:
			errors.append("memory.%s.shock: above %d" % [family, SHOCK_MAX])
	return errors


## Saved eligibility at the opening of month index: from origin up to the
## latest a change sealed in the previous month can set.
static func validate_eligible(eligible: Variant, index: int, origin: int) -> Array[String]:
	var errors: Array[String] = []
	if typeof(WireScript.to_wire(eligible, eligible_schema(), "eligible", errors)) == TYPE_NIL:
		return errors
	for family in FAMILIES:
		if eligible[family] < origin or eligible[family] > index + COOLDOWN_MONTHS - 1:
			errors.append("eligible.%s: outside %d..%d" % [family, origin, index + COOLDOWN_MONTHS - 1])
	return errors


static func is_available(eligible: Dictionary, family: String, index: int) -> bool:
	return index >= eligible[family]


## "September 1252" of a month index.
static func date_text(index: int) -> String:
	return "%s %d" % [Climate.MONTH_NAMES[Climate.month_of_year(index) - 1], Climate.year_of(index)]


## Problems of planning stance for family in month index (empty = allowed).
static func choice_errors(family: String, stance: Variant, committed: Dictionary, eligible: Dictionary, index: int) -> Array[String]:
	var errors: Array[String] = []
	if not FAMILIES.has(family) or typeof(stance) != TYPE_STRING or not (STANCES[family] as Array).has(stance):
		errors.append("plan: invalid value for '%s'" % choice_id(family))
	elif stance != committed[family] and not is_available(eligible, family, index):
		errors.append("%s can change again from %s; it stays %s until then." % [FAMILY_LABELS[family], date_text(eligible[family]),
			STANCE_LABELS[committed[family]]])
	return errors


## Problems of a whole planned stance set (Seal-time check from the baseline).
static func plan_errors(committed: Dictionary, eligible: Dictionary, index: int, planned: Variant) -> Array[String]:
	var errors := validate_stances(planned)
	if not errors.is_empty():
		return errors
	for family in FAMILIES:
		errors.append_array(choice_errors(family, planned[family], committed, eligible, index))
	return errors


# --- Modifiers ------------------------------------------------------------------

## P4 policy modifiers of a month: its crisis modifiers (P8Crises.modifiers)
## plus the effects of the planned stances. Neutral at normal / full /
## controlled.
static func modifiers(crisis_modifiers: Dictionary, stances: Dictionary) -> Dictionary:
	var out := crisis_modifiers.duplicate()
	out["coin_flow_delta"] = TAX_COIN[stances.taxation] - TAX_COIN.normal
	out["topup_pct"] = TOPUP_PCT[stances.taxation]
	out["ration_pct"] = RATION_PCT[stances.rationing]
	out["immigration_pct"] = IMMIGRATION_PCT[stances.immigration]
	return out


# --- Seal transition ------------------------------------------------------------

@warning_ignore("integer_division")
static func _family_step(family: String, before: String, planned: String, memory: Dictionary) -> Dictionary:
	var earlier := severity(family, before)
	var later := severity(family, planned)
	var expectation: int = memory.expectation
	var opening_shock: int = memory.shock
	var shock := opening_shock
	if later > earlier:
		shock = mini(SHOCK_MAX, opening_shock + SHOCK_PER_STEP * (later - earlier))
	elif later < earlier:
		shock = maxi(0, opening_shock - SHOCK_PER_STEP * (earlier - later))
	var current := STEP * later
	var gap := maxi(0, current - expectation)
	return {
		"current": current, "expectation": expectation, "expectation_after": expectation + signi(current - expectation),
		"gap": gap, "grievance": gap / GAP_DIVISOR + shock, "improved": maxi(0, earlier - later), "shock": shock,
		"shock_after": maxi(0, shock - SHOCK_DECAY), "shock_before": opening_shock, "worsened": maxi(0, later - earlier),
	}


## The policy part of a month at index (record_schema()): the stances in
## force before and planned, the families changed, eligibility before and
## after, and per graded family the expectation, gap, shock and grievance.
## Inputs must be valid; the same function serves the forecast, the Seal and
## the saved-file check.
static func transition(before: Dictionary, eligible: Dictionary, memory: Dictionary, planned: Dictionary, index: int) -> Dictionary:
	var changed := []
	var after := eligible.duplicate()
	for family in ["immigration", "rationing", "taxation"]:
		if planned[family] != before[family]:
			changed.append(family)
			after[family] = index + COOLDOWN_MONTHS
	var record := {
		"before": before.duplicate(), "changed": changed, "eligible_after": after, "eligible_before": eligible.duplicate(),
		"index": index, "plan": planned.duplicate(),
	}
	var grievance := 0
	for family in GRADED:
		record[family] = _family_step(family, before[family], planned[family], memory[family])
		grievance += record[family].grievance
	record["grievance"] = grievance
	return record


static func memory_before(record: Dictionary) -> Dictionary:
	var out := {}
	for family in GRADED:
		out[family] = {"expectation": record[family].expectation, "shock": record[family].shock_before}
	return out


static func memory_after(record: Dictionary) -> Dictionary:
	var out := {}
	for family in GRADED:
		out[family] = {"expectation": record[family].expectation_after, "shock": record[family].shock_after}
	return out


# --- Politics -------------------------------------------------------------------

## P7 political month (P7Politics.record_schema()) with the policy grievance
## added to the pressure target: target = min(100, hardship target +
## grievance), Unrest and the overthrow risk recomputed from it. Legitimacy is
## unchanged. grievance 0 is exactly P7Politics.project().
static func project_politics(before: Dictionary, record: Dictionary, grievance: int) -> Dictionary:
	var month := Politics.project(before, record)
	if grievance <= 0:
		return month
	month.target = mini(Politics.VALUE_MAX, month.target + grievance)
	month.unrest_after = Politics.step_unrest(before.unrest, month.target)
	month.risk_bp = Politics.risk_bp(month.unrest_after, month.legitimacy_after)
	return month


## project_politics() plus the month's single roll from rng (advanced).
static func resolve_politics(before: Dictionary, record: Dictionary, grievance: int, rng: RngScript) -> Dictionary:
	var month := project_politics(before, record, grievance)
	month.roll = Politics.draw_roll(rng)
	month.overthrown = month.roll < month.risk_bp
	return month


## The pieces of a month's pressure target, kept apart for the player:
## actual hardship (P7), taxation and rationing grievance, and the target.
static func breakdown(before: Dictionary, record: Dictionary, policy: Dictionary) -> Dictionary:
	var hardship: int = Politics.project(before, record).target
	return {
		"hardship_target": hardship, "grievance": policy.grievance, "rationing": (policy.rationing as Dictionary).duplicate(),
		"target": mini(Politics.VALUE_MAX, hardship + policy.grievance), "taxation": (policy.taxation as Dictionary).duplicate(),
	}


# --- Views ----------------------------------------------------------------------

## Exact policy effects in one month record (forecast or sealed) resolved with
## stances: Coin from taxation, food and heating top-up need against the
## Normal need, the food cap and the separate withheld / override / physical
## shortfalls, and the immigration limit with the actual migration.
## crisis_modifiers are the month's P8 modifiers. {} for an invalid record.
@warning_ignore("integer_division")
static func effects(record: Dictionary, stances: Dictionary, inputs: Dictionary, crisis_modifiers: Dictionary) -> Dictionary:
	if record.is_empty() or crisis_modifiers.is_empty() or not validate_stances(stances).is_empty():
		return {}
	var food: Dictionary = record.needs.food
	var heating: Dictionary = record.needs.heating
	var migration: Dictionary = record.migration
	var people: int = migration.total_before
	var cap: int = food.required * RATION_PCT[stances.rationing] / 100
	var override: int = food.diverted_by_override
	var limit: int = inputs.immigration_max_per_month * IMMIGRATION_PCT[stances.immigration] / 100
	return {
		"taxation": stances.taxation, "rationing": stances.rationing, "immigration": stances.immigration,
		"coin": TAX_COIN[stances.taxation], "coin_normal": TAX_COIN.normal, "coin_background": record.ledger.coin.background_applied,
		"topup_pct": TOPUP_PCT[stances.taxation],
		"food_required": food.required, "food_normal": P3Rules.ceil_div(people * inputs.need_per_100_people.food, 100),
		"heating_required": heating.required,
		"heating_normal": P3Rules.ceil_div(people * inputs.need_per_100_people.heating * crisis_modifiers.heating_need_pct, 10000),
		"ration_pct": RATION_PCT[stances.rationing], "food_cap": cap, "food_supplied": food.supplied,
		"food_withheld": food.required - cap, "food_override": override, "food_physical": cap - food.supplied - override,
		"food_unmet": food.unmet, "immigration_pct": IMMIGRATION_PCT[stances.immigration], "immigration_limit": limit,
		"immigrants": migration.immigrants, "emigrants": migration.emigrants, "spare": migration.spare_capacity,
	}


## One family's options for the Governance tab: committed and planned
## stance, whether a change is allowed now, the exact next eligible month and
## each stance's label and plain effect.
static func family_view(family: String, committed: Dictionary, planned: Dictionary, eligible: Dictionary, index: int) -> Dictionary:
	var options := []
	for stance in STANCES[family]:
		options.append({"id": stance, "label": STANCE_LABELS[stance], "effect": stance_effect(family, stance),
			"allowed": stance == committed[family] or is_available(eligible, family, index)})
	var available := is_available(eligible, family, index)
	var changing: bool = planned[family] != committed[family]
	return {
		"family": family, "label": FAMILY_LABELS[family], "committed": committed[family], "planned": planned[family],
		"changing": changing, "available": available, "eligible": eligible[family],
		"next_change": index + COOLDOWN_MONTHS if changing else (index if available else eligible[family]),
		"options": options,
	}


static func stance_effect(family: String, stance: String) -> String:
	match family:
		"taxation":
			return "%d Coin a month; household food and heating top-ups %d%%" % [TAX_COIN[stance], TOPUP_PCT[stance]]
		"rationing":
			return "Store gives %d%% of the food households need" % RATION_PCT[stance]
		_:
			return "Up to %d%% of the usual newcomers into spare homes" % IMMIGRATION_PCT[stance]
