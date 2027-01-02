extends SceneTree
## Build-only generator of the Holy Patronage checkpoint (run on desktop from
## the checkout, after SERIAL and POLICY are set; regenerate and re-pin after
## any rule change). Writes res://fixtures/p21_patronage_checkpoint.json, the
## canonical P21 envelope of the warm-up's last Seal from the real preparation
## (opening generation 0), and prints the three constants to set in
## app/p21_patronage_fixture.gd:
##
##   godot --headless --path game --script res://tests/generate_p21_patronage_checkpoint.gd
const F := preload("res://app/p21_patronage_fixture.gd")
const Codec := preload("res://persistence/p21_generation_codec.gd")


func _initialize() -> void:
	if not F.has_route():
		printerr("No route: set SERIAL and POLICY from tests/run_p21_patronage_search.gd first")
		quit(1)
		return
	var started := Time.get_ticks_msec()
	var prepared := F.prepare(F.opening(0))
	if prepared.is_empty():
		printerr("Checkpoint generation failed: the warm-up did not reach the Church milestone")
		quit(1)
		return
	var errors: Array[String] = []
	var codec := Codec.new("normal")
	var text := codec.encode(prepared["state"], prepared["outcome"], errors)
	var env: Variant = codec.decode(text)
	if text.is_empty() or not errors.is_empty() or not env.is_valid() or env.get_state().to_text() != prepared["state"].to_text():
		printerr("Checkpoint generation failed the codec round trip: ", errors)
		quit(1)
		return
	DirAccess.make_dir_recursive_absolute("res://fixtures")
	var file := FileAccess.open(F.CHECKPOINT_PATH, FileAccess.WRITE)
	if file == null:
		printerr("Checkpoint generation could not open ", F.CHECKPOINT_PATH)
		quit(1)
		return
	file.store_string(text)
	file.close()
	if FileAccess.get_file_as_string(F.CHECKPOINT_PATH) != text:
		printerr("Checkpoint generation output mismatch")
		quit(1)
		return
	var before: Dictionary = JSON.parse_string(text)["before"]
	print("p21 patronage checkpoint month=%d generation=%d ms=%d" % [prepared["state"].town.month, prepared["state"].generation, Time.get_ticks_msec() - started])
	print("const CHECKPOINT_SHA256 := \"%s\"" % text.sha256_text())
	print("const CHECKPOINT_BYTES := %d" % text.to_utf8_buffer().size())
	print("const CHECKPOINT_BEFORE_GENERATION := %s" % before["generation"])
	quit(0)
