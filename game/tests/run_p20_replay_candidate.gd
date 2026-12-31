extends SceneTree
## The P20 replay diagnostic candidate in its own process (no scene, no
## storage), for the cross-process digest comparison before any pin: run it
## in two separate processes and compare the "digest" lines. It never pins
## and never compares with a stored value (PINNED_SHA256 is empty until
## Stage C2).
const D := preload("res://app/p20_replay_diagnostic.gd")


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var r := D.run()
	print(JSON.stringify(D.summary(r)))
	print("p20 replay candidate status " + D.format_status(r))
	print("p20 replay candidate digest " + str(r.sha256))
	print("p20 replay candidate timing ms=%d (two replays)" % (Time.get_ticks_msec() - started))
	quit(0 if r.ok and r.complete and r.agree else 1)
