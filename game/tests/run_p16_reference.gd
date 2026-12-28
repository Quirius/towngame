extends SceneTree
## Prints, from the real P16 functions, the lines of the independent Python
## reference tests/reference/p16_geography_reference.py: every region's
## coefficients (P16Geography.coefficients), the region of run numbers 1-600
## (P16Geography.region_for_run), the regional yield and carry
## (P16Geography.produce), the crisis severity (adjusted_kept, adjusted_sick),
## the regional market availability (P13Market.quote_of through
## P16Rules.regional_quotes), the regional trade capacity (P16Geography.scaled)
## and the Timber Road route and its unchanged plan sealed through the real
## P16 resolver. The last line is the SHA-256 of the lines before it.
const Rules := preload("res://domain/p16_rules.gd")
const Geo := preload("res://domain/p16_geography.gd")
const Slot := preload("res://domain/p16_state.gd")
const Month := preload("res://domain/p16_month.gd")
const Market := preload("res://domain/p13_market.gd")
const P3 := preload("res://domain/p3_rules.gd")
const Legacy := preload("res://domain/p11_legacy.gd")

## The same literals as the Python reference.
const AMOUNTS := [0, 1, 7, 8, 16, 18, 22, 37, 60]
const PCTS := [85, 90, 100, 110, 115, 125]
const CARRIES := [0, 20, 70, 99]
const KEPT := [40, 50, 55, 65, 75, 80, 100]
const SICK := [0, 10, 20, 30]
const SEASONS := ["spring", "summer", "autumn", "winter"]
const BASES := [12, 20, 28, 36]


func _regions() -> Array[Dictionary]:
	var out := Geo.all_regions()
	out.append(Geo.neutral())
	return out


func _join(values: Array) -> String:
	var parts := PackedStringArray()
	for v in values:
		parts.append(str(v))
	return ",".join(parts)


func _initialize() -> void:
	var lines := PackedStringArray()
	var failed := false
	for region in _regions():
		var c := Geo.coefficients(region)
		var production := []
		for r in Geo.RESOURCES:
			production.append(c["production"][r])
		var supply := []
		var demand := []
		for g in Geo.GOODS:
			supply.append(c["supply"][g])
			demand.append(c["demand"][g])
		var crisis := []
		for k in Geo.CRISES:
			crisis.append(c["crisis"][k])
		lines.append("coef region=%s production=%s capacity=%d supply=%s demand=%s crisis=%s" % [Geo.region_key(region), _join(production),
			c["capacity"], _join(supply), _join(demand), _join(crisis)])
	var counts := {}
	for s in range(1, 601):
		var r := Geo.region_for_run(s)
		counts[Geo.region_key(r)] = int(counts.get(Geo.region_key(r), 0)) + 1
		if s <= 120:
			lines.append("draw run=%d region=%s" % [s, Geo.region_key(r)])
	var parts := PackedStringArray()
	for region in Geo.all_regions():
		parts.append("%s=%d" % [Geo.region_key(region), int(counts.get(Geo.region_key(region), 0))])
	lines.append("draws 1-600 " + " ".join(parts))
	for amount in AMOUNTS:
		for p in PCTS:
			for carry in CARRIES:
				var y := Geo.produce(amount, p, carry)
				lines.append("yield amount=%d pct=%d carry=%d made=%d carry_after=%d" % [amount, p, carry, y[0], y[1]])
	for region in _regions():
		var drought := []
		var storms := []
		for k in KEPT:
			drought.append(Geo.adjusted_kept(region, "drought", k))
			storms.append(Geo.adjusted_kept(region, "storms", k))
		var epidemic := []
		for s in SICK:
			epidemic.append(Geo.adjusted_sick(region, s))
		lines.append("harm region=%s drought=%s storms=%s epidemic=%s" % [Geo.region_key(region), _join(drought), _join(storms), _join(epidemic)])
	for region in _regions():
		for season in SEASONS:
			for good in Market.GOODS:
				var raw := Market.quote_of(good, season, 100, 0)
				var now: Dictionary = Rules.regional_quotes(region, {good: raw})[good]
				lines.append("market region=%s season=%s good=%s supply=%d/%d demand=%d/%d" % [Geo.region_key(region), season, good, now["supply"],
					raw["supply"], now["demand"], raw["demand"]])
		var caps := PackedStringArray()
		for base in BASES:
			caps.append("%d->%d" % [base, Geo.scaled(base, Geo.capacity_pct(region), Market.CAPACITY_MAX)])
		lines.append("capacity region=%s %s" % [Geo.region_key(region), " ".join(caps)])
	for unchanged in [false, true]:
		var slot: Variant = Slot.open_p16("geography", 0, 1, Legacy.empty_ranks())
		for i in Slot.CHALLENGE_MONTHS:
			if slot.is_finished():
				break
			var errors: Array[String] = []
			var plan: Variant = Month.open_plan(slot, errors)
			var edits := {}
			if not unchanged and i == 0:
				edits = {P3.ASSIGN_PREFIX + "food": 9, P3.ASSIGN_PREFIX + "stone": 8, P3.ASSIGN_PREFIX + "wood": 8,
					Market.choice_id("wood", "side"): "export", Market.choice_id("stone", "side"): "export"}
			if plan == null or (not edits.is_empty() and not plan.apply_edits(edits, errors)):
				printerr("FAIL: route month %d plan: %s" % [i + 1, errors])
				failed = true
				break
			var step := Month.resolve(slot, plan.freeze())
			if not step.is_ok():
				printerr("FAIL: route month %d: %s" % [i + 1, step.get_errors()])
				failed = true
				break
			var r: Dictionary = step.get_outcome()["record"]
			slot = step.get_state()
			var stocks: Dictionary = slot.town.stocks
			lines.append("%s month=%d food=%d stone=%d wood=%d coin=%d sold_wood=%d sold_stone=%d exported=%d tax=%d status=%s" % [
				"unchanged" if unchanged else "route", i + 1, stocks["food"], stocks["stone"], stocks["wood"], stocks["coin"],
				r["ledger"]["wood"]["market_sold"], r["ledger"]["stone"]["market_sold"], slot.objective["exported"], r["ledger"]["coin"]["tax_income"],
				slot.status])
	for line in lines:
		print(line)
	print("\n".join(lines).sha256_text())
	quit(1 if failed else 0)
