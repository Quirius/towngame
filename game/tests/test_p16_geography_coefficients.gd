extends SceneTree
const G := preload("res://domain/p16_geography.gd")
var checks: int = 0
var failures: int = 0
func check(condition: bool, label: String) -> void:
	checks += 1
	if not condition:
		failures += 1
		print("FAIL: " + label)
func _initialize() -> void:
	var found: Dictionary = {}
	for serial in range(1, 257):
		var r := G.generate(serial)
		check(G.valid_region(r), "valid generated region")
		check(r == G.generate(serial), "deterministic generation")
		found[str(r["archetype"]) + ":" + str(r["trait"])] = true
	check(found.size() == 6, "all region combinations generated")
	for a in G.ARCHETYPES:
		for t in G.TRAITS[a]:
			var r := {"archetype": a, "trait": t}
			check(G.valid_region(r), "known archetype and trait")
			for resource in G.RESOURCES:
				var p := G.production_pct(r, resource)
				check(p >= 75 and p <= 125, "production bounded")
			var c := G.capacity_pct(r)
			check(c >= 75 and c <= 125, "capacity bounded")
			for good in G.GOODS:
				for side in ["supply", "demand"]:
					var p := G.availability_pct(r, side, good)
					check(p >= 75 and p <= 125, "availability bounded")
			for kind in G.CRISES:
				var p := G.crisis_pct(r, kind)
				check(p >= 75 and p <= 125, "crisis bounded")
				for k in range(0, 101):
					var kept := G.adjusted_kept(r, kind, k)
					check(kept >= 0 and kept <= 100, "kept yield bounded")
				check(G.adjusted_kept(r, kind, 100) == 100, "no crisis without harm")
			check(G.adjusted_sick(r, 0) == 0, "no sickness without epidemic")
	var n := G.neutral()
	check(not G.valid_region(n), "neutral rejected for player runs")
	check(G.valid_region(n, true), "neutral fixture accepted")
	check(not G.valid_region({"archetype":"plains", "trait":"river_port"}), "incompatible trait rejected")
	check(not G.valid_region({"archetype":"plains", "trait":"rich_soil", "bonus":99}), "forged coefficient rejected")
	for i in range(0,101):
		check(G.adjusted_kept(n, "drought", i) == i, "neutral keeps exact drought")
		check(G.adjusted_sick(n, i) == i, "neutral keeps exact sickness")
	check(G.production_pct({"archetype":"plains","trait":"rich_soil"}, "food") == 125, "rich soil Food +25")
	check(G.capacity_pct({"archetype":"uplands","trait":"dense_forest"}) == 80, "remote dense forest trade -20")
	print("P16 geography coefficients: %d checks, %d failures" % [checks, failures])
	quit(0 if failures == 0 else 1)
