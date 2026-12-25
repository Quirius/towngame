extends RefCounted
## Player-facing political text. Every number comes from the committed
## political values, the exact political projection of the current plan or
## a saved political record. No roll value or random state is ever shown.

const Politics := preload("res://domain/p7_politics.gd")


## "Unrest 92  ·  Legitimacy 25"
static func values_line(values: Dictionary) -> String:
	return "Unrest %d  ·  Legitimacy %d" % [values.unrest, values.legitimacy]


## "Political state: Volatile"
static func state_line(values: Dictionary) -> String:
	return "Political state: " + Politics.state_label(values.unrest)


## Same signed style as the stores in the report: "+1", "-6", "0".
static func _signed(value: int) -> String:
	return "+%d" % value if value > 0 else "%d" % value


## "Unrest 92 → 86 (-6), Legitimacy 25 → 26 (+1)"
static func change_line(month: Dictionary) -> String:
	return "Unrest %d → %d (%s), Legitimacy %d → %d (%s)" % [month.unrest_before, month.unrest_after,
		_signed(month.unrest_after - month.unrest_before), month.legitimacy_before, month.legitimacy_after,
		_signed(month.legitimacy_after - month.legitimacy_before)]


## Exact overthrow risk of a month's resulting values, in words.
static func risk_line(month: Dictionary) -> String:
	if month.risk_bp == 0:
		return "No overthrow risk: Unrest stays below %d." % Politics.SAFE_BELOW
	return "Overthrow risk %s: Unrest %d is %d or more." % [Politics.percent_text(month.risk_bp), month.unrest_after, Politics.SAFE_BELOW]


## Why Unrest moves: the actual shortages of the month, or full supply.
static func pressure_reasons(month: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if month.fully_supplied:
		out.append("Food, heating and homes fully met: Unrest eases by up to %d a month." % Politics.FALL_MAX)
		return out
	if month.food_unmet > 0:
		out.append("Food short by %d of %d." % [month.food_unmet, month.food_required])
	if month.heating_unmet > 0:
		out.append("Heating short by %d of %d wood." % [month.heating_unmet, month.heating_required])
	if month.overcrowded > 0:
		out.append("%d of %d people without room in a home." % [month.overcrowded, month.population])
	if month.amplify_pct > 100:
		out.append("Hardship %d months running: pressure +%d%%." % [month.streak_before + 1, month.amplify_pct - 100])
	var target: int = month.target
	if target > month.unrest_before:
		out.append("Hardship pressure %d pulls Unrest up, by at most %d a month." % [target, Politics.RISE_MAX])
	elif target < month.unrest_before:
		out.append("Hardship pressure %d is lower than Unrest, so it still eases a little (at most %d)." % [target, Politics.FALL_MAX])
	else:
		out.append("Hardship pressure %d holds Unrest where it is." % target)
	return out


## Why Legitimacy moves.
static func legitimacy_reasons(month: Dictionary) -> PackedStringArray:
	var out := PackedStringArray()
	if month.legitimacy_gain > 0:
		out.append("Legitimacy +%d: a fully supplied month." % month.legitimacy_gain)
	if month.legitimacy_erosion > 0:
		out.append("Legitimacy −%d: hardship again this month." % month.legitimacy_erosion)
	if month.override_cost > 0:
		out.append("Legitimacy −%d: household supplies were put behind projects." % month.override_cost)
	if out.is_empty():
		out.append("Legitimacy unchanged.")
	return out


## Short line for the Seal bar; "" when the projected risk is zero.
static func seal_warning(month: Dictionary) -> String:
	if month.is_empty() or month.risk_bp == 0:
		return ""
	return "Overthrow risk %s on this Seal." % Politics.percent_text(month.risk_bp)


## Outcome of a sealed month for the report, in words.
static func result_line(month: Dictionary) -> String:
	if month.overthrown:
		return "With an overthrow risk of %s, the townsfolk removed the Lord from power." % Politics.percent_text(month.risk_bp)
	if month.risk_bp == 0:
		return "No overthrow risk: Unrest stayed below %d." % Politics.SAFE_BELOW
	return "The Lord kept power despite an overthrow risk of %s." % Politics.percent_text(month.risk_bp)
