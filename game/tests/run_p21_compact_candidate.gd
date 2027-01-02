extends SceneTree
## The compact P21 player diagnostic candidate (app/p21_compact_diagnostic.gd)
## in its own process (no scene, no storage), for the cross-process digest
## comparison before its pin: run it in two separate processes and compare
## the "digest" lines. It never pins and never compares with a stored value
## other than PINNED_SHA256 (empty until Stage C2 adds the reviewed digest).
## In Stage C2 its summary becomes the 17th entry line,
## "towngame P21 church replay diagnostic: <summary JSON>".
const D := preload("res://app/p21_compact_diagnostic.gd")


func _initialize() -> void:
	var started := Time.get_ticks_msec()
	var r := D.run()
	print(JSON.stringify(D.summary(r)))
	print("p21 compact candidate status " + D.format_status(r))
	print("p21 compact candidate digest " + str(r.sha256))
	print("p21 compact candidate lines %d months %d" % [int(r.lines), int(r.months)])
	print("p21 compact candidate timing ms=%d (two replays)" % (Time.get_ticks_msec() - started))
	quit(0 if r.ok and r.complete and r.agree else 1)
