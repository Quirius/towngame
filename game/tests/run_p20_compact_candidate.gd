extends SceneTree
## The compact P20 player diagnostic (app/p20_compact_diagnostic.gd) in its
## own process (no scene, no storage), for the cross-process digest
## comparison before its pin: run it in two separate processes and compare
## the "digest" lines. It never pins and never compares with a stored value
## other than PINNED_SHA256 (empty until Stage C2 adds the reviewed digest).
const D := preload("res://app/p20_compact_diagnostic.gd")


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var r := D.run()
	print(JSON.stringify(D.summary(r)))
	print("p20 compact candidate status " + D.format_status(r))
	print("p20 compact candidate digest " + str(r.sha256))
	print("p20 compact candidate lines %d months %d" % [int(r.lines), int(r.months)])
	print("p20 compact candidate timing ms=%d (two replays)" % (Time.get_ticks_msec() - started))
	quit(0 if r.ok and r.complete and r.agree else 1)
