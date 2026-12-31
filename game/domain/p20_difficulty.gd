class_name P20Difficulty
extends RefCounted
## P20 difficulty (docs/P20_DIFFICULTY.md): Normal (exactly P19) and Hard,
## chosen once per run before the region reveal and locked for the run, plus
## the two permanent Legacy achievements that open the Ambitions and Hard.
## Pure and deterministic; nothing here draws a random number, stores a value
## or reads a file. Every Hard number is PROVISIONAL (Stage C calibrates it).
##
## World Pressure (the P8/P12 month count since March 1250, p >= 0):
##   effective(level, p) = floor(p x PRESSURE_NUM / PRESSURE_DEN)
##     Normal 1/1 (exactly p), Hard 5/4 (p + floor(p / 4): +25 %, rounded
##     down). Computed only from the month index, never from an earlier
##     effective value, so it cannot be applied twice; monotonic in p,
##     effective(hard, p) - p = floor(p / 4) <= p / 4. Every reader of the
##     pressure (crisis chance, severity, duration, the effect fixed at a
##     crisis's start, the market's crisis price and supply, the outlook and
##     the Chronicle row) reads this one value (domain/p20_pressure.gd); the
##     P12 curves, caps and escalation steps are unchanged.
##
## Politics (Hard only; from the month's own P15 projection, before the one
## political roll):
##   rise  = max(0, Unrest after - Unrest before)
##   Unrest after += round half up(rise x 15 / 100), at most 100; when the
##     month's target is below 80 Hard never lifts Unrest into the 80+ band
##     (the safe band stays a function of the existing causes).
##   loss  = max(0, Legitimacy before + gain - Legitimacy after), i.e. what
##     the existing hardship erosion, override cost, tax and debt erosion
##     actually took this month;
##   Legitimacy after -= round half up(loss x 15 / 100), at least 0.
##   Risk is P7's risk_bp of the result: exactly 0 below Unrest 80 and at
##   most 50 %. A month without a rise or a loss is exactly P15's: no passive
##   punishment, recovery (falls and the +1 gain) untouched.
##
## Score: final = floor(base x SCORE_NUM / SCORE_DEN) of the run's Chronicle
## total (survived months only score), Normal 1/1, Hard 3/2. The P12 row
## points keep their P10 multiplier field at 1.0 (multiplier_bp 10000): the
## P10 World Pressure score multiplier and its cap have not applied since P12,
## so the Hard factor is the only multiplier. LP = floor(final / 100) +
## the fixed Ambition reward (never multiplied).
##
## Achievements (folded from the settled award ledger, never bought):
##   ambitions  an award (an eligible scored defeat) whose score alone earns
##              at least AMBITIONS_LP (5) LP: floor(score / 100) >= 5;
##   hard       an award with a completed Ambition (any family; Tier I is the
##              first tier of every family, so any completion includes it).
## Both are permanent. An award may use a gate only if an earlier award
## opened it, so neither can be earned out of order.
const Politics := preload("res://domain/p7_politics.gd")
const Crises := preload("res://domain/p12_crises.gd")
const Wire := preload("res://domain/p4_wire.gd")

const RULES_ID := "p20_difficulty_v1"
const NORMAL := "normal"
const HARD := "hard"
const PENDING := "pending"
const LEVELS: Array[String] = ["normal", "hard"]
const LABELS := {"normal": "Normal", "hard": "Hard"}
const PRESSURE_NUM := {"normal": 1, "hard": 5}
const PRESSURE_DEN := {"normal": 1, "hard": 4}
const POLITICS_PCT := {"normal": 0, "hard": 15}
const SCORE_NUM := {"normal": 1, "hard": 3}
const SCORE_DEN := {"normal": 1, "hard": 2}
const AMBITIONS_LP := 5
const GATES: Array[String] = ["ambitions", "hard"]
const GATE_LABELS := {"ambitions": "Ambitions", "hard": "Hard difficulty"}
const GATE_REQUIREMENTS := {
	"ambitions": "End a scored Normal run (overthrown, not abandoned, not practice) whose score alone earns at least 5 Legacy Points.",
	"hard": "Complete any Tier I Ambition in a scored run that ends in an overthrow.",
}
const SUMMARIES := {
	"normal": "The standard settlement: exactly the P19 rules.",
	"hard": "World Pressure builds 25 % faster and shortages, debt and harsh policy anger the town 15 % more. Score x1.5.",
}


static func is_level(level: String) -> bool:
	return LEVELS.has(level)


## The level a resolver applies: a pending difficulty plays as Normal (no
## month can be sealed while it is pending).
static func applied(level: String) -> String:
	return HARD if level == HARD else NORMAL


# --- World Pressure -------------------------------------------------------------------

@warning_ignore("integer_division")
static func effective_pressure(level: String, base: int) -> int:
	var l := applied(level)
	var p := maxi(0, base)
	return p * int(PRESSURE_NUM[l]) / int(PRESSURE_DEN[l])


## The effective World Pressure of month index.
static func pressure_at(level: String, index: int) -> int:
	return effective_pressure(level, Crises.pressure(index))


# --- Politics ---------------------------------------------------------------------------

@warning_ignore("integer_division")
static func extra_of(level: String, amount: int) -> int:
	var pct := int(POLITICS_PCT[applied(level)])
	if amount <= 0 or pct <= 0:
		return 0
	return (amount * pct + 50) / 100


## The political month after the Hard extras: {month (a copy of the P15
## projection with unrest_after, legitimacy_after and risk_bp of the level;
## no key added or removed), unrest_extra, legitimacy_extra}. Normal, and a
## Hard month without a rise or a loss, return the projection unchanged.
static func politics_of(level: String, month: Dictionary) -> Dictionary:
	var out := month.duplicate(true)
	var before_u: int = month["unrest_before"]
	var after_u: int = month["unrest_after"]
	var before_l: int = month["legitimacy_before"]
	var after_l: int = month["legitimacy_after"]
	var unrest_extra := extra_of(level, after_u - before_u)
	var legitimacy_extra := extra_of(level, before_l + int(month["legitimacy_gain"]) - after_l)
	if unrest_extra > 0:
		var raised := mini(Politics.VALUE_MAX, after_u + unrest_extra)
		if int(month["target"]) < Politics.SAFE_BELOW:
			raised = mini(raised, maxi(after_u, Politics.SAFE_BELOW - 1))
		unrest_extra = raised - after_u
		out["unrest_after"] = raised
	if legitimacy_extra > 0:
		var lowered := maxi(0, after_l - legitimacy_extra)
		legitimacy_extra = after_l - lowered
		out["legitimacy_after"] = lowered
	if unrest_extra > 0 or legitimacy_extra > 0:
		out["risk_bp"] = Politics.risk_bp(out["unrest_after"], out["legitimacy_after"])
	return {"legitimacy_extra": legitimacy_extra, "month": out, "unrest_extra": unrest_extra}


# --- Score --------------------------------------------------------------------------------

@warning_ignore("integer_division")
static func final_score(level: String, base: int) -> int:
	var l := applied(level)
	return maxi(0, base) * int(SCORE_NUM[l]) / int(SCORE_DEN[l])


## The score multiplier as basis points (10000 Normal, 15000 Hard).
@warning_ignore("integer_division")
static func score_bp(level: String) -> int:
	var l := applied(level)
	return 10000 * int(SCORE_NUM[l]) / int(SCORE_DEN[l])


# --- Run block --------------------------------------------------------------------------

## The founding snapshot of the achievements (what the verified profile had
## opened when the run was founded).
static func gates_schema() -> Dictionary:
	return {"ambitions": "bool", "hard": "bool"}


## level normal|hard|pending (pending only while Hard was open at founding);
## unlocked: the founding gate snapshot.
static func block_schema() -> Dictionary:
	return {"level": "id", "rules": "id", "unlocked": gates_schema()}


static func event_schema() -> Dictionary:
	return {"action": "id", "generation": "nat", "level": "id"}


static func closed_gates() -> Dictionary:
	return {"ambitions": false, "hard": false}


static func open_gates() -> Dictionary:
	return {"ambitions": true, "hard": true}


## The gates of input (missing: closed); {} when Hard is open without the
## Ambitions (impossible from a genuine ledger).
static func normal_gates(input: Dictionary) -> Dictionary:
	var out := {"ambitions": bool(input.get("ambitions", false)), "hard": bool(input.get("hard", false))}
	if out["hard"] and not out["ambitions"]:
		return {}
	return out


## The block of a founding: pending when Hard is open, else Normal at once.
static func open_block(gates: Dictionary) -> Dictionary:
	return {"level": PENDING if bool(gates["hard"]) else NORMAL, "rules": RULES_ID, "unlocked": gates.duplicate()}


static func is_pending(block: Dictionary) -> bool:
	return str(block.get("level", "")) == PENDING


## 1 once the difficulty was decided by its own commit, else 0 (a run
## founded with Hard locked is Normal from its opening, with no commit).
static func commits(block: Dictionary) -> int:
	return 1 if bool(block["unlocked"]["hard"]) and not is_pending(block) else 0


static func validate_block(block: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(block, block_schema(), "difficulty", errors)) == TYPE_NIL:
		return errors
	var b: Dictionary = block
	if b["rules"] != RULES_ID:
		errors.append("difficulty: unknown rules '%s'" % b["rules"])
		return errors
	if normal_gates(b["unlocked"]).is_empty():
		errors.append("difficulty: Hard cannot be open without the Ambitions")
		return errors
	var level: String = b["level"]
	if not is_level(level) and level != PENDING:
		errors.append("difficulty: unknown level '%s'" % level)
		return errors
	if not bool(b["unlocked"]["hard"]) and level != NORMAL:
		errors.append("difficulty: Hard was not unlocked when this run was founded")
	return errors


## The block after the one decision; {} with errors when it is not allowed.
static func decide(block: Dictionary, action: String, level: String, errors: Array[String]) -> Dictionary:
	if not is_pending(block):
		errors.append("difficulty: this run's difficulty is already decided")
		return {}
	if action != "choose":
		errors.append("difficulty: unknown action '%s'" % action)
		return {}
	if not is_level(level):
		errors.append("difficulty: unknown difficulty '%s'" % level)
		return {}
	if level == HARD and not bool(block["unlocked"]["hard"]):
		errors.append("difficulty: Hard is locked")
		return {}
	var out := block.duplicate(true)
	out["level"] = level
	return out


# --- Achievements --------------------------------------------------------------------------

## Achievements of a fresh ledger: {ambitions, ambitions_by, hard, hard_by}
## (by: the run number of the award that opened it, 0 while closed).
static func no_achievements() -> Dictionary:
	return {"ambitions": false, "ambitions_by": 0, "hard": false, "hard_by": 0}


static func achievements_schema() -> Dictionary:
	return {"ambitions": "bool", "ambitions_by": "nat", "hard": "bool", "hard_by": "nat"}


static func gates_of(achievements: Dictionary) -> Dictionary:
	return {"ambitions": bool(achievements.get("ambitions", false)), "hard": bool(achievements.get("hard", false))}


## Why an award with score, ambition and level may not be folded on top of
## achievements ("" when it may).
static func award_blocker(achievements: Dictionary, level: String, ambition: String) -> String:
	if not is_level(level):
		return "unknown difficulty"
	if level == HARD and not bool(achievements["hard"]):
		return "a Hard run before Hard was unlocked"
	if ambition != "none" and not bool(achievements["ambitions"]):
		return "an Ambition before the Ambitions were unlocked"
	return ""


## The achievements after an award of run serial with score_lp LP from its
## score and a completed ambition (or "none").
static func achievements_after(achievements: Dictionary, serial: int, score_lp: int, ambition: String) -> Dictionary:
	var out := achievements.duplicate()
	if not bool(out["ambitions"]) and score_lp >= AMBITIONS_LP:
		out["ambitions"] = true
		out["ambitions_by"] = serial
	if not bool(out["hard"]) and ambition != "none":
		out["hard"] = true
		out["hard_by"] = serial
	return out


## The Legacy Achievements view: one entry per gate {id, label, unlocked, by,
## requirement}.
static func achievements_view(achievements: Dictionary) -> Array:
	var out := []
	for g in GATES:
		out.append({"id": g, "label": GATE_LABELS[g], "unlocked": bool(achievements.get(g, false)), "by": int(achievements.get(g + "_by", 0)),
			"requirement": GATE_REQUIREMENTS[g]})
	return out


# --- Views ------------------------------------------------------------------------------------

## The difficulty choice of a founding (Normal and Hard; offered only while
## the decision is pending, so a locked Hard is never shown).
@warning_ignore("integer_division")
static func options() -> Array:
	var out := []
	for l in LEVELS:
		out.append({"level": l, "label": LABELS[l], "summary": SUMMARIES[l], "pressure_pct": 100 * int(PRESSURE_NUM[l]) / int(PRESSURE_DEN[l]),
			"politics_pct": 100 + int(POLITICS_PCT[l]), "score_bp": score_bp(l)})
	return out
