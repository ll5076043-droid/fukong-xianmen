extends SceneTree
func _init() -> void:
	WorldExtended.JS_COMPAT = true  # v64：对拍 three.js 用旧规则
	var args := OS.get_cmdline_user_args()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out := []
	for c in cases:
		var core := WorldCore.new(c["state"].duplicate(true), c["world"].duplicate(true), int(c["seed"]))
		var snaps := []
		for op in c["ops"]:
			var result: Dictionary
			if op[0] == "metrics":
				var rows := []
				for r in 9:
					for g in core.defs["GK"]:
						rows.append([r, g, core.price(r, g), core.quote(r, g, 0, false), core.quote(r, g, 1, false), core.quote(r, g, 20, false), core.quote(r, g, 20, true)])
				result = {"rows": rows, "power": core.player_power()}
			else:
				result = core.act(op[0], op[1], "player")
			snaps.append({"result": result, "S": core.S.duplicate(true), "W": core.W.duplicate(true), "rn": core.model.rng_n})
		out.append({"name": c["name"], "snaps": snaps})
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("WORLD_CORE_DONE ", out.size())
	quit()
