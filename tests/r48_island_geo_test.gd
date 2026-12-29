extends SceneTree
## 重制 M1-B：浮岛崖壁朝向/缺面诊断。凹岸、内孔、分离小岛的崖壁三角形法线必须朝向空格一侧；
## 岛面（经营地面）三角形与基线完全一致。
var fails := 0

func ok(name: String, c: bool, info := "") -> void:
	if c: print("PASS ", name, " ", info)
	else:
		fails += 1
		print("FAIL ", name, " ", info)

func _init() -> void:
	run.call_deferred()

func shapes() -> Dictionary:
	var sh := {}
	sh["single"] = [Vector2i(0, 0)]
	var L: Array = []
	for x in 6: L.append(Vector2i(x, 0))
	for z in range(1, 6): L.append(Vector2i(0, z))
	sh["L"] = L
	var U: Array = []
	for x in 7:
		for z in 7:
			if not (x >= 2 and x <= 4 and z <= 4): U.append(Vector2i(x, z))
	sh["U"] = U
	var ring: Array = []
	for x in 8:
		for z in 8:
			if not (x >= 3 and x <= 4 and z >= 3 and z <= 4): ring.append(Vector2i(x, z))
	sh["hole"] = ring
	var two: Array = IslandGen.blob(2).duplicate()
	for t in IslandGen.blob(1): two.append(t + Vector2i(9, 0))
	sh["split"] = two
	sh["blob4"] = IslandGen.blob(4)
	return sh

func land(tset: Dictionary, x: float, z: float) -> bool:
	return tset.has(Vector2i(floori((x + 1.0) / 2.0), floori((z + 1.0) / 2.0)))

func run() -> void:
	var sh := shapes()
	var base_path := "res://tests/data/r48_top_hash.json"
	var base: Dictionary = {}
	if FileAccess.file_exists(base_path):
		base = JSON.parse_string(FileAccess.get_file_as_string(base_path))
	var hashes := {}
	for name in sh:
		var tiles: Array = sh[name]
		var tset := {}
		for t in tiles: tset[t] = true
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		var r: Dictionary = IslandGen.build_into(st, tiles, 11.0, 1.0, 0)
		var arr := st.commit().surface_get_arrays(0)
		var V: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var bad := 0
		var walls := 0
		var degen := 0
		var nonfinite := 0
		var miny := 0.0
		for i in range(0, V.size(), 3):
			var a := V[i]; var b := V[i + 1]; var c := V[i + 2]
			for v in [a, b, c]:
				if not (is_finite(v.x) and is_finite(v.y) and is_finite(v.z)): nonfinite += 1
				miny = minf(miny, v.y)
			var n := (c - a).cross(b - a)
			if n.length() < 1e-6:
				degen += 1
				continue
			n = n.normalized()
			if absf(n.y) > 0.75: continue
			var m := (a + b + c) / 3.0
			if m.y < -0.05 - 0.0 and m.y > -0.9 or m.y > -0.05:
				# 只查上沿带（岛面附近），这里对着的一定是空格
				walls += 1
				var hn := Vector2(n.x, n.z).normalized()
				var p_out := Vector2(m.x, m.z) + hn * 0.7
				var p_in := Vector2(m.x, m.z) - hn * 0.7
				if land(tset, p_out.x, p_out.y) and not land(tset, p_in.x, p_in.y):
					bad += 1
		var h := str(hash(r["top_tris"]))
		hashes[name] = h
		ok(name + "_walls_face_out", walls > 0 and bad == 0, "walls=%d bad=%d tris=%d miny=%.1f" % [walls, bad, V.size() / 3, miny])
		ok(name + "_finite", nonfinite == 0)
		ok(name + "_no_degenerate", degen == 0, "degen=%d" % degen)
		if base.has(name):
			ok(name + "_top_unchanged", str(base[name]) == h)
	if base.is_empty() or OS.has_environment("R48_WRITE"):
		DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path("res://tests/data"))
		var f := FileAccess.open(base_path, FileAccess.WRITE)
		f.store_string(JSON.stringify(hashes))
		f.close()
		print("wrote baseline hashes")
	print("R48_ISLAND_GEO_ALL_PASS" if fails == 0 else "R48_ISLAND_GEO_FAILS %d" % fails)
	quit(0 if fails == 0 else 1)
