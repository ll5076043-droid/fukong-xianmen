extends SceneTree
## 2b 数值对照（Godot 侧）：godot --headless --path . --script res://tests/sim_gd.gd -- <场景.json> <种子> <tick 数> <输出.json>

func _init() -> void:
	WorldExtended.JS_COMPAT = true  # v73：对拍 three.js 用旧规则（天气 45 秒一换）
	var a := OS.get_cmdline_user_args()
	var d: Dictionary = JSON.parse_string(FileAccess.get_file_as_string(a[0]))
	var seed := int(a[1])
	var n := int(a[2])
	var S := SaveData.apply(SaveData.migrate(d.duplicate(true)))
	if d.has("_rt"):
		for i in d["_rt"].size():
			var r: Dictionary = d["_rt"][i]
			var x: Dictionary = S["disciples"][i]
			for k in ["rank", "peak", "realm", "xp", "secl"]:
				x[k] = r[k]
	if d.has("_edict"):
		S["edict"] = d["_edict"].duplicate(true)
	S["_tide"] = {"on": 0, "t": 0, "next": 150}
	S["_tideMul"] = 1.0
	S["_orbs"] = 0
	var sim := SectSim.new(S, seed, SectSim.load_data())
	var snaps := []
	for i in n:
		sim.step()
		var ach: Array = S["ach"].keys()
		ach.sort()
		snaps.append({"tick": S["tickN"], "rn": sim.rng_n, "day": S["day"], "t": S["t"], "res": S["res"].duplicate(), "rep": S["rep"], "evT": S["evT"],
			"wx": S["wx"], "wxT": S["wxT"], "brk": S["stats"].get("break", 0), "fail": S["stats"].get("fail", 0),
			"charge": S["edict"]["charge"], "buffT": S["edict"]["buffT"], "ach": ",".join(ach),
			"ds": S["disciples"].map(func(x): return [x["realm"], x["xp"], x["secl"], x["job"], x["isl"], x.get("nb", 0)])})
	var f := FileAccess.open(a[3], FileAccess.WRITE)
	f.store_string(JSON.stringify({"snaps": snaps, "events": sim.events}))
	f.close()
	print("GD_DONE ", snaps.size())
	quit()
