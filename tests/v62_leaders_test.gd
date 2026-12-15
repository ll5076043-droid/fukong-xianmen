extends SceneTree
## v62：大地图八方首领换骨骼人物（势力配色、施法待机、覆灭撤下）
var fails := 0


func ok(c: bool, m: String) -> void:
	if c:
		print("OK ", m)
	else:
		fails += 1
		print("FAIL ", m)


func _init() -> void:
	run.call_deferred()


func run() -> void:
	SaveData.dir = "/tmp/v62-leaders/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json"))
	rt.running = false
	main.go("map")
	for i in 10:
		await process_frame
	var mp: Node = main._cur
	var ml: MapLeaders = mp.get("leaders")
	ok(ml != null and ml.nodes.size() == 8, "8 leaders")
	ok(String(rt.world.defs["FAC"][1]["name"]) == "玄女宫" and String(rt.world.defs["FAC"][5]["name"]) == "大周王朝", "faction index order")
	# 每个活着且有领地的势力：首领立在它的第一块领地上
	var shown := 0
	for f in 8:
		var nf: Node3D = ml.nodes[f]
		if nf.visible:
			shown += 1
			var best := 1e9
			var own_ok := false
			for ci in range(1, mp.CENTERS.size()):
				var c: Vector2 = mp.CENTERS[ci]
				var d := Vector2(nf.global_position.x - c.x, nf.global_position.z - c.y).length()
				if d < 1.0:
					var reg: Dictionary = rt.world.W["regions"][mp.REGION_AT[ci]]
					own_ok = (reg["own"] is int or reg["own"] is float) and int(reg["own"]) == f
			ok(own_ok, "leader %d stands on own region" % f)
	ok(shown >= 1, "some leaders shown %d" % shown)
	var n1: Node3D = ml.nodes[5]
	var ap: AnimationPlayer = n1.get_node("AP")
	ok(ap.is_playing() and ap.current_animation == MapLeaders.CLIP, "cast idle playing")
	
	ok(not n1.find_children("Beard", "MeshInstance3D", true, false).is_empty(), "emperor has beard")
	var n7: Node3D = ml.nodes[1]
	ok(n7.find_children("Beard", "MeshInstance3D", true, false).is_empty(), "xuannv no beard")
	var r1 := n1.find_children("Robe", "MeshInstance3D", true, false)
	var r5 := (ml.nodes[0] as Node3D).find_children("Robe", "MeshInstance3D", true, false)
	ok((r1[0] as GeometryInstance3D).get_instance_shader_parameter("robe_col") != (r5[0] as GeometryInstance3D).get_instance_shader_parameter("robe_col"), "faction robe colours differ")
	# 面朝中央
	var nv: Node3D = null
	for f in 8:
		if (ml.nodes[f] as Node3D).visible:
			nv = ml.nodes[f]
			break
	var fz := nv.global_transform.basis.z.normalized()
	var to := (-nv.global_position * Vector3(1, 0, 1)).normalized()
	ok(fz.dot(to) > 0.9, "faces sect island")
	ok(absf(nv.scale.y * 1.82 - MapLeaders.HEIGHT) < 0.5, "colossus height")
	# 旧的纯色低模首领不再进地标合并网格
	ok(not FileAccess.get_file_as_string("res://scenes/map.gd").contains("c.add(LEADERS[i]"), "old block statues removed")
	# 覆灭撤下
	var vis_f := -1
	for f in 8:
		if (ml.nodes[f] as Node3D).visible:
			vis_f = f
			break
	(rt.world.W["fac"][vis_f] as Dictionary)["alive"] = false
	mp.call("_sync_leaders")
	ok(not (ml.nodes[vis_f] as Node3D).visible, "dead faction hidden")
	(rt.world.W["fac"][vis_f] as Dictionary)["alive"] = true
	mp.call("_sync_leaders")
	ok((ml.nodes[vis_f] as Node3D).visible, "back when alive")
	print("V62_LEADERS_ALL_PASS" if fails == 0 else "V62_LEADERS_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
