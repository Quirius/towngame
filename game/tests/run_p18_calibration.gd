extends SceneTree
# P18 fixed-seed balance regression through real card and monthly resolvers. No save access.
const Slot := preload("res://domain/p18_state.gd")
const Month := preload("res://domain/p18_month.gd")
const Cards := preload("res://domain/p18_cards.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Geo := preload("res://domain/p16_geography.gd")
const P3 := preload("res://domain/p3_rules.gd")
const P13S := preload("res://app/p13_strategy.gd")
const P14 := preload("res://domain/p14_rules.gd")
const P13 := preload("res://domain/p13_rules.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const RngScript := preload("res://domain/deterministic_rng.gd")
const CrisisRules := preload("res://domain/p12_crises.gd")
const P13Slot := preload("res://domain/p13_state.gd")
var failures := 0

func _try(plan: Variant, edits: Dictionary) -> bool:
	var errors: Array[String] = []
	return edits.is_empty() or plan.apply_edits(edits, errors)

func _forecast(slot: Variant, plan: Variant) -> Dictionary:
	var errors: Array[String] = []
	return Month.simulate(slot, plan.freeze(), errors)

@warning_ignore("integer_division")
func _rank(slot: Variant, face: Dictionary, style: String) -> int:
	var id := str(face["id"])
	var p := P3.population_total(slot.town.population)
	var cap: Dictionary = slot.town.job_capacity()
	var storage: Dictionary = slot.town.storage_capacity()
	var stocks: Dictionary = slot.town.stocks
	var b: Dictionary = slot.town.buildings
	var food_need := P3.ceil_div(p * 45, 100)
	var v := 3
	match id:
		"farm": v = 12 + maxi(0, p - int(cap["food"]) * 3)
		"logging_camp": v = 9 + maxi(0, p - int(cap["wood"]) * 4)
		"quarry": v = 8 if int(stocks["stone"]) < 18 else 2
		"granary": v = 17 if int(storage["food"]) < food_need * 2 else 4
		"stockyard": v = 10 if int(storage["wood"]) < p else 3
		"market": v = 14 if int(b["market"]) < 1 else 5
		"cottages": v = 11 if int(slot.town.housing_units) * 4 < p + 8 else 1
		"sawmill": v = 10 if int(stocks["wood"]) > p / 2 and int(b["market"]) > 0 else 2
		"crop_rotation", "irrigation_canals", "irrigation_works": v = 19
		"felling_saws", "coppice_rights": v = 14
		"granary_vaults", "granary_upgrade", "root_cellars": v = 16
		"infirmary", "field_hospital": v = 15
		"builders_guild", "timber_framing", "rubble_footings": v = 11
		"market_upgrade", "merchant_league", "toll_charter", "master_millwright": v = 10
		"surveyors", "royal_charter", "patronage": v = 9
		"field_boundaries", "harvest_sheds", "water_meadows": v = 18
		"woodland_survey", "forest_stewardship", "foresters_guild": v = 15
		"vein_survey", "quarry_teams", "stonecutters_guild": v = 12
		"merchant_charter", "caravan_yard", "regional_fair": v = 13
		"shelterbelts", "stone_granaries", "grain_exchange", "timbered_quarries", "timber_merchants", "masons_exchange": v = 14
	if style.begins_with("spec_") and face["affinity"] == style.trim_prefix("spec_"):
		v += 16
	if style == "trade" and face["affinity"] == "trade_craft":
		v += 15
	if style == "taxfarm":
		v = 100 if id == "farm" else (20 if id == "logging_camp" else v)
	if style == "naive":
		return 0
	return v

func _choose(slot: Variant, style: String) -> Variant:
	while not Month.offer_view(slot).is_empty():
		var view := Month.offer_view(slot)
		var faces: Array = view["cards"]
		var best: Dictionary = faces[0]
		for face in faces:
			if _rank(slot,face,style) > _rank(slot,best,style):
				best = face
		if (style in ["adaptive","trade","max_legacy"] or style.begins_with("spec_")) and view.get("can_reroll", false) and _rank(slot,best,style) < 8:
			var reroll := Month.reroll(slot,view["token"])
			if not reroll.is_ok():
				printerr("reroll failed ", reroll.get_errors())
				return null
			slot = reroll.get_state()
			continue
		var step := Month.choose(slot,view["token"],best["id"])
		if not step.is_ok():
			printerr("choice failed ",step.get_errors())
			return null
		slot = step.get_state()
	return slot

@warning_ignore("integer_division")
func _plan(slot: Variant, style: String) -> Variant:
	var errors: Array[String] = []
	var plan: Variant = Month.open_plan(slot,errors)
	if plan == null:
		return null
	if style == "naive":
		return plan
	var town: Variant = slot.town
	var p := P3.population_total(town.population)
	var stock: Dictionary = town.stocks
	var storage: Dictionary = town.storage_capacity()
	var m: Dictionary = slot.climate()
	var food_need := P3.ceil_div(p * 45,100)
	var heat_need := P3.ceil_div(p * 10 * int(m["heating_pct"]),10000)
	var heat_winter := P3.ceil_div(p * 20,100)
	var winter := P13S._months_to_winter(int(m["month"]))
	var food_target := food_need * 115 / 100
	if winter > 0 and winter <= 4:
		food_target += maxi(0,mini(int(storage["food"]) * 9 / 10,food_need * 2)-int(stock["food"]))/winter
	var food_rate := maxi(1,P13S._food_rate(slot)*Geo.production_pct(slot.region(),"food")/100)
	var wood_rate := maxi(1,P13S._wood_rate(slot)*Geo.production_pct(slot.region(),"wood")/100)
	var fw := P3.ceil_div(food_target*100,food_rate)
	if winter == 0 or int(stock["food"]) < food_need:
		fw = 1000
	var wood_target := heat_need+10
	if winter > 0 and winter <= 4:
		wood_target += maxi(0,mini(int(storage["wood"])*9/10,heat_winter*3)-int(stock["wood"]))/winter
	var ww := P3.ceil_div(wood_target*100,wood_rate)
	var sw := 4 if int(stock["stone"]) < 40 else 2
	var tight: bool = int(stock["food"]) * 10 < food_need * 12 or int(town.hardship_streak)>0
	var comfortable: bool = int(stock["food"]) >= food_need*3 and int(stock["wood"]) >= heat_winter*2 and int(slot.political["unrest"])<30
	P13S._stance(plan,"taxation","normal" if style != "taxfarm" else ("high" if town.month < 13 else "very_high"))
	P13S._stance(plan,"immigration",("closed" if tight else ("welcoming" if comfortable else "controlled")) if style != "taxfarm" else ("welcoming" if town.month <=24 else "closed"))
	_try(plan,{P14.MILL_WORKERS_ID:0,P14.MILL_COVER_ID:0})
	P13S._staff(plan,slot,{"food":fw if style!="taxfarm" else 1000,"wood":ww,"stone":sw},6 if plan.get_policies()["immigration"]!="closed" else 3,0)
	var edits := {}
	var first := _forecast(slot,plan)
	if not first.is_empty():
		for role in first["cover"]["roles"]:
			if int(role["absent"]) > 0:
				edits[P13S.PlanScript.cover_id(role["id"])] = int(role["absent"])
	_try(plan,edits)
	# Set standing orders based on household needs and visible opening stock, never buying just to sell.
	var trade := {}
	for good in ["food","wood","stone","planks"]:
		trade.merge(P13S._order(good,"off",0,0,"normal",0))
	if style != "taxfarm":
		if int(stock["food"]) < food_need*2:
			trade.merge(P13S._order("food","import",food_need*2,16,"high",0),true)
		elif int(stock["food"]) > int(storage["food"])*8/10:
			trade.merge(P13S._order("food","export",food_need*2,12,"normal",0),true)
		if int(stock["wood"]) < heat_winter:
			trade.merge(P13S._order("wood","import",heat_winter*2+8,12,"high",0),true)
		elif int(stock["wood"]) > int(storage["wood"])*8/10:
			trade.merge(P13S._order("wood","export",heat_winter*2+8,12,"normal",0),true)
		if int(stock["stone"]) < 8:
			trade.merge(P13S._order("stone","import",20,8,"normal",0),true)
		elif int(stock["stone"]) > 40:
			trade.merge(P13S._order("stone","export",40,12,"normal",0),true)
		if style == "trade" and int(stock["wood"]) > heat_winter*2+20:
			var mills: int = mini(plan.get_mill_places(),maxi(0,plan.get_unassigned()-6))
			_try(plan,{P14.MILL_WORKERS_ID:mills,P14.MILL_RESERVE_ID:heat_winter*2+10})
		if style == "trade":
			trade.merge(P13S._order("planks","export",0,20,"normal",0),true)
	_try(plan,trade)
	return plan

func _run(serial: int, style: String, seed_value: int, months: int) -> Dictionary:
	var talents := Legacy.empty_ranks()
	var progression := Prog.empty_ranks()
	if style == "max_legacy":
		for k in talents:
			talents[k]=5
		for k in progression:
			progression[k]=3
	var slot: Variant = Slot.open_p18(0,serial,talents,progression)
	if seed_value != 1250:
		slot.calendar["seed"] = seed_value
		slot.events = RngScript.from_seed(seed_value,CrisisRules.EVENT_STREAM)
		slot.rng = RngScript.from_seed(seed_value,P13Slot.POLITICAL_STREAM)
	var err: Array[String] = []
	var shortages := 0
	var trades := 0
	for i in months:
		if slot.is_finished():
			break
		slot=_choose(slot,style)
		if slot==null:
			err.append("choose error")
			break
		var plan: Variant = _plan(slot,style)
		if plan==null:
			err.append("plan error")
			break
		var simulation := _forecast(slot,plan)
		var step := Month.resolve(slot,plan.freeze())
		if not step.is_ok():
			err.append("seal %d: %s"%[i+1,step.get_errors()])
			break
		if simulation.is_empty():
			err.append("empty forecast")
			break
		if int(simulation["needs"]["food"]["unmet"])>0 or int(simulation["needs"]["heating"]["unmet"])>0:
			shortages+=1
		var trade: Dictionary=simulation["market"]
		trades+=int(trade["earned"])-int(trade["paid"])
		slot=step.get_state()
	if slot==null:
		failures+=1
		return {"serial":serial,"style":style,"errors":err}
	if not err.is_empty():
		failures+=1
	return {"serial":serial,"region":Geo.region_key(slot.region()),"style":style,"seed":seed_value,"status":slot.status,
		"survived":slot.score["survived"],"lp":Legacy.award_lp(slot.total),"score":slot.total,"peak":slot.cards["peak"],"pop":P3.population_total(slot.town.population),
		"identity":slot.cards["ledger"]["specialization"],"affinities":slot.cards["ledger"]["affinity"],"technologies":slot.cards["ledger"]["technologies"],"cards":(slot.cards["history"] as Array).size(),"shortages":shortages,"trade_net":trades,"stocks":slot.town.stocks,"buildings":slot.town.buildings,"errors":err}

func _initialize() -> void:
	var groups: Dictionary={}
	for serial in range(1,1000):
		var key:=Geo.region_key(Geo.region_for_run(serial))
		if not groups.has(key):
			groups[key]=[]
		if groups[key].size()<2:
			groups[key].append(serial)
		if groups.size()==6:
			var ready:=true
			for g in groups.values():
				if g.size()<2:
					ready=false
			if ready:
				break
	var runs:Array=[]
	for style in ["naive","taxfarm","adaptive","trade","max_legacy","spec_agriculture","spec_forestry","spec_mining","spec_trade_craft"]:
		for key in groups:
			for serial in groups[key]:
				var row:=_run(serial,style,1250 if serial == groups[key][0] else 1300,240)
				if row.is_empty():
					failures += 1
				runs.append(row)
				print("p18 calibration ",JSON.stringify(row))
		var total:=0
		var count:=0
		for r in runs:
			if r.get("style")==style and r.has("lp"):
				total+=int(r["lp"])
				count+=1
		print("p18 summary ",style," runs=",count," mean_lp=",float(total)/maxi(1,count))
	print("p18 calibration: ",runs.size()," runs, ",failures," failures")
	quit(0 if failures==0 else 1)
