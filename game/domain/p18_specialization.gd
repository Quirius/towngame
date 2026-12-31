class_name P18Specialization
extends RefCounted
## Pure, card-driven P18 identity recognition. State is replayed from ordered
## card claims, never from workers, geography, production or the largest affinity.
const IDENTITIES: Array[String] = ["agriculture", "forestry", "mining", "trade_craft"]
const THRESHOLDS: Array[int] = [4, 7, 10]
const SECONDARY_THRESHOLD := 3
const NONE := "none"

static func schema() -> Dictionary:
	return {"primary": "id", "tier": "nat", "guarantee": "nat"}

static func empty() -> Dictionary:
	return {"primary": NONE, "tier": 0, "guarantee": 0}

static func tier_for(points: int) -> int:
	var tier := 0
	for threshold in THRESHOLDS:
		if points >= threshold:
			tier += 1
	return tier

## `affinities` is the ledger after exactly one chosen card increments one tag.
## `guarantee_delivered` means the resolved offer contained the pending tier's
## eligible exclusive card; it consumes the promise even if the player picked
## another card. Rerolls/forecast/reopen never call this method. If population
## gates prevent the promised card, leave it pending until an eligible offer.
static func after_claim(before: Dictionary, affinities: Dictionary, chosen_affinity: String, guarantee_delivered: bool) -> Dictionary:
	var out := before.duplicate(true)
	if guarantee_delivered:
		out["guarantee"] = 0
	if out["primary"] == NONE and IDENTITIES.has(chosen_affinity) and int(affinities.get(chosen_affinity, 0)) >= THRESHOLDS[0]:
		out["primary"] = chosen_affinity
	var primary: String = out["primary"]
	if primary != NONE:
		var next_tier := tier_for(int(affinities.get(primary, 0)))
		if next_tier > int(out["tier"]):
			out["tier"] = next_tier
			out["guarantee"] = next_tier
	return out

static func would_lock(state: Dictionary, affinities: Dictionary, affinity: String) -> bool:
	return state["primary"] == NONE and IDENTITIES.has(affinity) and int(affinities.get(affinity, 0)) == THRESHOLDS[0] - 1

static func hybrid_eligible(state: Dictionary, affinities: Dictionary, a: String, b: String) -> bool:
	if a == b or not IDENTITIES.has(a) or not IDENTITIES.has(b):
		return false
	var primary: String = state["primary"]
	if primary == a:
		return int(affinities.get(b, 0)) >= SECONDARY_THRESHOLD
	if primary == b:
		return int(affinities.get(a, 0)) >= SECONDARY_THRESHOLD
	return false

static func exclusive_eligible(state: Dictionary, identity: String, tier: int) -> bool:
	return IDENTITIES.has(identity) and state["primary"] == identity and tier >= 1 and tier <= int(state["tier"])
