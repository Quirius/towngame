extends SceneTree
## Build-only generator. Regenerate and verify on desktop before exporting.
const Slot := preload("res://domain/p18_state.gd")
const Fixture := preload("res://app/p18_guild_fixture.gd")
const Legacy := preload("res://domain/p11_legacy.gd")
const Prog := preload("res://domain/p18_progression.gd")
const Codec := preload("res://persistence/p18_generation_codec.gd")
const TARGET := "res://fixtures/p18_guild_checkpoint.json"

func _initialize() -> void:
	var initial: Variant = Slot.open_p18(0, Fixture.SERIAL, Legacy.empty_ranks(), Prog.empty_ranks())
	var prepared := Fixture.prepare(initial)
	if prepared.is_empty():
		printerr("Fixture generation failed")
		quit(1)
		return
	var errors: Array[String] = []
	var codec := Codec.new("normal")
	var text := codec.encode(prepared["state"], prepared["outcome"], errors)
	var env: Variant = codec.decode(text)
	if text.is_empty() or not errors.is_empty() or not env.is_valid() or env.get_state().to_text() != prepared["state"].to_text():
		printerr("Fixture generation failed codec round trip: ", errors)
		quit(1)
		return
	var file := FileAccess.open(TARGET, FileAccess.WRITE)
	if file == null:
		printerr("Fixture generation could not open output")
		quit(1)
		return
	file.store_string(text)
	file.close()
	if FileAccess.get_file_as_string(TARGET) != text:
		printerr("Fixture generation output mismatch")
		quit(1)
		return
	print("CHECKPOINT SHA256 ", text.sha256_text(), " bytes=", text.to_utf8_buffer().size())
	quit(0)