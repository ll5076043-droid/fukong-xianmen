extends SceneTree
func _init() -> void:
	WorldExtended.JS_COMPAT = true  # v64：对拍 three.js 用旧规则
	var a := OS.get_cmdline_user_args()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var out := []
	for c in cases:
		var s := SaveData.new_state()
		for k in c["state"]:
			s[k] = c["state"][k].duplicate(true) if c["state"][k] is Array or c["state"][k] is Dictionary else c["state"][k]
		var rng := Mulberry32.new(int(c["seed"]))
		var actions := SectActions.new(s, rng.next)
		var snaps := []
		for op in c["ops"]:
			if op is String and op == "recruit":
				actions.recruit()
			else:
				actions.promote(int(op))
			snaps.append({"cap": actions.capacity(), "cost": actions.recruit_cost(), "res": s["res"].duplicate(), "rep": s["rep"], "ds": s["disciples"].map(func(d): return [d["seed"],d["rank"],d["realm"],d["name"],d["comp"],d["bone"]])})
		out.append({"name": c["name"], "snaps": snaps})
	var f := FileAccess.open(a[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("ACTIONS_GD_DONE ", out.size())
	quit()
