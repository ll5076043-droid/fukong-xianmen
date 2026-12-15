extends SceneTree
func _init() -> void:
	WorldExtended.JS_COMPAT = true  # v64：对拍 three.js 用旧规则
	var args := OS.get_cmdline_user_args()
	var cases: Array = JSON.parse_string(FileAccess.get_file_as_string(args[0]))
	var out := []
	var pure := true
	for c in cases:
		var model := WorldState.new(c["state"], int(c["seed"]))
		var raw: Variant = c.get("raw")
		var before: Variant = raw.duplicate(true) if raw is Dictionary or raw is Array else raw
		var w: Variant = model.new_world() if c["op"] == "new" else model.sanitize(raw)
		if c["op"] == "sanitize" and raw != before:
			pure = false
		out.append({"name": c["name"], "world": w, "rn": model.rng_n})
	var f := FileAccess.open(args[1], FileAccess.WRITE)
	f.store_string(JSON.stringify(out))
	f.close()
	print("WORLD_STATE_DONE ", out.size(), " RAW_UNCHANGED=", pure)
	quit(0 if pure else 1)
