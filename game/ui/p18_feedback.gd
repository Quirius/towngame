extends RefCounted
## Short player texts of the P18 Milestone Cards pages (pure: views in, text
## out). Every number comes from the controller's views.
const Cards := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")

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
	return "Claim %s? %s\n%sThe other two cards are forfeited. This cannot be undone." % [face["label"], face["text"], (card_identity_note(face) + ".\n") if not card_identity_note(face).is_empty() else ""]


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
	return "%d residents: %s (%s, %s)%s%s" % [int(entry["threshold"]), entry["label"], entry["tier_label"], entry["affinity_label"],
		(" after %s" % rerolls(rerolled)) if rerolled > 0 else "", (" | Recognized: " + str(entry["recognition"])) if not str(entry.get("recognition", "")).is_empty() else ""]


static func progression_line(progression: Dictionary) -> String:
	var parts := PackedStringArray()
	for t in Prog.TALENTS:
		parts.append("%s %d" % [Prog.TALENT_LABELS[t], int(progression.get(t, 0))])
	return "This run's Progression: " + " · ".join(parts)


static func gates_line(cards: Dictionary) -> String:
	return "Advanced cards from %d residents (cap %d%%), Exceptional from %d (cap %d%%). Every hand holds at least one basic card." % [
		int(cards["gates"]["advanced"]), int(cards["caps"]["advanced"]), int(cards["gates"]["exceptional"]), int(cards["caps"]["exceptional"])]


static func rule_line() -> String:
	return "P18: buildings, upgrades and technologies come only from milestone cards (one of three per population milestone, free, at once); no projects, research or action points."


static func seal_hint_waiting() -> String:
	return "Claim this milestone's card first, then seal the month."


# --- Guild Charter --------------------------------------------------------------------

static func charter_goal(view: Dictionary) -> String:
	return ("Goal before month %d: lock Agricultural (your 4th Agricultural card; a 4th Forestry, Mining or Trading card first fails the challenge), reach " +
		"7 Agricultural points (tier II) and claim Shelterbelts, which is only offered once Agricultural is locked. Month %d, %s left. Between milestones, " +
		"Prepare suggested practice plan sets the month; then Seal.") % [int(view["deadline"]), int(view["open_month"]),
		plural(maxi(0, int(view["deadline"]) - int(view["open_month"])), "Seal")]


## The Guild Charter guidance (P18MonthController.get_charter_guide) as one
## line: the remaining steps with their milestones; "" outside the challenge.
static func guide_line(guide: Dictionary) -> String:
	if guide.is_empty() or str(guide.get("status", "")) != "active":
		return ""
	var deviation := str(guide.get("deviation", ""))
	var lead := (deviation + " ") if not deviation.is_empty() else ""
	var route: Array = guide.get("route", [])
	if route.is_empty():
		return lead + "The original practice route changed. Continue trying for Agricultural tier II and Shelterbelts, or Restart challenge for the verified route."
	var steps := PackedStringArray()
	for step in route:
		steps.append(_step_text(step))
	if bool(guide.get("on_route", false)):
		return "Practice route: %s. Claim exactly these, without rerolling; any other card or a reroll changes the later hands." % " → ".join(steps)
	return lead + "Recovery route from your cards: %s. Follow it exactly, or Restart challenge for the assured route." % " → ".join(steps)


static func _step_text(step: Dictionary) -> String:
	if str(step["action"]) == "reroll":
		return "reroll at %d" % int(step["threshold"])
	return "%s at %d" % [step["label"], int(step["threshold"])]


## The card dialog's guidance for the shown hand ("" outside the challenge).
static func guide_card_line(guide: Dictionary, view: Dictionary) -> String:
	if guide.is_empty() or str(guide.get("status", "")) != "active":
		return ""
	var next: Dictionary = guide.get("next", {})
	if next.is_empty():
		return "The verified route changed. Continue experimenting or Restart challenge to repeat it."
	var route := "Practice route" if bool(guide.get("on_route", false)) else "Recovery route"
	if int(next["index"]) != int(view.get("index", -1)):
		return "%s: next %s." % [route, _step_text(next)]
	if str(next["action"]) == "reroll":
		return "%s: reroll this hand." % route
	if bool(guide.get("in_hand", false)):
		var later := (guide.get("route", []) as Array).slice(1)
		var after := ""
		if not later.is_empty():
			after = " Then %s." % _step_text(later[0])
		return "%s: claim %s here.%s" % [route, next["label"], after]
	return ""


static func guide_face_note() -> String:
	return "Practice route pick"


static func charter_restart_question() -> String:
	return ("Restart the Guild Charter from its prepared start (April 1252, 124 residents, 3 Agricultural and 3 Forestry)? This attempt, its cards and " +
		"rerolls are discarded; the region and hands are the same. Practice only: your Normal settlement and Legacy are not touched.")


static func charter_again_question() -> String:
	return "Start the Guild Charter again from its prepared start (April 1252)? The same region and hands. Practice only: nothing is recorded."


static func charter_short(view: Dictionary) -> String:
	return "Agriculture %d/7 · Forestry %d/3 · %s" % [int(view["agriculture"]), int(view["forestry"]), "Shelterbelts claimed" if view["hybrid"] else "Shelterbelts needed"]


static func charter_end(status: String) -> String:
	match status:
		"complete":
			return "Guild Charter complete: Agricultural tier II and the Shelterbelts hybrid achieved. Practice only: no Legacy Points."
		"failed":
			return "Guild Charter failed: a different primary identity was locked or the window closed. Restart to try again."
		"overthrown":
			return "Guild Charter ended: the town overthrew its council. Restart to try again."
	return ""


## The new run's Progression talent purchase question.
static func talent_question(talent: String, rank: int) -> String:
	return "Buy %s rank %d for %d LP? %s Applies to every later P18 Normal settlement. Ranks are permanent: no refund or respec." % [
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


static func specialization_line(cards: Dictionary) -> String:
	var spec: Dictionary = cards.get("specialization", {})
	var aff: Dictionary = cards.get("affinity", {})
	var identity := str(spec.get("primary", "none"))
	if identity == "none":
		var close := PackedStringArray()
		for a in ["agriculture", "forestry", "mining", "trade_craft"]:
			if int(aff.get(a, 0)) == 3:
				close.append(Cards.AFFINITY_LABELS[a])
		if not close.is_empty():
			return "Next matching card locks: " + ", ".join(close)
		return "Unrecognized | 4 matching economic cards lock identity"
	var tier := int(spec.get("tier", 0))
	var points := int(aff.get(identity, 0))
	var next := "tier maximum" if tier == 3 else "%d/%d to next tier" % [points, [4,7,10][tier]]
	return "%s · Tier %d · %s" % [Cards.AFFINITY_LABELS.get(identity, identity), tier, next]

static func card_identity_note(face: Dictionary) -> String:
	if face.get("locks_identity", false):
		return "Locks " + str(face["affinity_label"]) + " permanently"
	if int(face.get("exclusive_tier", 0)) > 0:
		return "Primary tier %d%s" % [face["exclusive_tier"], " · guaranteed" if face.get("guaranteed", false) else ""]
	if not (face.get("hybrid", []) as Array).is_empty():
		return "Hybrid · one " + str(face["affinity_label"]) + " point"
	return ""
