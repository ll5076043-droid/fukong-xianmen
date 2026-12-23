extends SceneTree
## v91：名山历练（八州各一座名山；修为、灵材、声望；地图飞往山上）
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	print(("PASS " if c else "FAIL ") + n + ((" " + info) if info != "" else ""))
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2025)
	rt.running = false
	await process_frame
	var w = rt.world
	ok("eight_mounts", WorldMissions.MOUNTS.size() == 8)
	var regs := {}
	for mt in WorldMissions.MOUNTS:
		regs[int(mt[1])] = true
		ok("gift_" + str(mt[0]), w.defs["GOODS"].has(str(mt[5])))
	ok("one_per_zhou", regs.size() == 8 and not regs.has(4))
	var ti := 7   # 泰山
	ok("wrong_region", w.dispatch("train", 1, {"mt": ti}).has("err"))
	var res: Dictionary = w.dispatch("train", 8, {"mt": ti})
	ok("dispatch", res.get("ok", false), str(res))
	var m: Dictionary = res["m"]
	ok("dest", w.dest_name(m) == "泰山")
	var d: Dictionary = w.disciple(m["seed"])
	d["xp"] = 0.0
	var before: int = w.have("talis")
	var rep0: float = float(rt.state["rep"])
	w.stay_end(m)
	var need: float = SectSim.XP_NEED[int(d["realm"])]
	if m["hurt"]:
		ok("xp_hurt", absf(d["xp"] - need * 0.3) < 0.01)
	else:
		ok("xp_mount", absf(d["xp"] - need * WorldMissions.MOUNT_XP) < 0.01, "%f" % d["xp"])
	ok("gift", w.have("talis") == before + 3, "%d -> %d" % [before, w.have("talis")])
	ok("rep", float(rt.state["rep"]) >= rep0 + 2.0)
	w.mission_home(m)
	ok("history", JSON.stringify(w.profile(d)["h"]).contains("历练于泰山"), JSON.stringify(w.profile(d)["h"]))
	# 寻常历练不变
	var r2: Dictionary = w.dispatch("train", 1, {})
	ok("plain_train", r2.get("ok", false) and not r2["m"].has("mt") and w.dest_name(r2["m"]) == "冀州")
	# 地图目的地
	var mp: Node3D = load("res://scenes/map.gd").new()
	var tgt: Vector2 = mp.mission_target(m)
	var exp: Vector2 = Geo.lonlat_to_km(Vector2(117.1, 36.25)) * (650.0 / (2.0 * Geo.HALF))
	ok("map_target", tgt.distance_to(exp) < 0.01)
	ok("map_plain_target", mp.mission_target(r2["m"]).distance_to(mp.CENTERS[1]) < 0.01)
	mp.free()
	rt.queue_free()
	await process_frame
	print("R25_MOUNT_ALL_PASS" if fails == 0 else "R25_MOUNT_FAIL %d" % fails)
	quit(1 if fails else 0)
