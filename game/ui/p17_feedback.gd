extends RefCounted
## Short player texts of the P17 Milestone Cards pages (pure: views in, text
## out). Every number comes from the controller's views.
const Cards := preload("res://domain/p17_cards.gd")
const Prog := preload("res://domain/p17_progression.gd")

const TIER_COLORS := {"common": Color("a39a86"), "advanced": Color("7fb0d6"), "exceptional": Color("e0b25e")}
const TYPE_ICONS := {"building": "build", "upgrade": "up", "homes": "home", "technology": "research", "reroll": "more", "fortune": "crown"}
const TYPE_LABELS := {"building": "Building", "upgrade": "Upgrade", "homes": "Homes", "technology": "Technology", "reroll": "Reroll", "fortune": "Fortune"}
const AFFINITY_ICONS := {"agriculture": "food", "forestry": "wood", "mining": "stone", "trade_craft": "coin", "preparedness": "home", "civic": "scales"}
## Building counters shown on the Town page, in order.
const TOWN_KINDS := ["farm", "logging_camp", "quarry", "granary", "stockyard", "market", "sawmill", "infirmary", "irrigation_works", "granary_upgrade",
	"market_upgrade"]
const KIND_LABELS := {"farm": "Farms", "logging_camp": "Logging camps", "quarry": "Quarries", "granary": "Granaries", "stockyard": "Stockyards",
	"market": "Markets", "sawmill": "Sawmills", "infirmary": "Infirmaries", "irrigation_works": "Irrigation works", "granary_upgrade": "Granary upgrades",
	"market_upgrade": "Market upgrades"}
const KIND_ICONS := {"farm": "food", "logging_camp": "wood", "quarry": "stone", "granary": "food", "stockyard": "stone", "market": "coin", "sawmill": "planks",
	"infirmary": "epidemic", "irrigation_works": "drought", "granary_upgrade": "up", "market_upgrade": "up"}


static func tier_color(tier: String) -> Color:
	return TIER_COLORS.get(tier, TIER_COLORS["common"])


static func plural(n: int, word: String, many: String = "") -> String:
	return "%d %s" % [n, word if n == 1 else (many if not many.is_empty() else word + "s")]


static func rerolls(n: int) -> String:
	return plural(n, "reroll")


## "Milestone · 50 residents" of an offer view.
static func offer_title(view: Dictionary) -> String:
	if int(view.get("index", 0)) == 0:
		return "Founding charter · %d residents" % int(view["threshold"])
	return "Milestone · %d residents" % int(view["threshold"])


static func offer_intro(view: Dictionary) -> String:
	var text := "Claim one card. It is free and takes effect at once; the other two are forfeited."
	if int(view.get("queued", 0)) > 0:
		text += " %s after this one." % plural(int(view["queued"]), "more milestone")
	return text


## "Advanced 20% · Exceptional 6%" with the gates of locked tiers.
static func odds_line(odds: Dictionary, threshold: int) -> String:
	var parts := PackedStringArray()
	for tier in ["advanced", "exceptional"]:
		var gate := int(Cards.TIER_GATES[tier])
		if threshold < gate:
			parts.append("%s from %d residents" % [Cards.TIER_LABELS[tier], gate])
		else:
			parts.append("%s %d%%" % [Cards.TIER_LABELS[tier], int(odds.get(tier, 0))])
	return "Odds per card: " + " · ".join(parts)


static func reroll_line(view: Dictionary) -> String:
	var held := int(view.get("rerolls", 0))
	if held <= 0:
		return "No rerolls left."
	if not bool(view.get("can_reroll", false)):
		return "%s held; this milestone cannot be rerolled again." % rerolls(held)
	return "%s held: replaces all three cards (saved at once)." % rerolls(held)


## The card face's type line: "Building · Agricultural".
static func type_line(face: Dictionary) -> String:
	return "%s · %s" % [TYPE_LABELS.get(face["type"], str(face["type"])), face["affinity_label"]]


static func choose_question(face: Dictionary) -> String:
	return "Claim %s? %s\nThe other two cards are forfeited. This cannot be undone." % [face["label"], face["text"]]


static func reroll_question(view: Dictionary) -> String:
	return "Spend 1 of your %s to replace all three cards? The new hand is saved at once; you cannot go back to this one." % rerolls(int(view["rerolls"]))


## Overview line of the cards: next milestone, peak, rerolls.
static func next_line(cards: Dictionary) -> String:
	return "Next milestone at %d residents · now %d, peak %d · %s" % [int(cards["next_threshold"]), int(cards["population"]), int(cards["peak"]),
		rerolls(int(cards["rerolls"]))]


static func claimed_line(cards: Dictionary) -> String:
	var history: Array = cards["history"]
	if history.is_empty():
		return "No card claimed yet."
	var names := PackedStringArray()
	for i in range(maxi(0, history.size() - 3), history.size()):
		names.append(str(history[i]["label"]))
	return "%s claimed · latest: %s" % [plural(history.size(), "card"), ", ".join(names)]


## "Agricultural 2 · Forestry 1"; region-favoured affinities first.
static func affinity_chips(cards: Dictionary) -> Array:
	var out := []
	var favoured: Array = cards["region_affinities"]
	for a in favoured:
		out.append({"affinity": a, "text": "%s %d · region" % [Cards.AFFINITY_LABELS[a], int(cards["affinity"][a])], "favoured": true})
	for a in Cards.AFFINITIES:
		if favoured.has(a) or int(cards["affinity"][a]) == 0:
			continue
		out.append({"affinity": a, "text": "%s %d" % [Cards.AFFINITY_LABELS[a], int(cards["affinity"][a])], "favoured": false})
	return out


static func building_line(kind: String, count: int) -> String:
	return "%s: %d" % [KIND_LABELS.get(kind, kind), count]


static func tech_line(cards: Dictionary) -> String:
	var techs: Array = cards["technologies"]
	if techs.is_empty():
		return "No technology yet: technology cards change the town's rules for good."
	var parts := PackedStringArray()
	for t in techs:
		parts.append("%s (%s)" % [t["label"], t["text"]])
	return "\n".join(parts)


static func history_line(entry: Dictionary) -> String:
	var rerolled := int(entry.get("hands", 1)) - 1
	return "%d residents: %s (%s, %s)%s" % [int(entry["threshold"]), entry["label"], entry["tier_label"], entry["affinity_label"],
		(" after %s" % rerolls(rerolled)) if rerolled > 0 else ""]


static func progression_line(progression: Dictionary) -> String:
	var parts := PackedStringArray()
	for t in Prog.TALENTS:
		parts.append("%s %d" % [Prog.TALENT_LABELS[t], int(progression.get(t, 0))])
	return "This run's Progression: " + " · ".join(parts)


static func gates_line(cards: Dictionary) -> String:
	return "Advanced cards from %d residents (cap %d%%), Exceptional from %d (cap %d%%). Every hand holds at least one basic card." % [
		int(cards["gates"]["advanced"]), int(cards["caps"]["advanced"]), int(cards["gates"]["exceptional"]), int(cards["caps"]["exceptional"])]


static func rule_line() -> String:
	return "P17: buildings, upgrades and technologies come only from milestone cards (one of three per population milestone, free, at once); no projects, research or action points."


static func seal_hint_waiting() -> String:
	return "Claim this milestone's card first, then seal the month."


# --- Charter Year --------------------------------------------------------------------

static func charter_goal(view: Dictionary) -> String:
	return "Charter Year (practice): claim %d milestone cards (the founding charter and the %d-resident milestone) and seal %d months with food and heating fully met, within %d months. The run number is fixed, so every attempt draws the same region and hands. No Legacy Points." % [
		int(view["goal_cards"]), 50, int(view["goal_months"]), int(view["deadline"])]


static func charter_short(view: Dictionary) -> String:
	return "Cards %d/%d · months met %d/%d · %d of %d months used" % [mini(int(view["claimed"]), int(view["goal_cards"])), int(view["goal_cards"]),
		mini(int(view["met"]), int(view["goal_months"])), int(view["goal_months"]), int(view["months"]), int(view["deadline"])]


static func charter_end(status: String) -> String:
	match status:
		"complete":
			return "Charter Year complete: the cards are claimed and the town was fed and warm. Practice only: nothing is recorded."
		"failed":
			return "Charter Year failed: a month went short of food or heating, or the window closed. Restart to try again."
		"overthrown":
			return "Charter Year ended: the town overthrew its council. Restart to try again."
	return ""


## The new run's Progression talent purchase question.
static func talent_question(talent: String, rank: int) -> String:
	return "Buy %s rank %d for %d LP? %s Applies to every later P17 Normal settlement. Ranks are permanent: no refund or respec." % [
		Prog.TALENT_LABELS[talent], rank, Prog.cost_of(rank), Prog.TALENT_TEXT[talent]]


static func talent_benefit(talent: String, rank: int) -> String:
	if rank <= 0:
		return Prog.TALENT_TEXT[talent]
	match talent:
		"pace":
			return "Milestones %s sooner (never closer than %d)." % [plural(rank, "resident"), Cards.SPACING_MIN]
		"rerolls":
			return "+%s at the start of each run." % rerolls(rank)
		"fortune":
			return "+%d pp Advanced, +%d pp Exceptional odds (gated, capped)." % [rank * Prog.FORTUNE_ADVANCED_PER_RANK, rank * Prog.FORTUNE_EXCEPTIONAL_PER_RANK]
	return ""


static func talent_buy_text(rank: int) -> String:
	if rank >= Prog.MAX_RANK:
		return "Highest rank"
	return "Buy rank %d · %d LP" % [rank + 1, Prog.cost_of(rank + 1)]
