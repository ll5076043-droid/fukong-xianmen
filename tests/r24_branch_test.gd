extends SceneTree
## v90：州岛分舵产当州特产（驻守 +1），分舵在宗门远景的州岛上看得到
var fails := 0
func ok(n: String, c: bool, info := "") -> void:
	print(("PASS " if c else "FAIL ") + n + ((" " + info) if info != "" else ""))
	if not c: fails += 1

func _init() -> void:
	run.call_deferred()

func run() -> void:
	var rt := GameRuntime.new()
	root.add_child(rt)
	rt.start(2024)
	rt.running = false
	await process_frame
	var w = rt.world
	var r := 1
	w.W["regions"][r]["own"] = "P"
	w.W["regions"][r]["war"] = 0
	rt.state["res"]["stone"] = 50000.0
	var res: Dictionary = w.act("branch.build", {"r": r}, "ui")
	ok("build", w.ensure()["br"].has("1"), str(res))
	var prod: Array = w.defs["REG"][r]["prod"]
	var before := 0
	for g in prod: before += w.have(g)
	ok("qty_l1", w.branch_special_qty(r) == 1)
	w.branch_daily()
	var after := 0
	for g in prod: after += w.have(g)
	ok("special_daily", after == before + 1, "%d -> %d" % [before, after])
	ok("spec_count", int(w.ensure()["br"]["1"].get("spec", 0)) == 1)
	w.act("branch.upgrade", {"r": r}, "ui")
	w.W["missions"].append({"id": 999, "k": "garrison", "r": r, "ph": "stay", "p": 0.0})
	ok("qty_l2_garrison", w.branch_special_qty(r) == 3, str(w.branch_special_qty(r)))
	w.W["regions"][r]["war"] = 1
	ok("qty_war_half", w.branch_special_qty(r) == 1)
	w.W["regions"][r]["war"] = 0
	var wi := WorldIsles.new()
	wi.runtime = rt
	root.add_child(wi)
	await process_frame
	wi.sync()
	var it: Dictionary = wi.isles[r]
	var bra: Node3D = it["branch"]
	ok("branch_visible", bra.visible and bra.get_node_or_null("BranchFlag") != null)
	ok("branch_hall", bra.get_node_or_null("BranchHall") != null)
	ok("branch_label", (it["label"] as Label3D).text.contains("分舵 2 级") and (it["label"] as Label3D).text.contains("驻守"), (it["label"] as Label3D).text)
	var other: Dictionary = wi.isles[2]
	ok("no_branch_elsewhere", not (other["branch"] as Node3D).visible)
	# JS 对照模式不产特产
	WorldExtended.JS_COMPAT = true
	var b2 := 0
	for g in prod: b2 += w.have(g)
	w.branch_daily()
	var a2 := 0
	for g in prod: a2 += w.have(g)
	ok("js_compat_unchanged", a2 == b2)
	WorldExtended.JS_COMPAT = false
	wi.queue_free()
	rt.queue_free()
	await process_frame
	print("R24_BRANCH_ALL_PASS" if fails == 0 else "R24_BRANCH_FAIL %d" % fails)
	quit(1 if fails else 0)
