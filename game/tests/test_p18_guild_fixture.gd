extends SceneTree
const Slot := preload("res://domain/p18_state.gd")
const M := preload("res://domain/p18_month.gd")
const F := preload("res://app/p18_guild_fixture.gd")
const L := preload("res://domain/p11_legacy.gd")
const P := preload("res://domain/p18_progression.gd")
const Codec := preload("res://persistence/p18_generation_codec.gd")
var checks:=0
var failures:=0
func ck(ok:bool,label:String)->void:
	checks+=1
	if not ok:
		failures+=1
		printerr("FAIL: "+label)
func _initialize()->void:
	var asset:=FileAccess.get_file_as_string(F.CHECKPOINT_PATH)
	ck(asset.to_utf8_buffer().size()==F.CHECKPOINT_BYTES and asset.sha256_text()==F.CHECKPOINT_SHA256,"packaged checkpoint byte pin")
	for offset in [0,100,1000000]:
		var initial:Variant=Slot.open_p18(offset,F.SERIAL,L.empty_ranks(),P.empty_ranks())
		var opening_text:String=initial.to_text()
		var slow:=F.prepare(initial)
		var fast:=F.prepare_fast(initial)
		ck(not slow.is_empty() and not fast.is_empty() and fast.get("checkpoint_used",false),"actual fast path used at offset %d"%offset)
		if slow.is_empty() or fast.is_empty():continue
		ck(fast["state"].to_text()==slow["state"].to_text(),"identical canonical full state at offset %d"%offset)
		ck(JSON.stringify(fast["outcome"],"",true)==JSON.stringify(slow["outcome"],"",true),"identical exact outcome at offset %d"%offset)
		ck(initial.to_text()==opening_text,"preparation does not mutate opening")
		var err:Array[String]=[]
		var codec:=Codec.new("normal")
		var exact:=codec.encode(fast["state"],fast["outcome"],err)
		ck(not exact.is_empty() and err.is_empty(),"fast prepared state strict persistence accepted")
		if offset==0:
			ck(exact==asset,"slow oracle reproduces checked-in checkpoint bytes")
			ck(F.prepare_from_checkpoint(initial,"{}").is_empty(),"shortened resource rejected")
			var tampered:=asset.substr(0,asset.length()-1)+"!"
			ck(tampered.length()==asset.length() and F.prepare_from_checkpoint(initial,tampered).is_empty(),"same-sized tampered resource rejected")
			var fallback:=F.prepare_fast(initial,"res://fixtures/absent_test_checkpoint.json")
			ck(not fallback.is_empty() and not fallback.has("checkpoint_used"),"missing asset falls back to authentic simulation")
			if not fallback.is_empty():
				ck(fallback["state"].to_text()==slow["state"].to_text(),"fallback is canonical")
	var other:Variant=Slot.open_p18(0,F.SERIAL+1,L.empty_ranks(),P.empty_ranks())
	ck(F.prepare_from_checkpoint(other,asset).is_empty(),"other runs refuse the practice asset")
	var ranks:=L.empty_ranks()
	ranks["food"]=1
	var unequal:Variant=Slot.open_p18(0,F.SERIAL,ranks,P.empty_ranks())
	ck(F.prepare_from_checkpoint(unequal,asset).is_empty(),"incompatible opening refuses the asset")
	for token in [0,100]:
		var initial:Variant=Slot.open_p18(token,F.SERIAL,L.empty_ranks(),P.empty_ranks())
		var prep:=F.prepare(initial)
		ck(not prep.is_empty(),"real checkpoint constructed")
		if prep.is_empty():continue
		var state:Variant=prep["state"]
		var err:Array[String]=[]
		var codec:=Codec.new("normal")
		var text:=codec.encode(state,prep["outcome"],err)
		ck(not text.is_empty() and err.is_empty(),"ordinary generation codec accepts prepared Seal")
		if text.is_empty():continue
		var recovered:Variant=codec.decode(text)
		ck(recovered.is_valid() and recovered.get_state().to_text()==state.to_text(),"exact restored prepared state")
		ck(state.started==token and state.town.month==F.START_MONTH and state.cards["history"].size()==8,"generation offset, month and history")
		# Players can refuse specialization and select an economically useful basic
		# Market instead, expanding actual trade capacity while staying unlocked.
		var choice := M.offer_view(state)
		var alternate: Variant = M.choose(state, choice["token"], "market")
		ck(alternate.is_ok(),"non-lock basic Market is a real eligible alternative")
		if alternate.is_ok():
			var generalist: Variant = alternate.get_state()
			ck(generalist.cards["ledger"]["specialization"]["primary"] == "none", "refusing lock leaves identity open")
			ck(generalist.town.trade_capacity() > state.town.trade_capacity(), "survival choice actually expands trade capacity")
			ck(state.cards["ledger"]["specialization"]["primary"] == "none" and state.cards["ledger"]["affinity"]["agriculture"]==3,"alternate branch cannot mutate original")
		var route:=0
		while route<F.ROUTE.size() and state.town.month<=F.DEADLINE:
			var view:=M.offer_view(state)
			if not view.is_empty():
				var step:Variant=M.choose(state,view["token"],F.ROUTE[route])
				ck(step.is_ok(),"actual offered card "+F.ROUTE[route])
				if not step.is_ok():break
				state=step.get_state()
				route+=1
				if route==F.ROUTE.size():break
			var plan:Variant=F.suggested_plan(state)
			var seal:Variant=M.resolve(state,plan.freeze())
			ck(seal.is_ok(),"actual practice Seal")
			if not seal.is_ok():break
			state=seal.get_state()
		ck(route==F.ROUTE.size() and state.cards["ledger"]["specialization"]["primary"]=="agriculture" and int(state.cards["ledger"]["specialization"]["tier"])>=2 and int(state.cards["ledger"]["claims"]["shelterbelts"])==1,"goal in real simulation")
		ck(state.town.month==35,"exact shortest observed route")
	print("Guild fixture: %d checks, %d failures"%[checks,failures])
	quit(0 if failures==0 else 1)
