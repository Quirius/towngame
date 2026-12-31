class_name P19Ambitions
extends RefCounted
## P19 Ambitions (docs/P19_AMBITIONS.md): one optional run goal, chosen once
## after the region reveal and before the first milestone card, irrevocable
## for the run. Pure and deterministic; nothing here draws a random number,
## changes a stock, a price, a score, a card or a monthly stream.
##
## Families (each three tiers; exact provisional targets in TARGETS):
##   thriving        a streak of fully supplied survived months (P12
##                   "supplied": food and heating met, no overcrowding) with
##                   at least `residents` residents at the month's opening;
##   local           a streak of fully supplied survived months with at least
##                   `worked` job workers at work (P12 "worked": healthy staff
##                   plus cover) and no goods imported (Food, Stone, Wood and
##                   Planks bought = 0; exports are allowed);
##   trade           cumulative net Market Coin (Coin earned by all exports,
##                   Planks included, less Coin paid for all imports) of the
##                   survived months reaches `coin`; a month that is not fully
##                   supplied counts only its loss (never a gain), so selling
##                   the town's needs never builds the total; buying to sell
##                   again pays the import price first (no round-trip gain);
##   specialization  a streak of fully supplied survived months sealed while
##                   the P18 Primary specialization stands at `tier` or above
##                   (I = 4, II = 7, III = 10 points; the tier in force at a
##                   Seal is the one after every card claimed in that month).
## A streak breaks on any survived month that does not qualify. An overthrown
## month never counts. Progress is measured only over survived sealed months
## and is a pure function of the canonical history: the Chronicle rows and the
## card history of the slot (plus a carry of rows folded out of the
## Chronicle after 240 months). Once a target is met it is complete (secured)
## and nothing later changes it; progress stops at that month.
##
## Unlocks: Tier I of every family is open; completing tier t of a family on
## an eligible scored Normal defeat permanently opens tier t + 1 (at most III)
## of that family. Rewards: REWARD_LP[t - 1] (+1/+2/+3 LP, provisional), in
## addition to floor(score / 100), once per run record.
const Wire := preload("res://domain/p4_wire.gd")
const Spec := preload("res://domain/p18_specialization.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Market := preload("res://domain/p13_market.gd")

const RULES_ID := "p19_ambition_v1"
const FAMILIES: Array[String] = ["thriving", "local", "trade", "specialization"]
const STREAK_FAMILIES: Array[String] = ["thriving", "local", "specialization"]
const NONE := "none"
const STATUSES: Array[String] = ["pending", "chosen", "declined"]
const ACTIONS: Array[String] = ["choose", "decline"]
const MAX_TIER := 3
const REWARD_LP: Array[int] = [1, 2, 3]
## Exact provisional targets (one home: this table; calibrated in Stage C).
const TARGETS := {
	"thriving": [{"months": 6, "residents": 60}, {"months": 9, "residents": 100}, {"months": 12, "residents": 150}],
	"local": [{"months": 6, "worked": 30}, {"months": 9, "worked": 45}, {"months": 9, "worked": 65}],
	"trade": [{"coin": 150}, {"coin": 200}, {"coin": 350}],
	"specialization": [{"months": 6, "tier": 1}, {"months": 6, "tier": 2}, {"months": 6, "tier": 3}],
}
const LABELS := {"thriving": "Thriving population", "local": "Sustained local production", "trade": "Profitable net trade",
	"specialization": "Recognized specialization", "none": "No Ambition"}
const TIER_LABELS: Array[String] = ["I", "II", "III"]
const SUMMARIES := {
	"thriving": "Grow and keep a well-supplied town.",
	"local": "Feed, heat and build from your own work, without buying goods.",
	"trade": "Sell more than you buy at the Regional Market.",
	"specialization": "Commit to one economic identity and hold it.",
}
## The visible trade-off of each family (shown on the selection card).
const TRADEOFFS := {
	"thriving": "Growth raises food, heating and homes needs; one short month restarts the streak.",
	"local": "Any import breaks the streak, even in a crisis; idle or sick workers do not count.",
	"trade": "Months that are not fully supplied add no profit; imports and crisis prices cut the total.",
	"specialization": "Needs four cards of one identity first; other identities stay open but do not count.",
}
## What each family depends on (regional coefficients relevant to it).
const DEPENDS := {
	"thriving": ["food", "wood"], "local": ["food", "stone", "wood"], "trade": ["trade"], "specialization": ["affinities"],
}


# --- Schemas ----------------------------------------------------------------------

static func progress_schema() -> Dictionary:
	return {"best": "int", "complete_month": "nat", "months": "nat", "value": "int"}


static func unlocked_schema() -> Dictionary:
	var out := {}
	for f in FAMILIES:
		out[f] = "nat"
	return out


## status pending|chosen|declined; family (none unless chosen); tier (0
## unless chosen); unlocked: the tiers open at founding (the verified profile
## snapshot); carry: the progress of the rows folded out of the Chronicle.
static func block_schema() -> Dictionary:
	return {"carry": progress_schema(), "family": "id", "rules": "id", "status": "id", "tier": "nat", "unlocked": unlocked_schema()}


static func event_schema() -> Dictionary:
	return {"action": "id", "family": "id", "generation": "nat", "tier": "nat"}


static func zero_progress() -> Dictionary:
	return {"best": 0, "complete_month": 0, "months": 0, "value": 0}


static func all_tier_one() -> Dictionary:
	var out := {}
	for f in FAMILIES:
		out[f] = 1
	return out


## The unlocked tiers of input, each in 1..MAX_TIER (missing: 1); {} when a
## value is out of range.
static func normal_unlocked(input: Dictionary) -> Dictionary:
	var out := {}
	for f in FAMILIES:
		var t := int(input.get(f, 1))
		if t < 1 or t > MAX_TIER:
			return {}
		out[f] = t
	return out


static func open_block(unlocked: Dictionary) -> Dictionary:
	return {"carry": zero_progress(), "family": NONE, "rules": RULES_ID, "status": "pending", "tier": 0, "unlocked": unlocked.duplicate()}


static func is_pending(block: Dictionary) -> bool:
	return str(block.get("status", "")) == "pending"


static func is_chosen(block: Dictionary) -> bool:
	return str(block.get("status", "")) == "chosen"


static func is_family(family: String) -> bool:
	return FAMILIES.has(family)


static func target_of(family: String, tier: int) -> Dictionary:
	if not is_family(family) or tier < 1 or tier > MAX_TIER:
		return {}
	return (TARGETS[family][tier - 1] as Dictionary).duplicate()


static func reward_lp(family: String, tier: int) -> int:
	return REWARD_LP[tier - 1] if is_family(family) and tier >= 1 and tier <= MAX_TIER else 0


## The unlocked tiers after completing tier of family (tier + 1, at most III).
static func unlocks_after(unlocked: Dictionary, family: String, tier: int) -> Dictionary:
	var out := unlocked.duplicate()
	if is_family(family) and tier >= 1 and tier <= MAX_TIER:
		out[family] = maxi(int(out.get(family, 1)), mini(MAX_TIER, tier + 1))
	return out


# --- Validation ---------------------------------------------------------------------

## Problems of a block on its own (schema, catalogue, selection, carry form).
static func validate_block(block: Variant) -> Array[String]:
	var errors: Array[String] = []
	if typeof(Wire.to_wire(block, block_schema(), "ambition", errors)) == TYPE_NIL:
		return errors
	var b: Dictionary = block
	if b["rules"] != RULES_ID:
		errors.append("ambition: unknown rules '%s'" % b["rules"])
		return errors
	if normal_unlocked(b["unlocked"]).is_empty():
		errors.append("ambition: unlocked tiers out of range")
		return errors
	if not STATUSES.has(b["status"]):
		errors.append("ambition: unknown status '%s'" % b["status"])
		return errors
	var family: String = b["family"]
	var tier: int = b["tier"]
	if b["status"] == "chosen":
		if not is_family(family) or tier < 1 or tier > int(b["unlocked"][family]):
			errors.append("ambition: %s tier %d is not unlocked for this run" % [family, tier])
			return errors
	elif family != NONE or tier != 0:
		errors.append("ambition: only a chosen Ambition names a family and tier")
		return errors
	var carry: Dictionary = b["carry"]
	if b["status"] != "chosen" and carry != zero_progress():
		errors.append("ambition: no progress without a chosen Ambition")
		return errors
	errors.append_array(progress_errors(carry, family, tier, "ambition.carry"))
	return errors


## Problems of a progress value for family/tier (empty = consistent): a
## streak is never negative and never exceeds its best; the best is below the
## target unless complete, and exactly the target once complete (progress
## stops at that month); trade completes at its first total at or above the
## target.
static func progress_errors(p: Dictionary, family: String, tier: int, label: String) -> Array[String]:
	var errors: Array[String] = []
	var value: int = p["value"]
	var best: int = p["best"]
	var done: int = p["complete_month"]
	var months: int = p["months"]
	if not is_family(family):
		if p != zero_progress():
			errors.append(label + ": progress without an Ambition")
		return errors
	var target := target_of(family, tier)
	if best < value or best < 0 or (done > 0 and months < 1) or done > 0 and done < months:
		errors.append(label + ": progress values do not fit")
		return errors
	if family == "trade":
		var coin: int = target["coin"]
		if (done > 0) != (value >= coin) or (done > 0 and best != value) or (done == 0 and best >= coin):
			errors.append(label + ": the trade total does not fit its completion")
	else:
		var need: int = target["months"]
		if value < 0 or value > months or (done > 0) != (value >= need) or (done > 0 and (value != need or best != need)) \
				or (done == 0 and best >= need):
			errors.append(label + ": the streak does not fit its completion")
	return errors


# --- Facts and progress -------------------------------------------------------------

## [[month, Primary tier after the claim], ...] of the card history, in order.
static func spec_steps(history: Array) -> Array:
	var out := []
	var identity := Spec.empty()
	var points := {}
	for a in Cards.AFFINITIES:
		points[a] = 0
	for e in history:
		var c := Cards.card(str(e["chosen"]))
		var affinity := str(c["affinity"])
		points[affinity] = int(points.get(affinity, 0)) + 1
		identity = Spec.after_claim(identity, points, affinity, false)
		out.append([int(e["month"]), int(identity["tier"])])
	return out


## The Primary tier in force at the Seal of town month (every card claimed in
## that month or before).
static func spec_tier_at(steps: Array, month: int) -> int:
	var tier := 0
	for s in steps:
		if int(s[0]) <= month:
			tier = int(s[1])
	return tier


## The ambition facts of one Chronicle row sealed as town month.
static func fact_of(row: Dictionary, month: int, spec_tier: int) -> Dictionary:
	var trade: Dictionary = row["trade"]
	var works: Dictionary = row["works"]
	var imported := int(works["planks_bought"]) > 0
	for good in Market.GOODS:
		if int(trade["bought"][good]) > 0:
			imported = true
	return {"imported": imported, "month": month, "net": int(trade["earned"]) - int(trade["paid"]), "population": int(row["population"]),
		"spec_tier": spec_tier, "supplied": bool(row["supplied"]), "survived": bool(row["survived"]), "worked": int(row["worked"])}


## Whether fact qualifies a streak month of family/tier.
static func qualifies(family: String, tier: int, fact: Dictionary) -> bool:
	var target := target_of(family, tier)
	if target.is_empty() or not bool(fact["survived"]) or not bool(fact["supplied"]):
		return false
	match family:
		"thriving":
			return int(fact["population"]) >= int(target["residents"])
		"local":
			return not bool(fact["imported"]) and int(fact["worked"]) >= int(target["worked"])
		"specialization":
			return int(fact["spec_tier"]) >= int(target["tier"])
	return false


## The Coin a survived month adds to the trade total (losses always, gains
## only when the month was fully supplied).
static func counted_net(fact: Dictionary) -> int:
	if not bool(fact["survived"]):
		return 0
	return int(fact["net"]) if bool(fact["supplied"]) else mini(int(fact["net"]), 0)


## The progress after one sealed month (pure; progress is not changed).
static func step(progress: Dictionary, family: String, tier: int, fact: Dictionary) -> Dictionary:
	var out := progress.duplicate()
	var target := target_of(family, tier)
	if target.is_empty() or int(progress["complete_month"]) > 0 or not bool(fact["survived"]):
		return out
	out["months"] = int(progress["months"]) + 1
	if family == "trade":
		out["value"] = int(progress["value"]) + counted_net(fact)
		out["best"] = maxi(int(progress["best"]), int(out["value"]))
		if int(out["value"]) >= int(target["coin"]):
			out["complete_month"] = int(fact["month"])
		return out
	out["value"] = int(progress["value"]) + 1 if qualifies(family, tier, fact) else 0
	out["best"] = maxi(int(progress["best"]), int(out["value"]))
	if int(out["value"]) >= int(target["months"]):
		out["complete_month"] = int(fact["month"])
	return out


## The progress of block over the rows still in the Chronicle (folded_months
## rows before them are in block.carry) with the card history. Zero progress
## without a chosen Ambition.
static func progress_of(block: Dictionary, rows: Array, folded_months: int, history: Array) -> Dictionary:
	if not is_chosen(block):
		return zero_progress()
	var family: String = block["family"]
	var tier: int = block["tier"]
	var progress: Dictionary = (block["carry"] as Dictionary).duplicate()
	var steps := spec_steps(history)
	for i in rows.size():
		var month := folded_months + i + 1
		progress = step(progress, family, tier, fact_of(rows[i], month, spec_tier_at(steps, month)))
	return progress


## The block after row (sealed as town month) left the Chronicle.
static func fold_carry(block: Dictionary, row: Dictionary, month: int, history: Array) -> Dictionary:
	var out := block.duplicate(true)
	if not is_chosen(block):
		return out
	var fact := fact_of(row, month, spec_tier_at(spec_steps(history), month))
	out["carry"] = step(block["carry"], block["family"], block["tier"], fact)
	return out


## Per-row view for the Chronicle: [{month, counts, qualifies, value_after,
## net (trade only)}]; [] without a chosen Ambition.
static func timeline(block: Dictionary, rows: Array, folded_months: int, history: Array) -> Array:
	var out := []
	if not is_chosen(block):
		return out
	var family: String = block["family"]
	var tier: int = block["tier"]
	var progress: Dictionary = (block["carry"] as Dictionary).duplicate()
	var steps := spec_steps(history)
	for i in rows.size():
		var month := folded_months + i + 1
		var fact := fact_of(rows[i], month, spec_tier_at(steps, month))
		var before_done := int(progress["complete_month"]) > 0
		progress = step(progress, family, tier, fact)
		out.append({"month": month, "counts": not before_done and bool(fact["survived"]),
			"qualifies": qualifies(family, tier, fact) if family != "trade" else counted_net(fact) > 0,
			"net": counted_net(fact) if family == "trade" else 0, "value_after": progress["value"],
			"complete": int(progress["complete_month"]) == month})
	return out


# --- Commits --------------------------------------------------------------------------

## The block after the one selection (choose family/tier or decline); {} with
## errors when it is not allowed.
static func decide(block: Dictionary, action: String, family: String, tier: int, errors: Array[String]) -> Dictionary:
	if not is_pending(block):
		errors.append("ambition: this run's Ambition is already decided")
		return {}
	var out := block.duplicate(true)
	match action:
		"choose":
			if not is_family(family):
				errors.append("ambition: unknown Ambition '%s'" % family)
				return {}
			if tier < 1 or tier > int(block["unlocked"][family]):
				errors.append("ambition: %s tier %d is not unlocked" % [LABELS[family], tier])
				return {}
			out["status"] = "chosen"
			out["family"] = family
			out["tier"] = tier
		"decline":
			if family != NONE or tier != 0:
				errors.append("ambition: declining names no Ambition")
				return {}
			out["status"] = "declined"
		_:
			errors.append("ambition: unknown action '%s'" % action)
			return {}
	return out


# --- Records and awards ---------------------------------------------------------------

## The ambition fields of a run record from its terminal slot's block and
## derived progress.
static func record_fields(block: Dictionary, progress: Dictionary) -> Dictionary:
	if not is_chosen(block):
		return {"ambition": NONE, "ambition_complete": false, "ambition_month": 0, "ambition_tier": 0}
	var done: int = progress["complete_month"]
	return {"ambition": block["family"], "ambition_complete": done > 0, "ambition_month": done, "ambition_tier": block["tier"]}


## Problems of the ambition fields of a record with months sealed and
## survived (empty = consistent).
static func record_field_errors(record: Dictionary) -> Array[String]:
	var errors: Array[String] = []
	var family: String = record["ambition"]
	var tier: int = record["ambition_tier"]
	var done: bool = record["ambition_complete"]
	var month: int = record["ambition_month"]
	if family == NONE:
		if tier != 0 or done or month != 0:
			errors.append("record: no Ambition but a tier or completion")
	elif not is_family(family) or tier < 1 or tier > MAX_TIER:
		errors.append("record: unknown Ambition or tier")
	elif done != (month > 0) or month > int(record["survived"]):
		errors.append("record: the Ambition completion does not fit the survived months")
	return errors


## The award fields a record earns: {ambition, ambition_tier, ambition_lp}
## (an incomplete or absent Ambition earns none).
static func award_fields(record: Dictionary) -> Dictionary:
	if str(record.get("ambition", NONE)) == NONE or not bool(record.get("ambition_complete", false)):
		return {"ambition": NONE, "ambition_lp": 0, "ambition_tier": 0}
	var family: String = record["ambition"]
	var tier: int = record["ambition_tier"]
	return {"ambition": family, "ambition_lp": reward_lp(family, tier), "ambition_tier": tier}


# --- Views ----------------------------------------------------------------------------

static func target_text(family: String, tier: int) -> String:
	var t := target_of(family, tier)
	if t.is_empty():
		return ""
	match family:
		"thriving":
			return "Seal %d fully supplied months in a row with at least %d residents." % [t["months"], t["residents"]]
		"local":
			return "Seal %d fully supplied months in a row with at least %d workers at work and no goods bought." % [t["months"], t["worked"]]
		"trade":
			return "Earn %d Coin of net trade (exports less imports) in survived months." % t["coin"]
		"specialization":
			return "Seal %d fully supplied months in a row as a tier %s Primary specialization." % [t["months"], TIER_LABELS[int(t["tier"]) - 1]]
	return ""


## The choice of a run's opening: one entry per family with every tier
## (target, reward, unlocked) and the family's trade-off.
static func options(unlocked: Dictionary) -> Array:
	var out := []
	for f in FAMILIES:
		var tiers := []
		for t in range(1, MAX_TIER + 1):
			tiers.append({"tier": t, "label": TIER_LABELS[t - 1], "target": target_of(f, t), "text": target_text(f, t), "reward_lp": reward_lp(f, t),
				"unlocked": t <= int(unlocked.get(f, 1))})
		out.append({"family": f, "label": LABELS[f], "summary": SUMMARIES[f], "tradeoff": TRADEOFFS[f], "depends": (DEPENDS[f] as Array).duplicate(),
			"tiers": tiers, "unlocked": int(unlocked.get(f, 1))})
	return out


## {status, family, label, tier, tier_label, target, text, reward_lp,
## progress, complete, complete_month, remaining, unit} of a block and its
## derived progress.
static func view(block: Dictionary, progress: Dictionary) -> Dictionary:
	var family: String = block.get("family", NONE)
	var tier: int = block.get("tier", 0)
	var out := {"status": block.get("status", ""), "family": family, "label": LABELS.get(family, ""), "tier": tier,
		"tier_label": TIER_LABELS[tier - 1] if tier >= 1 and tier <= MAX_TIER else "", "target": target_of(family, tier),
		"text": target_text(family, tier), "reward_lp": reward_lp(family, tier), "progress": progress.duplicate(),
		"complete": int(progress.get("complete_month", 0)) > 0, "complete_month": int(progress.get("complete_month", 0)),
		"remaining": 0, "unit": "", "unlocked": (block.get("unlocked", {}) as Dictionary).duplicate()}
	if is_chosen(block):
		var t := target_of(family, tier)
		if family == "trade":
			out["unit"] = "coin"
			out["remaining"] = maxi(0, int(t["coin"]) - int(progress["value"]))
		else:
			out["unit"] = "months"
			out["remaining"] = maxi(0, int(t["months"]) - int(progress["value"]))
		if bool(out["complete"]):
			out["remaining"] = 0
	return out
