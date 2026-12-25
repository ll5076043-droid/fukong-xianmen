class_name SectPeaks
extends Node3D
## v86：宗门群峰。v89：近圈几座石柱峰可在「峰脉拓展」里开辟成可建造的峰。主峰浮岛四周加几座高耸的石柱副峰（像小说里的仙门群峰），峰顶有楼阁、松林，
## 近处几座用索桥连到主峰。
## 方位避开五座可建造的峰（按 sect_data 地块中心算），位置用坐标哈希生成，不消耗随机数。

const KINDS := ["vn_palace-hall", "vn_drum-tower", "vn_hexagonal-garden-pavilion", "sh_temple_age3", "vn_chinese-teahouse", "sh_temple_age5"]
var peaks: Array = []        # [{p: 峰顶中心, r, h, kind}]
var bridge_count := 0


## v89：近处一圈副峰的方位与尺寸（只看五座原有峰的地块，不受新加的峰影响），load_data 与 setup 共用，
## 保证可开辟的石柱峰地块和石柱本身对得上。返回 {c0: 主峰地块中心（世界坐标 xz）, near: [{a, dist, r}]}
const BASE_ISLANDS := 5
const NAMES := ["剑隐峰", "丹霞峰", "观星峰", "云栈峰", "落霞峰", "听涛峰", "栖鹤峰", "翠屏峰"]
## 开辟后的增益（与原五峰的 ZONES 相同：在此峰上的这些建筑产出 ×1.2）
const ZONES := [["train", "arena", "forge"], ["alchemy", "field", "pond"], ["cave", "mystic", "library"], ["mine", "wood", "crystal"],
	["array", "tele", "ancestor"], ["beast", "market", "dorm"], ["chuangong", "law", "merit"], ["field", "wood", "mine"]]
const COST := [12000, 18000, 26000, 36000, 48000, 62000, 78000, 96000]
const REP := [5000, 7000, 9500, 12500, 16000, 20000, 25000, 30000]


static func plan(data: Dictionary) -> Dictionary:
	var cen: Dictionary = {}
	var cnt: Dictionary = {}
	for t in data["tiles"]:
		var i := int(t[2])
		if i >= BASE_ISLANDS:
			continue
		cen[i] = cen.get(i, Vector2.ZERO) + Vector2(float(t[0]), float(t[1])) * IslandGen.TILE
		cnt[i] = int(cnt.get(i, 0)) + 1
	var c0: Vector2 = cen.get(0, Vector2.ZERO) / maxf(1.0, float(cnt.get(0, 1)))
	var dirs: Array = []
	for i in cen:
		if int(i) == 0:
			continue
		dirs.append((cen[i] / float(cnt[i]) - c0).angle())
	# 候选方位每 15 度一个，离可建造峰至少 22 度，彼此至少 36 度
	var near: Array = []
	var picks: Array = []
	for k in 24:
		var a := float(k) / 24.0 * TAU - PI + 0.13
		var ok := true
		for d in dirs:
			if absf(angle_difference(a, d)) < deg_to_rad(22.0):
				ok = false
		for q in picks:
			if absf(angle_difference(a, q)) < deg_to_rad(36.0):
				ok = false
		if ok:
			picks.append(a)
	for n in picks.size():
		var main := n == 0
		# v101：可开辟的峰更大（半径 22~28 米），离主峰也相应远一些
		near.append({"a": picks[n], "dist": (150.0 if main else 128.0 + IslandGen.h2(n, 1, 9.0) * 30.0),
			"r": (30.0 if main else 22.0 + IslandGen.h2(n, 2, 9.0) * 6.0)})
	return {"c0": c0, "near": near}


## v89：可开辟的石柱峰 = 近圈里除天柱主峰（第 0 座）外的几座；每座一块圆形地块，峰顶与各峰同高
static func extra_islands(data: Dictionary) -> Array:
	var pl := plan(data)
	var c0: Vector2 = pl["c0"]
	var out: Array = []
	var near: Array = pl["near"]
	var taken: Dictionary = {}
	for t in data["tiles"]:
		for ox in range(-3, 4):
			for oz in range(-3, 4):
				taken[Vector2i(int(t[0]) + ox, int(t[1]) + oz)] = true
	for n in range(1, near.size()):
		if out.size() >= NAMES.size():
			break
		var e: Dictionary = near[n]
		var w := c0 + Vector2.from_angle(float(e["a"])) * float(e["dist"])
		var cx := int(round(w.x / IslandGen.TILE))
		var cz := int(round(w.y / IslandGen.TILE))
		var rt := float(e["r"]) / IslandGen.TILE * 0.82
		var tiles: Array = []
		for dx in range(-int(rt) - 1, int(rt) + 2):
			for dz in range(-int(rt) - 1, int(rt) + 2):
				var dd := Vector2(dx, dz).length()
				if dd <= rt - 0.6 * IslandGen.h2(cx + dx, cz + dz, 4.0) and not taken.has(Vector2i(cx + dx, cz + dz)):
					tiles.append([cx + dx, cz + dz])
		var k := out.size()
		out.append({"name": NAMES[k], "cx": cx, "cz": cz, "tiles": tiles, "a": e["a"], "r": e["r"], "zone": ZONES[k], "cost": COST[k], "rep": REP[k]})
	return out


## data: sect_data（含 tiles）；c0 / rim0：主峰中心与外沿（来自 IslandGen.build_into）；owned：各岛是否已开辟
func setup(data: Dictionary, c0: Vector3, rim0: PackedVector3Array, owned: Array = []) -> void:
	var pl := plan(data)
	var cc: Vector2 = pl["c0"]
	var near: Array = pl["near"]
	var nb := 0
	for isl in data["islands"]:
		if int(isl["id"]) >= BASE_ISLANDS:
			nb += 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in near.size():
		var e: Dictionary = near[n]
		var a: float = e["a"]
		var main := n == 0
		var dist: float = e["dist"]
		var top_r: float = e["r"]
		var top_y := c0.y + (58.0 if main else -8.0 + IslandGen.h2(n, 3, 9.0) * 34.0)
		var height := (220.0 if main else 120.0 + IslandGen.h2(n, 4, 9.0) * 60.0)
		var isl := BASE_ISLANDS + n - 1
		var buildable := not main and n - 1 < nb
		var own := buildable and isl < owned.size() and bool(owned[isl])
		if buildable:
			# 可开辟的峰：峰顶与浮岛同高；开辟后峰顶换成可建造的地块，石柱只露在岛下
			top_y = c0.y - (2.5 if own else 0.4)
			height = 150.0 + IslandGen.h2(n, 4, 9.0) * 40.0
			if own:
				top_r *= 0.9
		var p := Vector3(cc.x + cos(a) * dist, top_y, cc.y + sin(a) * dist)
		if buildable:
			p.x = round(p.x / IslandGen.TILE) * IslandGen.TILE
			p.z = round(p.z / IslandGen.TILE) * IslandGen.TILE
		column(st, p, top_r, height, 17.0 + n * 3.0)
		var pk := {"p": p, "r": top_r, "h": height, "kind": KINDS[0] if main else KINDS[1 + n % (KINDS.size() - 1)], "a": a}
		if buildable:
			pk["isl"] = isl
		if own:
			pk["owned"] = true
		peaks.append(pk)
	# 外圈：更远更高的群峰，连成天际线（不架桥）
	for n in 7:
		var a := float(n) / 7.0 * TAU + 0.4 + IslandGen.h2(n, 5, 9.0) * 0.4
		var dist := 215.0 + IslandGen.h2(n, 6, 9.0) * 60.0
		var top_r := 16.0 + IslandGen.h2(n, 7, 9.0) * 12.0
		var top_y := c0.y + 8.0 + IslandGen.h2(n, 8, 9.0) * 56.0
		var p := Vector3(cc.x + cos(a) * dist, top_y, cc.y + sin(a) * dist)
		column(st, p, top_r, 200.0 + IslandGen.h2(n, 9, 9.0) * 60.0, 61.0 + n * 3.0)
		peaks.append({"p": p, "r": top_r, "h": 220.0, "kind": KINDS[1 + (n + 2) % (KINDS.size() - 1)], "a": a, "outer": true})
	var m := st.commit()
	m.surface_set_material(0, IslandGen.material())
	var mi := MeshInstance3D.new()
	mi.name = "PeakRocks"
	mi.mesh = m
	add_child(mi)
	_tops()


## v101：一座浮岛（原来是上百米高的石柱峰，owner 2026-12-26 要求岛底不要太长）：顶面圆、岛底是浅的倒圆锥，
## 深约顶面半径的 0.8 倍（6~26 米），一两道外凸岩檐、竖向石棱；height 参数不再用。
static func column(st: SurfaceTool, top: Vector3, top_r: float, height: float, seed: float) -> void:
	const SEG := 28
	const RINGS := 14
	var depth := clampf(top_r * 0.8, 6.0, 26.0)
	var rings: Array = []
	for j in RINGS + 1:
		var t := float(j) / float(RINGS)       # 0 底 → 1 顶
		var y := top.y - depth * (1.0 - t)
		var prof := pow(t, 0.55) * (0.92 + 0.08 * sin(t * 7.0 + seed))
		prof += 0.06 * exp(-pow((t - 0.7) * 8.0, 2.0))
		var ring := PackedVector3Array()
		for i in SEG:
			var a := float(i) / float(SEG) * TAU
			var rib := 1.0 + 0.14 * (IslandGen.vnoise(a * 3.0, t * 2.0, seed) - 0.5) * 2.0 + 0.06 * sin(a * 7.0 + seed)
			var r := top_r * maxf(0.05, prof) * rib
			if j == RINGS:
				r = top_r * rib * 0.98
			ring.append(Vector3(top.x + cos(a) * r, y + (IslandGen.vnoise(a * 2.0, seed, 3.0) - 0.5) * 0.9 * t, top.z + sin(a) * r))
		rings.append(ring)
	for j in RINGS:
		var t := float(j) / float(RINGS)
		var t2 := float(j + 1) / float(RINGS)
		var ca := _rock(t, seed)
		var cb := _rock(t2, seed)
		var r0: PackedVector3Array = rings[j]
		var r1: PackedVector3Array = rings[j + 1]
		for i in SEG:
			var i2 := (i + 1) % SEG
			var mid := (r0[i] + r1[i2]) * 0.5
			var out := Vector3(mid.x - top.x, 0, mid.z - top.z).normalized()
			IslandGen.quad4(st, r0[i], r0[i2], r1[i2], r1[i], out, ca, ca, cb, cb)
	# 岛底几根短悬石
	for k in 3:
		var a := seed * 1.7 + float(k) * 2.1
		var rr := top_r * (0.25 + 0.2 * IslandGen.h2(seed, float(k), 8.0))
		var p0 := Vector3(top.x + cos(a) * rr, top.y - depth * 0.55, top.z + sin(a) * rr)
		IslandGen._stalactite(st, p0, top_r * 0.08 + 0.6, depth * (0.35 + 0.3 * IslandGen.h2(float(k), seed, 9.0)), seed + float(k), _rock(0.3, seed), Color(0.26, 0.25, 0.27))
	# 顶面：中心微隆，草色
	var rt: PackedVector3Array = rings[RINGS]
	var cc := top + Vector3.UP * top_r * 0.06
	var g0 := Color(0.42, 0.58, 0.30)
	var g1 := Color(0.36, 0.50, 0.28)
	for i in SEG:
		var i2 := (i + 1) % SEG
		var m0 := rt[i].lerp(cc, 0.5) + Vector3.UP * top_r * 0.03
		var m1 := rt[i2].lerp(cc, 0.5) + Vector3.UP * top_r * 0.03
		IslandGen.quad4(st, rt[i], rt[i2], m1, m0, Vector3.UP, g1, g1, g0, g0)
		IslandGen.tri(st, m0, m1, cc, Vector3.UP, g0)


static func _rock(t: float, seed: float) -> Color:
	var base := Color(0.46, 0.44, 0.42).lerp(Color(0.58, 0.55, 0.50), IslandGen.h2(t * 37.0, seed, 5.0) * 0.6)
	# 靠顶有苔藓、垂草
	return base.lerp(Color(0.34, 0.46, 0.28), smoothstep(0.8, 0.97, t) * 0.7)


func _tops() -> void:
	var trees: Array = []
	var boulders: Array = []
	for n in peaks.size():
		var pk: Dictionary = peaks[n]
		var p: Vector3 = pk["p"]
		var r: float = pk["r"]
		var kind: String = pk["kind"]
		if pk.has("owned"):
			continue
		var y := p.y + r * 0.1
		if GlbKit.has(kind):
			var mi := MeshInstance3D.new()
			mi.name = "PeakHall_%d" % n
			mi.mesh = GlbKit.mesh(kind)
			var w := r * (1.15 if n == 0 else 0.95)
			mi.transform = Transform3D(Basis(Vector3.UP, -float(pk["a"]) - PI * 0.5).scaled(Vector3.ONE * w), Vector3(p.x, y - 0.3, p.z))
			add_child(mi)
		var k := 7 + int(r * 0.35)
		for i in k:
			var a := float(i) / float(k) * TAU + IslandGen.h2(i, n, 21.0)
			var rr := r * (0.72 + IslandGen.h2(n, i, 22.0) * 0.2)
			trees.append(Transform3D(Basis(Vector3.UP, a).scaled(Vector3.ONE * (0.55 + IslandGen.h2(i, n, 23.0) * 0.35)), Vector3(p.x + cos(a) * rr, p.y + r * 0.02, p.z + sin(a) * rr)))
		# v95：峰顶松间散几块实拍山石
		for i in 3:
			var a2 := float(i) / 3.0 * TAU + 0.9 + IslandGen.h2(n, i, 31.0)
			var rr2 := r * (0.5 + IslandGen.h2(i, n, 32.0) * 0.3)
			var sz := 1.2 + IslandGen.h2(n, i, 33.0) * 1.8
			boulders.append(Transform3D(Basis(Vector3.UP, a2).scaled(Vector3.ONE * sz), Vector3(p.x + cos(a2) * rr2, p.y + r * 0.02 - sz * 0.08, p.z + sin(a2) * rr2)))
	_boulders(boulders)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Mainland.pine_mesh(1, 2)   # v93：峰顶迎客松
	mm.instance_count = trees.size()
	for i in trees.size():
		mm.set_instance_transform(i, trees[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "PeakPines"
	mmi.multimesh = mm
	add_child(mmi)


## 近处的副峰用索桥连到主峰外沿（桥面下垂，木板 + 绳栏）
func _bridges(c0: Vector3, rim0: PackedVector3Array) -> void:
	if rim0.is_empty():
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in peaks.size():
		var pk: Dictionary = peaks[n]
		var p: Vector3 = pk["p"]
		if n == 0 or pk.has("outer") or pk.has("owned") or p.y < c0.y - 6.0 or p.y > c0.y + 20.0:
			continue
		var best := INF
		var a := rim0[0]
		for q in rim0:
			var d := Vector2(q.x - p.x, q.z - p.z).length()
			if d < best:
				best = d
				a = q
		if best > 120.0:
			continue
		var dir := Vector3(a.x - p.x, 0, a.z - p.z).normalized()
		var b := p + dir * float(pk["r"]) * 0.9
		SectDeco.bridge(st, a + Vector3.UP * 0.15, b + Vector3.UP * 0.3)
		bridge_count += 1
	if bridge_count == 0:
		return
	var bm := st.commit()
	bm.surface_set_material(0, ArchGen.material())
	var bi := MeshInstance3D.new()
	bi.name = "PeakBridges"
	bi.mesh = bm
	add_child(bi)


## v95：峰顶山石，按变体分批（MultiMesh 一种石头一批）
func _boulders(xs: Array) -> void:
	var vars := Flora.rock_variants()
	if vars.is_empty() or xs.is_empty():
		return
	var per: Array = []
	for i in vars.size():
		per.append([])
	for j in xs.size():
		(per[j % vars.size()] as Array).append(xs[j])
	for i in vars.size():
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = vars[i]
		mm.instance_count = (per[i] as Array).size()
		for j in mm.instance_count:
			mm.set_instance_transform(j, per[i][j])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "PeakRocks_%d" % i
		mmi.multimesh = mm
		add_child(mmi)
