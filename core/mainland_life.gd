class_name MainlandLife
extends Node3D
## v102：云下九州"活起来"——只读世界模拟（runtime.world），不改存档、不用游戏随机数。
## · 战事：交战双方各出一支军队，攻方从己方最近的州城行军到对方前线州城外扎营，守方列阵城门前；
##   打了一仗（战绩变化）扬起烟尘；被围的州城冒烟起火；与本宗交战时敌军开到宗门正下方（豫州）。
## · 商队：相邻州城之间的商路，按两城繁荣度出一到两支（马匹 + 挑夫），交战即停。
## · 村民：各村三五成群在村口走动。
## · 出征：派出的弟子从浮岛御剑飞到目的州城（名山历练飞往山上），停留时在城上空盘旋，回程飞回。
## · 来访：他方来访事件待处理时，该势力三名使者从自家州城御剑飞到宗门山门外候着。
## · 分舵：本宗在某州设分舵，城门外起一座本宗殿宇。
## 人物和马是 tools/bake_figures.gd 烘焙的减面静态姿势（MultiMesh，一支队伍一次绘制，四帧换着播出步伐）。

const FIG_K := 3.0                # 人物放大（与大陆建筑放大 B_K 一致，远看得见）
const WALK_V := 4.2               # 行走速度（米/秒，按放大后的步幅）
const MARCH_V := 6.0              # 行军速度
const FLY_LIFT := 30.0            # 御剑落在城上空的高度
const SECT_GATE := Vector3(0, 3.0, 36.0)
const SECT_DEPART := Vector3(0, 2.0, 30.0)
const STEP_T := 0.16              # 换步帧间隔
const OUR_ROBE := Color(0.93, 0.95, 0.97)
const CIVIL := [Color(0.55, 0.45, 0.33), Color(0.42, 0.48, 0.55), Color(0.62, 0.56, 0.44), Color(0.36, 0.42, 0.34), Color(0.66, 0.60, 0.52)]

var ml: Mainland
var runtime: GameRuntime
var frames := {}                  # 名 -> ArrayMesh
var mat_fig: ShaderMaterial
var mat_smoke: ShaderMaterial
var _clock := 0.0
var _step_acc := 0.0
var _step := 0
var _sync_acc := 99.0
var _upd_acc := 0.0

# 各类人群（MultiMesh）
var army_mm: Dictionary = {}      # war key -> {"att": Crowd, "def": Crowd, "ban": MultiMeshInstance3D, ...}
var caravans: Array = []          # [{a, b, path, horses: Crowd, men: Crowd, t, on}]
var villagers: Array = []         # [Crowd, Crowd]
var _vill_groups: Array = []      # [{c: Vector3, r, ring: PackedVector3Array, ph}]
var flyers: MultiMeshInstance3D
var swords: MultiMeshInstance3D
var trails: MultiMeshInstance3D
var smokes: Node3D
var branches: Node3D
var envoys: Dictionary = {}       # ev uid -> {f, t0, from}
var _missions: Array = []
var _br_sig := ""
var _smoke_sig := ""
var _puffs: Array = []            # [{node, t}]
var _war_score: Dictionary = {}

# 测试/截图读数
var army_count := 0
var soldier_count := 0
var caravan_on := 0
var villager_count := 0
var flyer_count := 0
var flyer_pos := PackedVector3Array()
var envoy_count := 0
var siege_count := 0
var branch_count := 0
var traveler_count := 0
var gate_count := 0
var tag_count := 0
var travel: Crowd                 # v103：九州里赶路的人物（游侠、刀客……）
var gate_folk: Crowd              # v103：找上门的凡人武者，候在山门外
var tags: Node3D                  # v103：云海上的小字标注
var _tag_pool: Array = []
var _trav: Array = []             # [{n, from, to, t, path, len}]


## 一群同样姿势的人：一个 MultiMesh，换 mesh 播步伐
class Crowd:
	var mi: MultiMeshInstance3D
	var mm: MultiMesh
	var fr: Array
	var ph := 0

	func _init(parent: Node3D, nm: String, meshes: Array, n: int, mat: Material, phase := 0) -> void:
		fr = meshes
		ph = phase
		mm = MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true     # 兼容渲染器里 COLOR 会乘实例色：不给就是全黑，所以统一给白
		mm.mesh = fr[ph % fr.size()]
		mm.instance_count = n
		for i in n:
			mm.set_instance_color(i, Color(1, 1, 1, 1))
		mm.visible_instance_count = 0
		mi = MultiMeshInstance3D.new()
		mi.name = nm
		mi.multimesh = mm
		mi.material_override = mat
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mi)

	func step(s: int) -> void:
		if fr.size() > 1:
			mm.mesh = fr[(s + ph) % fr.size()]

	var first := Vector3.INF      # 第一个人的位置（测试读数；无头渲染读不回 MultiMesh）

	func put(i: int, p: Vector3, yaw: float, col: Color, k: float) -> void:
		if i == 0:
			first = p
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * k), p))
		mm.set_instance_custom_data(i, col)


func setup(mainland: Mainland, rt: GameRuntime) -> void:
	ml = mainland
	runtime = rt
	name = "Life"
	_load_frames()
	mat_fig = ShaderMaterial.new()
	mat_fig.shader = load("res://core/figure.gdshader")
	mat_smoke = ShaderMaterial.new()
	mat_smoke.shader = load("res://core/smoke.gdshader")
	smokes = Node3D.new()
	smokes.name = "Smokes"
	add_child(smokes)
	branches = Node3D.new()
	branches.name = "Branches"
	add_child(branches)
	_build_villagers()
	_build_caravans()
	_build_flyers()
	travel = Crowd.new(self, "Travelers", walk(1), 16, mat_fig, 2)
	gate_folk = Crowd.new(self, "GateFolk", pose("fig_idle_0"), 8, mat_fig)
	tags = Node3D.new()
	tags.name = "Tags"
	add_child(tags)
	sync()


func _load_frames() -> void:
	for nm in ["fig_walk0_0", "fig_walk0_1", "fig_walk0_2", "fig_walk0_3", "fig_walk1_0", "fig_walk1_1", "fig_walk1_2", "fig_walk1_3",
			"fig_idle_0", "fig_idle_1", "fig_guard_0", "fig_guard_1", "fig_fly_0", "fig_fly_1", "horse_walk0", "horse_walk1", "horse_walk2", "horse_walk3"]:
		var p := "res://models/mainland/%s.res" % nm
		if ResourceLoader.exists(p):
			frames[nm] = load(p)
	if not frames.has("fig_walk0_0"):
		var cap := CapsuleMesh.new()
		cap.radius = 0.25
		cap.height = 1.8
		for nm in ["fig_walk0_0", "fig_idle_0", "fig_guard_0", "fig_fly_0", "horse_walk0"]:
			frames[nm] = cap
	frames["banner"] = _banner_mesh()
	frames["sword"] = _sword_mesh()
	frames["trail"] = _trail_mesh()


func walk(g: int) -> Array:
	var out: Array = []
	for f in 4:
		var k := "fig_walk%d_%d" % [g, f]
		if frames.has(k):
			out.append(frames[k])
	if out.is_empty():
		out.append(frames["fig_walk0_0"])
	return out


func pose(nm: String) -> Array:
	return [frames.get(nm, frames["fig_walk0_0"])]


func horse() -> Array:
	var out: Array = []
	for f in 4:
		if frames.has("horse_walk%d" % f):
			out.append(frames["horse_walk%d" % f])
	return out if not out.is_empty() else [frames["horse_walk0"]]


## 军旗：旗杆 + 一面旗（顶点色 alpha=1 处按实例色染势力色）
func _banner_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.30, 0.22, 0.14, 0.0))
	_box(st, Vector3(0, 1.6, 0), Vector3(0.05, 1.6, 0.05))
	st.set_color(Color(1, 1, 1, 1))
	_box(st, Vector3(0.36, 2.75, 0), Vector3(0.34, 0.42, 0.012))
	st.set_color(Color(0.85, 0.70, 0.35, 0.0))
	_box(st, Vector3(0, 3.24, 0), Vector3(0.07, 0.06, 0.07))
	st.generate_normals()
	return st.commit()


func _sword_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_color(Color(0.82, 0.90, 1.0, 0.0))
	_box(st, Vector3(0, -0.04, 0.1), Vector3(0.07, 0.025, 0.62))
	st.set_color(Color(0.75, 0.62, 0.30, 0.0))
	_box(st, Vector3(0, -0.04, -0.58), Vector3(0.16, 0.035, 0.05))
	st.generate_normals()
	return st.commit()


## 剑光尾迹：沿 -z 拖长的细长面片（加亮、半透明）
func _trail_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var L := 9.0
	for q in [[Vector3(-0.35, 0, 0), Vector3(0.35, 0, 0), Vector3(0.0, 0, -L)], [Vector3(0, -0.3, 0), Vector3(0, 0.3, 0), Vector3(0, 0, -L)]]:
		st.set_color(Color(0.75, 0.95, 1.0, 0.9))
		st.set_uv(Vector2(0, 0))
		st.add_vertex(q[0])
		st.set_uv(Vector2(1, 0))
		st.add_vertex(q[1])
		st.set_color(Color(0.75, 0.95, 1.0, 0.0))
		st.set_uv(Vector2(0.5, 1))
		st.add_vertex(q[2])
	return st.commit()


static func _box(st: SurfaceTool, c: Vector3, h: Vector3) -> void:
	var v := [Vector3(-1, -1, -1), Vector3(1, -1, -1), Vector3(1, 1, -1), Vector3(-1, 1, -1), Vector3(-1, -1, 1), Vector3(1, -1, 1), Vector3(1, 1, 1), Vector3(-1, 1, 1)]
	var f := [[0, 3, 2, 1], [4, 5, 6, 7], [0, 4, 7, 3], [1, 2, 6, 5], [3, 7, 6, 2], [0, 1, 5, 4]]
	for q in f:
		var p: Array = []
		for i in q:
			p.append(c + (v[i] as Vector3) * h)
		st.add_vertex(p[0]); st.add_vertex(p[1]); st.add_vertex(p[2])
		st.add_vertex(p[0]); st.add_vertex(p[2]); st.add_vertex(p[3])


# ---------- 地面与路径 ----------

func gy(x: float, z: float) -> float:
	return ml.height(x, z)


## 两点间沿地面的路径（每 12 米一个采样点，高度事先算好）
func path(a: Vector3, b: Vector3) -> PackedVector3Array:
	var n := clampi(int(Vector2(a.x - b.x, a.z - b.z).length() / 12.0), 2, 120)
	var out := PackedVector3Array()
	for i in n + 1:
		var t := float(i) / float(n)
		var x := lerpf(a.x, b.x, t)
		var z := lerpf(a.z, b.z, t)
		out.append(Vector3(x, gy(x, z), z))
	return out


static func path_len(p: PackedVector3Array) -> float:
	var L := 0.0
	for i in p.size() - 1:
		L += p[i].distance_to(p[i + 1])
	return L


## 路径上走了 d 米的位置与朝向
static func along(p: PackedVector3Array, d: float) -> Array:
	var rem := maxf(d, 0.0)
	for i in p.size() - 1:
		var seg := p[i].distance_to(p[i + 1])
		if rem <= seg or i == p.size() - 2:
			var t := clampf(rem / maxf(seg, 0.001), 0.0, 1.0)
			var dir := p[i + 1] - p[i]
			return [p[i].lerp(p[i + 1], t), atan2(dir.x, dir.z)]
		rem -= seg
	return [p[p.size() - 1], 0.0]


func city_pos(r: int) -> Vector3:
	if r == WorldIsles.HOME or not ml.cities.has(r):
		return Vector3(0, gy(0, 0), 0)
	var n: Node3D = ml.cities[r]["node"]
	return Vector3(n.position.x, gy(n.position.x, n.position.z), n.position.z)


# ---------- 村民 ----------

func _build_villagers() -> void:
	var pts: Array = ml.village_pts
	for i in pts.size():
		var c: Vector3 = pts[i]
		var ring := PackedVector3Array()
		var rr := 9.0 + float(i % 4) * 2.0
		for k in 16:
			var a := float(k) / 16.0 * TAU
			var x := c.x + cos(a) * rr
			var z := c.z + sin(a) * rr
			ring.append(Vector3(x, gy(x, z), z))
		ring.append(ring[0])
		var rr0: int = int(ml.village_reg[i]) if i < ml.village_reg.size() else 0
		_vill_groups.append({"c": c, "r": rr0, "ring": ring, "len": path_len(ring), "n0": 2 + i % 3, "n": 2 + i % 3, "dir": 1.0 if i % 2 == 0 else -1.0, "off": float(i) * 13.7})
	# v106：村民多少随本州人口（最多两倍）、焚毁后减少
	var total := 0
	for g in _vill_groups:
		total += int(g["n0"]) * 2
	villagers = [Crowd.new(self, "Villagers_A", walk(0), total, mat_fig, 0), Crowd.new(self, "Villagers_B", walk(1), total, mat_fig, 2)]
	villager_count = total


func _upd_villagers() -> void:
	var na := 0
	var nb := 0
	for gi in _vill_groups.size():
		var g: Dictionary = _vill_groups[gi]
		var L: float = g["len"]
		for k in int(g["n"]):
			var d := fposmod(float(g["off"]) + _clock * WALK_V * 0.55 * float(g["dir"]) + float(k) * 3.2, L)
			var pa: Array = along(g["ring"], d)
			var yaw: float = pa[1] + (0.0 if float(g["dir"]) > 0.0 else PI)
			var col: Color = CIVIL[(gi + k) % CIVIL.size()]
			if (gi + k) % 2 == 0:
				villagers[0].put(na, pa[0], yaw, col, FIG_K)
				na += 1
			else:
				villagers[1].put(nb, pa[0], yaw, col, FIG_K)
				nb += 1
	villagers[0].mm.visible_instance_count = na
	villagers[1].mm.visible_instance_count = nb


# ---------- 商队 ----------

func _build_caravans() -> void:
	var rs: Array = ml.cities.keys()
	var seen := {}
	for r in rs:
		var pr: Vector3 = city_pos(r)
		var near: Array = []
		for q in rs:
			if q != r:
				near.append([pr.distance_to(city_pos(q)), q])
		near.sort_custom(func(x, y): return x[0] < y[0])
		for k in mini(2, near.size()):
			var q: int = near[k][1]
			var key := "%d_%d" % [mini(r, q), maxi(r, q)]
			if seen.has(key):
				continue
			seen[key] = true
			var a := city_pos(r)
			var b := city_pos(q)
			var dir := (b - a).normalized()
			var p := path(a + dir * 60.0, b - dir * 60.0)
			for j in 2:
				var c := {"a": r, "b": q, "path": p, "len": path_len(p), "j": j, "on": false,
					"horses": Crowd.new(self, "CaravanH_%s_%d" % [key, j], horse(), 2, mat_fig, j),
					"men": Crowd.new(self, "CaravanM_%s_%d" % [key, j], walk(0), 3, mat_fig, j + 1)}
				caravans.append(c)


func _caravan_state() -> void:
	var w := runtime.world
	caravan_on = 0
	for c in caravans:
		var ra: Dictionary = w.W["regions"][int(c["a"])]
		var rb: Dictionary = w.W["regions"][int(c["b"])]
		var at_war := WorldState.truth(ra["war"]) or WorldState.truth(rb["war"]) or not w.war_of(ra["own"], rb["own"]).is_empty()
		var pros := (float(ra["pros"]) + float(rb["pros"])) * 0.5
		c["on"] = not at_war and (int(c["j"]) == 0 or pros > 60.0)
		if c["on"]:
			caravan_on += 1
		else:
			(c["horses"] as Crowd).mm.visible_instance_count = 0
			(c["men"] as Crowd).mm.visible_instance_count = 0


func _upd_caravans() -> void:
	for c in caravans:
		if not c["on"]:
			continue
		var L: float = c["len"]
		# 来回走：去程、回程
		var s := fposmod(_clock * WALK_V * 0.7 + float(c["j"]) * L * 0.9 + float(int(c["a"]) * 37), L * 2.0)
		var back := s > L
		var d := L * 2.0 - s if back else s
		var hs: Crowd = c["horses"]
		var ms: Crowd = c["men"]
		var sgn := -1.0 if back else 1.0
		for k in 2:
			var pa: Array = along(c["path"], d - sgn * float(k) * 7.0)
			hs.put(k, pa[0] + Vector3(1.6, 0, 0), pa[1] + (PI if back else 0.0), Color(1, 1, 1), FIG_K)
		for k in 3:
			var pa: Array = along(c["path"], d - sgn * (float(k) * 5.0 - 3.5))
			ms.put(k, pa[0] + Vector3(-1.4, 0, 0), pa[1] + (PI if back else 0.0), CIVIL[(k + int(c["a"])) % CIVIL.size()], FIG_K)
		hs.mm.visible_instance_count = 2
		ms.mm.visible_instance_count = 3


# ---------- 御剑：出征弟子与来访使者 ----------

func _build_flyers() -> void:
	var n := 40
	for spec in [["Flyers", pose("fig_fly_0")], ["Swords", [frames["sword"]]], ["Trails", [frames["trail"]]]]:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_custom_data = true
		mm.use_colors = true
		mm.mesh = spec[1][0]
		mm.instance_count = n
		for i in n:
			mm.set_instance_color(i, Color(1, 1, 1, 1))
		mm.visible_instance_count = 0
		var mi := MultiMeshInstance3D.new()
		mi.name = spec[0]
		mi.multimesh = mm
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		if spec[0] == "Trails":
			var tm := StandardMaterial3D.new()
			tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			tm.vertex_color_use_as_albedo = true
			tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			tm.cull_mode = BaseMaterial3D.CULL_DISABLED
			tm.no_depth_test = false
			mi.material_override = tm
		else:
			mi.material_override = mat_fig
		add_child(mi)
		match spec[0]:
			"Flyers": flyers = mi
			"Swords": swords = mi
			"Trails": trails = mi


## 一位御剑者在 p，朝 dir 飞（dir 为零向量时悬停）
func _put_flyer(i: int, p: Vector3, dir: Vector3, col: Color) -> void:
	var yaw := atan2(dir.x, dir.z) if Vector2(dir.x, dir.z).length() > 0.01 else 0.0
	var b := Basis(Vector3.UP, yaw)
	var k := FIG_K * 0.8
	if flyer_pos.size() <= i:
		flyer_pos.resize(i + 1)
	flyer_pos[i] = p
	flyers.multimesh.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * k), p))
	flyers.multimesh.set_instance_custom_data(i, col)
	swords.multimesh.set_instance_transform(i, Transform3D(b.scaled(Vector3.ONE * k), p))
	swords.multimesh.set_instance_custom_data(i, Color(1, 1, 1))
	var tb := b
	if dir.length() > 0.01 and absf(dir.normalized().y) < 0.99:
		tb = Basis.looking_at(-dir.normalized(), Vector3.UP)
	var vis := clampf(dir.length() / 8.0, 0.0, 1.0)
	trails.multimesh.set_instance_transform(i, Transform3D(tb.scaled(Vector3(k, k, k * (0.2 + vis))), p + Vector3(0, -0.15 * k, 0)))


## 任务目的地（名山历练去山上）
func mission_target(m: Dictionary) -> Vector3:
	var mt := int(m.get("mt", -1))
	if mt >= 0 and mt < WorldMissions.MOUNTS.size():
		var M: Array = WorldMissions.MOUNTS[mt]
		var p := Geo.lonlat_to_km(Vector2(float(M[2]), float(M[3])))
		return Vector3(p.x, gy(p.x, p.y), p.y)
	return city_pos(int(m["r"]))


## 浮岛 → 目的地的飞行弧线（先平飞出岛，再斜降穿过云海）
static func fly_arc(a: Vector3, b: Vector3, t: float) -> Vector3:
	var p := a.lerp(b, t)
	p.y = lerpf(a.y, b.y, pow(t, 0.7)) + sin(t * PI) * 40.0
	return p


func _upd_flyers() -> void:
	var w := runtime.world
	var i := 0
	var cap := flyers.multimesh.instance_count
	for m in w.W["missions"]:
		if i >= cap:
			break
		var dst := mission_target(m) + Vector3(0, FLY_LIFT, 0)
		var ph := str(m["ph"])
		var p := float(m["p"])
		var seed := float(m.get("seed", m["id"]))
		var pos: Vector3
		var dir := Vector3.ZERO
		if ph == "go":
			pos = fly_arc(SECT_DEPART, dst, p)
			dir = fly_arc(SECT_DEPART, dst, minf(p + 0.01, 1.0)) - pos
			dir = dir.normalized() * 10.0
		elif ph == "back":
			pos = fly_arc(dst, SECT_DEPART, p)
			dir = (fly_arc(dst, SECT_DEPART, minf(p + 0.01, 1.0)) - pos).normalized() * 10.0
		else:
			var a := _clock * 0.25 + seed * 7.0
			pos = dst + Vector3(cos(a) * 14.0, sin(_clock * 1.3 + seed) * 1.5, sin(a) * 14.0)
			dir = Vector3(-sin(a), 0, cos(a)) * 3.0
		_put_flyer(i, pos, dir, OUR_ROBE)
		i += 1
	flyer_count = i
	# 来访使者：三人一队，从自家州城飞到山门外
	envoy_count = 0
	for uid in envoys:
		var e: Dictionary = envoys[uid]
		var t := clampf((_clock - float(e["t0"])) / 35.0, 0.0, 1.0)
		var col: Color = (FactionLook.of(int(e["f"]))["robe"] as Array)[0]
		for k in 3:
			if i >= cap:
				break
			var side := Vector3(float(k - 1) * 5.0, 0, float(absi(k - 1)) * -3.0)
			var from: Vector3 = e["from"]
			var pos := fly_arc(from + Vector3(0, FLY_LIFT, 0), SECT_GATE + side, t)
			var dir := Vector3.ZERO
			if t < 1.0:
				dir = (fly_arc(from + Vector3(0, FLY_LIFT, 0), SECT_GATE + side, minf(t + 0.01, 1.0)) - pos).normalized() * 10.0
			else:
				pos += Vector3(0, sin(_clock * 1.6 + float(k)) * 0.4, 0)
				dir = ((Vector3(0, 0, 0) - pos) * Vector3(1, 0, 1)).normalized() * 0.02
			_put_flyer(i, pos, dir, col)
			i += 1
			envoy_count += 1
	# v109：镇压魔劫，十名弟子从浮岛直扑天裂
	strike_count = 0
	if not _strike.is_empty():
		var st := (_clock - float(_strike["t0"])) / STRIKE_T
		var to: Vector3 = _strike["to"]
		for k in 10:
			if i >= cap:
				break
			var a := float(k) / 10.0 * TAU
			var dst := to + Vector3(cos(a) * 26.0, -40.0 + float(k % 3) * 8.0, sin(a) * 26.0)
			var tt := clampf(st * 1.6 - float(k) * 0.03, 0.0, 1.0)
			var pos := fly_arc(SECT_DEPART, dst, tt)
			var dir := (fly_arc(SECT_DEPART, dst, minf(tt + 0.01, 1.0)) - pos).normalized() * 10.0 if tt < 1.0 else Vector3(-sin(a + _clock), 0, cos(a + _clock)) * 3.0
			if tt >= 1.0:
				pos += Vector3(cos(a + _clock * 1.5) * 6.0, 0, sin(a + _clock * 1.5) * 6.0)
			_put_flyer(i, pos, dir, OUR_ROBE)
			i += 1
			strike_count += 1
	flyers.multimesh.visible_instance_count = i
	swords.multimesh.visible_instance_count = i
	trails.multimesh.visible_instance_count = i


func _envoy_state() -> void:
	var w := runtime.world
	var live := {}
	for ev in w.W["evq"]:
		if str(ev.get("id", "")) != "x_visit":
			continue
		var data: Dictionary = ev.get("data", {})
		if not data.has("f"):
			continue
		var uid := int(ev["uid"])
		live[uid] = true
		if not envoys.has(uid):
			var f := int(data["f"])
			var home := int(w.defs["FAC"][f]["home"]) if f < w.defs["FAC"].size() else 0
			var hr := home
			# 首府已失：从该势力现有的第一座州城出发
			if not w.same(w.W["regions"][hr]["own"], f):
				var rs: Array = w.regions_of(f)
				if not rs.is_empty():
					hr = int(rs[0]["id"])
			envoys[uid] = {"f": f, "t0": _clock, "from": city_pos(hr)}
	for uid in envoys.keys():
		if not live.has(uid):
			envoys.erase(uid)


# ---------- 战事 ----------

func _fac_col(f: Variant) -> Array:
	if WorldCore.is_player(f):
		return [OUR_ROBE, Color(0.30, 0.45, 0.60)]
	var L := FactionLook.of(int(f))
	return [(L["robe"] as Array)[0], (L["robe"] as Array)[1]]


## 某势力离 to 最近的州城（本宗 = 豫州，宗门正下方）
func _nearest_region(f: Variant, to: Vector3) -> int:
	var w := runtime.world
	if WorldCore.is_player(f):
		return WorldIsles.HOME
	var best := -1
	var bd := INF
	for r in w.regions_of(f):
		var id := int(r["id"])
		var d := city_pos(id).distance_to(to)
		if d < bd:
			bd = d
			best = id
	return best


func _war_state() -> void:
	var w := runtime.world
	var live := {}
	army_count = 0
	soldier_count = 0
	for war in w.W["wars"]:
		var a: Variant = war["a"]
		var b: Variant = war["b"]
		var key := "%s_%s" % [str(a), str(b)]
		# 攻方：a；目标：b 离 a 最近的州城（优先正在打的前线）
		var a_home := _nearest_region(a, Vector3.ZERO)
		if a_home < 0:
			continue
		var tgt := _nearest_region(b, city_pos(a_home))
		if tgt < 0:
			continue
		for r in w.regions_of(b):
			if WorldState.truth(r["war"]) and city_pos(int(r["id"])).distance_to(city_pos(a_home)) < city_pos(tgt).distance_to(city_pos(a_home)) * 1.5:
				tgt = int(r["id"])
				break
		var src := _nearest_region(a, city_pos(tgt))
		if src < 0 or src == tgt:
			continue
		live[key] = true
		var A: Dictionary = army_mm.get(key, {})
		if A.is_empty() or int(A["src"]) != src or int(A["tgt"]) != tgt:
			if not A.is_empty():
				_free_army(A)
			A = _new_army(key, a, b, src, tgt)
			army_mm[key] = A
		# 打了一仗：前线扬尘
		var sc := int(war.get("score", 0))
		if _war_score.has(key) and int(_war_score[key]) != sc:
			_puff(A["front"])
		_war_score[key] = sc
		army_count += 1
		soldier_count += int(A["n_att"]) + int(A["n_def"])
	for key in army_mm.keys():
		if not live.has(key):
			_free_army(army_mm[key])
			army_mm.erase(key)


const ATT_N := 40
const DEF_N := 24


func _new_army(key: String, a: Variant, b: Variant, src: int, tgt: int) -> Dictionary:
	var A := city_pos(src)
	var B := city_pos(tgt)
	var dir := (B - A)
	dir.y = 0
	dir = dir.normalized()
	var camp := B - dir * 95.0
	var p := path(A + dir * 60.0, camp)
	var root := Node3D.new()
	root.name = "Army_" + key
	add_child(root)
	var att := Crowd.new(root, "Att", walk(0), ATT_N, mat_fig, 0)
	var dfn := Crowd.new(root, "Def", pose("fig_guard_0"), DEF_N, mat_fig, 0)
	var ban := Crowd.new(root, "Banners", [frames["banner"]], 6, mat_fig, 0)
	return {"root": root, "att": att, "def": dfn, "ban": ban, "src": src, "tgt": tgt, "a": a, "b": b, "path": p, "len": path_len(p),
		"d": 0.0, "dir": dir, "B": B, "camp": camp, "front": B - dir * 70.0, "n_att": ATT_N, "n_def": DEF_N,
		"ca": _fac_col(a), "cb": _fac_col(b)}


func _free_army(A: Dictionary) -> void:
	var n: Node = A["root"]
	if is_instance_valid(n):
		n.queue_free()


func _upd_armies(dt: float) -> void:
	var speed := float(runtime.state.get("speed", 1))
	for key in army_mm:
		var A: Dictionary = army_mm[key]
		var L: float = A["len"]
		A["d"] = minf(float(A["d"]) + dt * MARCH_V * maxf(speed, 1.0), L)
		var arrived: bool = float(A["d"]) >= L - 0.01
		var att: Crowd = A["att"]
		var dfn: Crowd = A["def"]
		var ban: Crowd = A["ban"]
		var ca: Array = A["ca"]
		var cb: Array = A["cb"]
		var dir: Vector3 = A["dir"]
		var right := Vector3(dir.z, 0, -dir.x)
		var yaw := atan2(dir.x, dir.z)
		if arrived and att.fr.size() > 1:
			att.fr = pose("fig_guard_0")
			att.mm.mesh = att.fr[0]
		# 攻方：行军时 5 列纵队；扎营后 8×5 横阵面向州城
		for i in ATT_N:
			var col := i % 5
			var row := i / 5
			var p: Vector3
			if not arrived:
				var pa: Array = along(A["path"], float(A["d"]) - float(row) * 4.2)
				p = pa[0] + right * (float(col) - 2.0) * 3.6
				p.y = gy(p.x, p.z)
				att.put(i, p, pa[1], ca[0] if row > 0 else ca[1], FIG_K)
			else:
				var c8 := i % 8
				var r5 := i / 8
				p = (A["camp"] as Vector3) + right * (float(c8) - 3.5) * 4.0 - dir * float(r5) * 4.2
				p.y = gy(p.x, p.z)
				att.put(i, p, yaw, ca[0] if r5 > 0 else ca[1], FIG_K)
		att.mm.visible_instance_count = ATT_N
		# 守方：城门外 3 排列阵，面朝来敌
		var gate := (A["B"] as Vector3) - dir * 58.0
		for i in DEF_N:
			var c8 := i % 8
			var r3 := i / 8
			var p := gate + right * (float(c8) - 3.5) * 4.0 + dir * float(r3) * 4.2
			p.y = gy(p.x, p.z)
			dfn.put(i, p, yaw + PI, cb[0] if r3 > 0 else cb[1], FIG_K)
		dfn.mm.visible_instance_count = DEF_N
		# 军旗：攻方 3 面（随队），守方 3 面
		for k in 3:
			var p: Vector3
			if not arrived:
				var pa: Array = along(A["path"], float(A["d"]) - 2.0 - float(k) * 12.0)
				p = pa[0] + right * 9.0
			else:
				p = (A["camp"] as Vector3) + right * (float(k) - 1.0) * 14.0 + dir * 4.0
			p.y = gy(p.x, p.z)
			ban.put(k, p, yaw + PI * 0.5, ca[1].lightened(0.1), FIG_K)
			var q := gate + right * (float(k) - 1.0) * 14.0 - dir * 4.0
			q.y = gy(q.x, q.z)
			ban.put(3 + k, q, yaw - PI * 0.5, cb[1].lightened(0.1), FIG_K)
		ban.mm.visible_instance_count = 6
		A["front"] = (A["camp"] as Vector3).lerp(gate, 0.5) if arrived else along(A["path"], float(A["d"]))[0]


## 被围州城冒烟起火（三道烟柱）
func _siege_state() -> void:
	var w := runtime.world
	var sig := ""
	var list: Array = []
	for r in ml.cities:
		if WorldState.truth(w.W["regions"][r]["war"]):
			list.append(r)
			sig += str(r) + ","
	siege_count = list.size()
	if sig == _smoke_sig:
		return
	_smoke_sig = sig
	for c in smokes.get_children():
		c.queue_free()
	for r in list:
		var c := city_pos(r)
		for k in 3:
			var a := float(k) / 3.0 * TAU + float(r)
			var p := c + Vector3(cos(a) * 18.0, 0, sin(a) * 18.0)
			smokes.add_child(_smoke_col(p, 52.0 + float(k) * 12.0, 1.0))


func _smoke_col(p: Vector3, h: float, fire: float) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = Vector2(h * 0.6, h)
	q.center_offset = Vector3(0, h * 0.5, 0)
	mi.mesh = q
	var m := mat_smoke.duplicate() as ShaderMaterial
	m.set_shader_parameter("fire", fire)
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(p.x, gy(p.x, p.z) + 4.0, p.z)
	return mi


func _puff(at: Vector3) -> void:
	var n := Node3D.new()
	n.name = "Puff"
	add_child(n)
	for k in 3:
		var s := _smoke_col(at + Vector3(float(k - 1) * 8.0, 0, float(k % 2) * 6.0), 14.0, 0.0)
		(s.material_override as ShaderMaterial).set_shader_parameter("tint", Color(0.62, 0.55, 0.44, 0.6))
		n.add_child(s)
	_puffs.append({"node": n, "t": 6.0})


# ---------- v106：村镇兴衰 ----------

var town_smoke: Node3D
var _town_sig := ""
var town_smoke_count := 0


func _town_state() -> void:
	var R: Realms = runtime.realms
	if R == null:
		return
	var st: Dictionary = R.settlements()
	ml.apply_villages(st)
	villager_count = 0
	for g in _vill_groups:
		var r := int(g["r"])
		var ru := float((st.get(str(r), {}) as Dictionary).get("ru", 0.0))
		var n := int(round(float(g["n0"]) * R.pop_k(r) * (1.0 - ru * 0.8)))
		g["n"] = clampi(n, 0, int(g["n0"]) * 2)
		villager_count += int(g["n"])
	_palace_state(R)
	_fz_state(R)
	# 焚毁较重的州：几处村子冒黑烟（全图最多 12 处）
	var sig := ""
	var hot: Array = []
	for r in 9:
		var ru := float((st.get(str(r), {}) as Dictionary).get("ru", 0.0))
		if ru >= 0.15:
			hot.append(r)
			sig += "%d:%d," % [r, int(ru * 10.0)]
	if sig == _town_sig:
		return
	_town_sig = sig
	if town_smoke == null:
		town_smoke = Node3D.new()
		town_smoke.name = "TownSmoke"
		add_child(town_smoke)
	for c in town_smoke.get_children():
		c.queue_free()
	town_smoke_count = 0
	for r in hot:
		var ru := float(st[str(r)]["ru"])
		var vs: Array = ml.villages_of(r)
		var k := mini(vs.size(), 1 + int(ru * 5.0))
		for i in k:
			if town_smoke_count >= 12:
				break
			var vp: Vector3 = vs[(i * 7) % vs.size()]
			town_smoke.add_child(_smoke_col(vp, 26.0, 0.4 if ru > 0.4 else 0.0))
			town_smoke_count += 1


## v107：州仙宫——在州城外立一座殿宇，级越高越大
var palace_node: Node3D
var palace_count := 0
var _pal_sig := ""


func _palace_state(R: Realms) -> void:
	var sig := str(R.palaces())
	if sig == _pal_sig:
		return
	_pal_sig = sig
	if palace_node == null:
		palace_node = Node3D.new()
		palace_node.name = "Palaces"
		add_child(palace_node)
	for c in palace_node.get_children():
		c.queue_free()
	palace_count = 0
	if not GlbKit.has("sh_temple_age4"):
		return
	for k in R.palaces():
		var r := int(str(k))
		var lv := int(R.palaces()[k])
		if lv <= 0 or not ml.cities.has(r):
			continue
		var c := city_pos(r)
		var a := float(r) * 1.7
		var pp := c + Vector3(cos(a) * 62.0, 0, sin(a) * 62.0)
		var mi := MeshInstance3D.new()
		mi.name = "Palace_%d" % r
		mi.mesh = GlbKit.mesh("sh_temple_age%d" % (2 + lv) if GlbKit.has("sh_temple_age%d" % (2 + lv)) else "sh_temple_age4")
		var sc := 5.0 + 1.5 * float(lv)
		mi.transform = Transform3D(Basis(Vector3.UP, a + PI).scaled(Vector3.ONE * sc), Vector3(pp.x, gy(pp.x, pp.z) - 0.3, pp.z))
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		palace_node.add_child(mi)
		palace_count += 1


# ---------- v111：飞升弟子下界的分宗（城外另一侧，殿宇随等级变大，四面本宗旗） ----------

var fz_node: Node3D
var fz_count := 0
var _fz_sig := ""


func _fz_state(R: Realms) -> void:
	var sig := str(R.branches())
	if sig == _fz_sig:
		return
	_fz_sig = sig
	if fz_node == null:
		fz_node = Node3D.new()
		fz_node.name = "Fenzong"
		add_child(fz_node)
	for c in fz_node.get_children():
		c.queue_free()
	fz_count = 0
	for k in R.branches():
		var r := int(str(k))
		var lv := int(R.branches()[k]["lv"])
		if not ml.cities.has(r):
			continue
		var c := city_pos(r)
		var a := float(r) * 1.7 + PI * 0.75
		var pp := c + Vector3(cos(a) * 78.0, 0, sin(a) * 78.0)
		pp.y = gy(pp.x, pp.z)
		var root := Node3D.new()
		root.name = "Fenzong_%d" % r
		fz_node.add_child(root)
		var kind := "vn_palace-hall" if GlbKit.has("vn_palace-hall") else "hall_main"
		if GlbKit.has(kind):
			var mi := MeshInstance3D.new()
			mi.mesh = GlbKit.mesh(kind)
			mi.position = pp - Vector3(0, 0.3, 0)
			mi.rotation.y = a + PI
			mi.scale = Vector3.ONE * (2.2 + 0.5 * float(lv))
			mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			root.add_child(mi)
		var bans := Crowd.new(root, "Banners", [frames["banner"]], 4, mat_fig, 0)
		for s2 in 4:
			var ba := a + float(s2) * TAU / 4.0 + PI / 4.0
			var q := pp + Vector3(cos(ba), 0, sin(ba)) * (18.0 + 3.0 * float(lv))
			q.y = gy(q.x, q.z)
			bans.put(s2, q, 0.0, Color(0.30, 0.62, 0.55), FIG_K * 1.5)
		bans.mm.visible_instance_count = 4
		fz_count += 1


# ---------- 分舵 ----------

func _branch_state() -> void:
	var br: Dictionary = runtime.world.ensure()["br"]
	var keys: Array = br.keys()
	keys.sort()
	var sig := str(keys)
	if sig == _br_sig:
		return
	_br_sig = sig
	for c in branches.get_children():
		c.queue_free()
	branch_count = 0
	for k in keys:
		var r := int(str(k))
		if not ml.cities.has(r):
			continue
		var cn: Node3D = ml.cities[r]["node"]
		var root := Node3D.new()
		root.name = "Branch_%d" % r
		branches.add_child(root)
		# 城门外（朝宗门一侧）70 米起一座本宗殿宇，左右两面本宗旗
		var fwd := cn.global_transform.basis * Vector3(0, 0, 1)
		fwd.y = 0
		fwd = fwd.normalized()
		var p := cn.position + fwd * 72.0
		p.y = gy(p.x, p.z)
		var kind := "vn_palace-hall" if GlbKit.has("vn_palace-hall") else "hall_main"
		if GlbKit.has(kind):
			var mi := MeshInstance3D.new()
			mi.mesh = GlbKit.mesh(kind)
			mi.position = p
			mi.rotation.y = atan2(-fwd.x, -fwd.z) + PI
			mi.scale = Vector3.ONE * 2.2
			root.add_child(mi)
		var bans := Crowd.new(root, "Banners", [frames["banner"]], 2, mat_fig, 0)
		for s in 2:
			var q := p + Vector3(fwd.z, 0, -fwd.x) * (float(s) * 2.0 - 1.0) * 16.0 + fwd * 10.0
			q.y = gy(q.x, q.z)
			bans.put(s, q, 0.0, Color(0.30, 0.45, 0.60), FIG_K * 1.4)
		bans.mm.visible_instance_count = 2
		branch_count += 1


# ---------- 帧更新 ----------

func sync() -> void:
	if runtime == null or runtime.world == null:
		return
	_caravan_state()
	_war_state()
	_siege_state()
	_envoy_state()
	_branch_state()
	_realm_state()
	_town_state()
	_tag_state()
	_mojie_state()


func _process(dt: float) -> void:
	if runtime == null or runtime.world == null:
		return
	_clock += dt
	if not _gchars.is_empty():
		_guest_chars_follow(dt)
	_sync_acc += dt
	if _sync_acc >= 2.0:
		_sync_acc = 0.0
		sync()
	_step_acc += dt
	if _step_acc >= STEP_T:
		_step_acc = 0.0
		_step += 1
		for v in villagers:
			(v as Crowd).step(_step)
		for c in caravans:
			if c["on"]:
				(c["horses"] as Crowd).step(_step)
				(c["men"] as Crowd).step(_step)
		for key in army_mm:
			(army_mm[key]["att"] as Crowd).step(_step)
		if travel != null:
			travel.step(_step)
		if guest_walk != null:
			guest_walk.step(_step)
		if mo_men != null:
			mo_men.step(_step)
			mo_wolves.step(_step)
	for i in range(_puffs.size() - 1, -1, -1):
		_puffs[i]["t"] = float(_puffs[i]["t"]) - dt
		if float(_puffs[i]["t"]) <= 0.0:
			(_puffs[i]["node"] as Node).queue_free()
			_puffs.remove_at(i)
	# 位置更新：镜头在宗门（云上）时每秒 4 次（远处只看个大概），下到云下时每秒 30 次
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var hz := 30.0 if cam != null and cam.global_position.y < Mainland.BASE + 140.0 else 4.0
	_upd_acc += dt
	if _upd_acc < 1.0 / hz:
		return
	var step_dt := _upd_acc
	_upd_acc = 0.0
	_upd_villagers()
	_upd_caravans()
	_upd_armies(step_dt)
	_upd_flyers()
	_upd_realm()
	_upd_tags(cam)
	_upd_mojie()


# ---------- v103：两界人物（Realms） ----------

func _realm_state() -> void:
	_trav.clear()
	var R: Realms = runtime.realms
	if R == null:
		return
	for tv in R.travelers():
		var a := city_pos(int(tv["from"])) if ml.cities.has(int(tv["from"])) else focus_of_region(int(tv["from"]))
		var b := city_pos(int(tv["to"])) if ml.cities.has(int(tv["to"])) else focus_of_region(int(tv["to"]))
		var dir := (b - a).normalized()
		var pth := path(a + dir * 50.0, b - dir * 50.0)
		_trav.append({"n": tv["n"], "to": int(tv["to"]), "t": float(tv["t"]), "path": pth, "len": path_len(pth), "t0": _clock})


func _upd_realm() -> void:
	var R: Realms = runtime.realms
	traveler_count = 0
	gate_count = 0
	if R == null:
		travel.mm.visible_instance_count = 0
		gate_folk.mm.visible_instance_count = 0
		if guest_walk != null:
			guest_walk.mm.visible_instance_count = 0
		for gc in _gchars:
			(gc["node"] as Node3D).visible = false
			gc["on"] = false
		return
	trav_pts.clear()
	# 赶路的人：沿官道往目的州城走（天道每半日推一程，中间按时间补间）
	var day_s: float = 90.0 / maxf(0.5, float(runtime.state.get("speed", 1.0)))
	for tv in _trav:
		if traveler_count >= travel.mm.instance_count:
			break
		var t := clampf(float(tv["t"]) + (_clock - float(tv["t0"])) / (day_s * 1.5), 0.0, 1.0)
		var pa: Array = along(tv["path"], float(tv["len"]) * t)
		var n: Dictionary = tv["n"]
		travel.put(traveler_count, pa[0], pa[1], CIVIL[absi(str(n["id"]).hash()) % CIVIL.size()], FIG_K)
		tv["pos"] = pa[0]
		trav_pts[str(n["id"])] = pa[0]
		traveler_count += 1
	travel.mm.visible_instance_count = traveler_count
	# v111：找上门的人与来访的使团，从山门沿岛走到大殿前，候一阵再走回山门，循环往复
	var guests: Array = []
	for k in R.knocking():
		var n: Dictionary = k["n"]
		var col: Color = CIVIL[absi(str(n["id"]).hash()) % CIVIL.size()]
		if str(n["cls"]) == "修" and int(n["f"]) >= 0:
			col = (FactionLook.of(int(n["f"]))["robe"] as Array)[0]
		guests.append([col, absi(str(n["id"]).hash()), str(n["id"])])
	for e in runtime.world.W["evq"]:
		if str(e.get("id", "")) == "x_visit":
			var f := int((e.get("data", {}) as Dictionary).get("f", 0))
			var rc: Color = (FactionLook.of(f)["robe"] as Array)[0]
			for j in 3:
				guests.append([rc, int(e.get("uid", 0)) * 7 + j, "f%d" % f])
	_guest_walk(guests)


var guest_walk: Crowd             # v111：走在岛上的访客（走路帧）
var guest_walking := 0            # 测试读数：正在走的访客数
var _hall_door := Vector3.INF
var _hall_t := -1.0
const GUEST_V := 1.1
const GUEST_WAIT_GATE := 4.0
const GUEST_WAIT_HALL := 8.0


func _sect_ground(x: float, z: float, fallback: float) -> float:
	var sn: Node = ml.get_parent() if ml != null else null
	if sn != null and sn.has_method("ground"):
		var y: float = sn.call("ground", x, z)
		if is_finite(y) and y > -1000.0:
			return y
	return fallback


## 大殿门前（朝山门一侧）；没有大殿就停在岛心
func hall_door() -> Vector3:
	if _hall_door != Vector3.INF and _clock - _hall_t < 5.0:
		return _hall_door
	_hall_t = _clock
	var hp := Vector3(0, SECT_GATE.y, 0)
	var hs := 2.0
	for b in runtime.state["buildings"]:
		if str(b["type"]) == "hall":
			var sz := float(runtime.sim.B["hall"]["s"])
			hp = Vector3((float(b["x"]) + (sz - 1.0) * 0.5) * 2.0, SECT_GATE.y, (float(b["z"]) + (sz - 1.0) * 0.5) * 2.0)
			hs = sz
			break
	var g := Vector3(SECT_GATE.x, hp.y, SECT_GATE.z)
	var dir := (g - hp).normalized() if (g - hp).length() > 0.5 else Vector3(0, 0, 1)
	_hall_door = hp + dir * (hs * 1.0 + 1.4)
	return _hall_door


## v113：点人物用。岛上访客 key -> 位置（本节点坐标），key 为州中人物 id 或使团 "f<势力>"
var guest_pts: Dictionary = {}
## 官道上赶路的州中人物 id -> 位置
var trav_pts: Dictionary = {}


## 重制 M4：岛上访客原是云下官道的人形（约 1.84 格高），站在宗门里比弟子（约 1.24 格）高出一半，近看像巨人；缩到和弟子相称
const GUEST_K := 0.7
const GUEST_CHAR_MAX := 9
var _gchars: Array = []          # {node, ap, tgt, yaw, clip, on}
var _gtmp: Array = [[Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false], [Vector3.ZERO, 0.0, false]]


func _guest_chars_on() -> bool:
	return DiscipleAnim.char_assets() and OS.get_environment("FUKONG_QCHARS") != "1" and not AppSettings.get_b("qchars")


## 第 i 位访客的真人：按需建，换人时重新穿衣；位置只记目标，每帧在 _guest_chars_follow 里平滑跟过去
func _guest_char(i: int, p: Vector3, yaw: float, col: Color, moving: bool, seed: int) -> void:
	while _gchars.size() <= i:
		var k := _gchars.size()
		var g0 := 1 if k % 3 == 1 else 0
		var ch: Node3D = DiscipleAnim.instantiate_character(g0)
		ch.name = "GuestChar_%d" % k
		var ap := AnimationPlayer.new()
		ap.name = "AP"
		ch.add_child(ap)
		ap.add_animation_library("", DiscipleAnim._char_lib)
		ap.playback_default_blend_time = 0.3
		ch.scale = Vector3.ONE * DiscipleAnim.CH_SCALE
		ch.visible = false
		add_child(ch)
		_gchars.append({"node": ch, "ap": ap, "tgt": p, "yaw": yaw, "clip": "", "on": false, "seed": -1, "g": g0})
	var gc: Dictionary = _gchars[i]
	var ch2: Node3D = gc["node"]
	if int(gc["seed"]) != seed:
		gc["seed"] = seed
		CharDress.dress(ch2, 5.31 + float(seed % 997) * 0.173, int(gc["g"]), 1)
		for mi in ch2.find_children("Robe", "MeshInstance3D", true, false):
			(mi as GeometryInstance3D).set_instance_shader_parameter("robe_col", col)
			(mi as GeometryInstance3D).set_instance_shader_parameter("plain", 0.8)   # 访客衣色染足，一眼和本门白袍分开
	if not bool(gc["on"]) or (ch2.position - p).length() > 3.0:
		ch2.position = p
		ch2.rotation.y = yaw
	gc["on"] = true
	ch2.visible = true
	gc["tgt"] = p
	gc["yaw"] = yaw
	var clip := "Walk_Loop" if moving else ("Idle_FoldArms_Loop" if seed % 2 == 0 else "Idle_Loop")
	if str(gc["clip"]) != clip:
		gc["clip"] = clip
		var ap2: AnimationPlayer = gc["ap"]
		if ap2.has_animation(clip):
			ap2.play(clip)
			ap2.speed_scale = GUEST_V / DiscipleAnim.WALK_NATIVE if moving else 1.0   # 步频按访客走速配，脚不打滑


func _guest_chars_follow(dt: float) -> void:
	var a := 1.0 - exp(-dt * 6.0)
	for gc in _gchars:
		if not bool(gc["on"]):
			continue
		var ch: Node3D = gc["node"]
		ch.position = ch.position.lerp(gc["tgt"] as Vector3, a)
		ch.rotation.y = lerp_angle(ch.rotation.y, float(gc["yaw"]), a)


func _guest_walk(guests: Array) -> void:
	guest_pts.clear()
	if guest_walk == null:
		guest_walk = Crowd.new(self, "GuestWalk", walk(0), 8, mat_fig, 1)
	guest_walking = 0
	var door := hall_door()
	var gate := SECT_GATE
	var dist := Vector2(door.x - gate.x, door.z - gate.z).length()
	var tw := maxf(1.0, dist / GUEST_V)
	var cyc := GUEST_WAIT_GATE + tw + GUEST_WAIT_HALL + tw
	var fwd := Vector3(door.x - gate.x, 0, door.z - gate.z).normalized()
	var side := Vector3(fwd.z, 0, -fwd.x)
	for i in guests.size():
		var col: Color = guests[i][0]
		var t := fmod(_clock + float(int(guests[i][1]) % 97) * 0.37 + float(i) * 2.3, cyc)
		var lat := side * (float(i % 3) - 1.0) * 1.3
		var p := gate
		var yaw := atan2(fwd.x, fwd.z)
		var moving := false
		if t < GUEST_WAIT_GATE:
			p = gate + lat - fwd * float(i / 3) * 1.4
		elif t < GUEST_WAIT_GATE + tw:
			p = gate.lerp(door, (t - GUEST_WAIT_GATE) / tw) + lat
			moving = true
		elif t < GUEST_WAIT_GATE + tw + GUEST_WAIT_HALL:
			p = door + lat + fwd * -float(i / 3) * 1.4
		else:
			p = door.lerp(gate, (t - GUEST_WAIT_GATE - tw - GUEST_WAIT_HALL) / tw) + lat
			yaw += PI
			moving = true
		p.y = _sect_ground(p.x, p.z, SECT_GATE.y)
		if i < GUEST_CHAR_MAX:
			_gtmp[i] = [p, yaw, moving]
		var gk := str(guests[i][2]) if guests[i].size() > 2 else ""
		if gk != "" and not guest_pts.has(gk):
			guest_pts[gk] = p
		if moving:
			if guest_walking < guest_walk.mm.instance_count:
				guest_walk.put(guest_walking, p, yaw, col, GUEST_K)
				guest_walking += 1
		elif gate_count < gate_folk.mm.instance_count:
			gate_folk.put(gate_count, p, yaw, col, GUEST_K)
			gate_count += 1
	gate_folk.mm.visible_instance_count = gate_count
	guest_walk.mm.visible_instance_count = guest_walking
	# 重制 M4：访客换成和弟子同款的真人（走路 / 候着都用真动画）；简模只留作没有人物资源时的后备和测试读数
	var real := _guest_chars_on()
	gate_folk.mi.visible = not real
	guest_walk.mi.visible = not real
	if real:
		for i in _gchars.size():
			var gc: Dictionary = _gchars[i]
			var on := i < guests.size() and i < GUEST_CHAR_MAX
			if not on:
				(gc["node"] as Node3D).visible = false
				gc["on"] = false
		for i in mini(guests.size(), GUEST_CHAR_MAX):
			_guest_char(i, _gtmp[i][0], float(_gtmp[i][1]), guests[i][0], bool(_gtmp[i][2]), int(guests[i][1]))


## 云海上的小字：大军、围城、商队、出征弟子、赶路的人物。只在宗门（云上）看时显示
const TAG_MAX := 14

func _tag(i: int) -> Label3D:
	while _tag_pool.size() <= i:
		var l := Label3D.new()
		l.name = "Tag%d" % _tag_pool.size()
		l.font_size = 18
		l.pixel_size = 0.00045
		l.fixed_size = true
		l.no_depth_test = true
		l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		l.outline_size = 6
		l.outline_modulate = Color(0.08, 0.07, 0.06, 0.85)
		l.modulate = Color(0.98, 0.9, 0.7, 0.92)
		l.render_priority = 8
		l.outline_render_priority = 7
		tags.add_child(l)
		_tag_pool.append(l)
	return _tag_pool[i]


var _tag_src: Array = []          # [[文字, 取位置的 Callable]]

func _tag_state() -> void:
	_tag_src.clear()
	var w := runtime.world
	for key in army_mm:
		var A: Dictionary = army_mm[key]
		var an := w.fname(A["a"]) if not WorldCore.is_player(A["a"]) else "本宗"
		var bn := w.fname(A["b"]) if not WorldCore.is_player(A["b"]) else "本宗"
		_tag_src.append(["%s攻%s" % [an, bn], func() -> Vector3: return A["front"]])
	for r in w.W["regions"].size():
		if WorldState.truth(w.W["regions"][r]["war"]) and ml.cities.has(r):
			var rp := city_pos(r)
			_tag_src.append(["%s被围" % str(w.defs["REG"][r]["name"]), func() -> Vector3: return rp + Vector3(0, 10, 0)])
	var nc := 0
	for c in caravans:
		if c["on"] and nc < 4:
			nc += 1
			var cm: Crowd = c["men"]
			_tag_src.append(["商队", func() -> Vector3: return cm.first])
	for i in mini(flyer_count, 4):
		var fi := i
		var m: Dictionary = w.W["missions"][i] if i < w.W["missions"].size() else {}
		if m.is_empty():
			continue
		var mk := str(w.defs["MKIND"].get(str(m.get("k", "")), {}).get("n", "出行"))
		_tag_src.append(["弟子" + mk, func() -> Vector3: return flyer_pos[fi] if fi < flyer_pos.size() else Vector3.INF])
	for tv in _trav:
		var n: Dictionary = tv["n"]
		var tvv: Dictionary = tv
		_tag_src.append(["%s%s往%s" % [str(n["role"]), str(n["n"]), str(w.defs["REG"][int(tv["to"])]["name"])], func() -> Vector3: return tvv.get("pos", Vector3.INF)])
	if _tag_src.size() > TAG_MAX:
		_tag_src.resize(TAG_MAX)
	for i in _tag_pool.size():
		(_tag_pool[i] as Label3D).visible = false
	tag_count = _tag_src.size()
	for i in tag_count:
		_tag(i).text = GameUI.plain(str(_tag_src[i][0]))


func _upd_tags(cam: Camera3D) -> void:
	var above := cam == null or cam.global_position.y > Mainland.BASE + 140.0
	for i in _tag_pool.size():
		var l: Label3D = _tag_pool[i]
		if i >= tag_count or not above:
			l.visible = false
			continue
		var p: Vector3 = (_tag_src[i][1] as Callable).call()
		if not p.is_finite():
			l.visible = false
			continue
		l.position = p + Vector3(0, 26.0, 0)
		l.visible = true


# ---------- 给镜头用：事发处 ----------

## 某州：正在打这座城的大军（行军中看队伍，扎营看前线），否则州城
func focus_of_region(r: int) -> Vector3:
	for key in army_mm:
		var A: Dictionary = army_mm[key]
		if int(A["tgt"]) == r or int(A["src"]) == r:
			return A["front"]
	return city_pos(r)


## 一条世界大事落在哪：先找两方势力的大军，再找州名，再找势力的州城
func locate(text: String, kind: String) -> Vector3:
	var w := runtime.world
	var names := {}
	for f in w.defs["FAC"].size():
		names[f] = w.fname(f)
	if kind == "war" or kind == "peace" or kind == "ally":
		for key in army_mm:
			var A: Dictionary = army_mm[key]
			if text.contains(w.fname(A["a"])) or text.contains(w.fname(A["b"])):
				return A["front"]
	for r in ml.cities:
		if text.contains(str(w.defs["REG"][r]["name"])):
			return city_pos(r)
	for f in names:
		if text.contains(str(names[f])):
			var rs: Array = w.regions_of(f)
			if not rs.is_empty():
				return city_pos(int(rs[0]["id"]))
	if text.contains("浮空仙门"):
		return city_pos(WorldIsles.HOME)
	return Vector3.INF


# ---------- v109：域外魔潮 ----------
# 天上一道天裂（rift.gdshader），紫黑魔气从裂口垂到地面；地上魔兵（弟子人物烘焙，压暗）与魔狼（mo_wolf*）
# 绕州城成群游荡；一条魔蛟在天裂下盘旋；村落冒紫焰黑烟。镇压成功时十名弟子御剑扑下，天裂合拢，一团白光。

const MO_MEN := 30
const MO_WOLF := 16
const RIFT_H := 190.0
const STRIKE_T := 9.0

var mojie: Node3D
var mo_men: Crowd
var mo_wolves: Crowd
var mo_dragon: MeshInstance3D
var mo_rift: MeshInstance3D
var mat_mo: ShaderMaterial
var _dfit := Transform3D()
var _mo_r := -1
var _mo_n := -1
var _mo_c := Vector3.ZERO
var _strike: Dictionary = {}
var _mo_k := ""
var mojie_count := 0              # 测试读数：魔物个数（魔兵 + 魔狼 + 魔蛟）
var strike_count := 0
var rift_open := 0.0


func _wolf_frames() -> Array:
	var out: Array = []
	for f in 4:
		var p := "res://models/mainland/mo_wolf%d.res" % f
		if ResourceLoader.exists(p):
			out.append(load(p))
	return out if not out.is_empty() else horse()


func _mojie_build() -> void:
	if mojie != null:
		return
	mojie = Node3D.new()
	mojie.name = "Mojie"
	add_child(mojie)
	mat_mo = ShaderMaterial.new()
	mat_mo.shader = load("res://core/mojie_fig.gdshader")
	mo_men = Crowd.new(mojie, "MoMen", walk(0), MO_MEN, mat_mo, 1)
	var mw := mat_mo.duplicate() as ShaderMaterial
	mw.set_shader_parameter("use_custom", 0.0)
	mw.set_shader_parameter("glow", Color(1.0, 0.22, 0.35))
	mo_wolves = Crowd.new(mojie, "MoWolves", _wolf_frames(), MO_WOLF, mw)
	mo_dragon = MeshInstance3D.new()
	mo_dragon.name = "MoDragon"
	mo_dragon.mesh = Prefab.get_mesh("beast_jiao_dragon")
	_dfit = Prefab.fit("beast_jiao_dragon", 60.0, true)
	var md := mat_mo.duplicate() as ShaderMaterial
	md.set_shader_parameter("use_custom", 0.0)
	md.set_shader_parameter("rim", 2.4)
	mo_dragon.material_override = md
	mo_dragon.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mojie.add_child(mo_dragon)
	mo_rift = MeshInstance3D.new()
	mo_rift.name = "Rift"
	var q := QuadMesh.new()
	q.size = Vector2(1, 1)
	mo_rift.mesh = q
	var rm := ShaderMaterial.new()
	rm.shader = load("res://core/rift.gdshader")
	mo_rift.material_override = rm
	mo_rift.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mojie.add_child(mo_rift)
	mojie.visible = false


func _mojie_state() -> void:
	var R: Realms = runtime.realms
	if R == null:
		return
	var r := R.mojie_at()
	var n := int(R.mj().get("n", 0))
	if _mo_n >= 0 and n > _mo_n and int(R.mj().get("win", -1)) >= 0 and _mo_r >= 0:
		_strike = {"t0": _clock, "to": _mo_c + Vector3(0, RIFT_H, 0), "boom": false}
	_mo_n = n
	var mk := R.mojie_kind()
	if r == _mo_r and mk == _mo_k:
		return
	_mo_r = r
	_mo_k = mk
	_mojie_build()
	for c in mojie.get_children():
		if str(c.name).begins_with("MoSmoke"):
			c.queue_free()
	if r < 0:
		if _strike.is_empty():
			mojie.visible = false
		return
	_mo_c = city_pos(r) if ml.cities.has(r) else focus_of_region(r)
	mojie.visible = true
	rift_open = 0.0
	mo_rift.position = _mo_c + Vector3(0, RIFT_H, 0)
	mo_rift.scale = Vector3(200.0, 150.0, 1.0)
	(mo_rift.material_override as ShaderMaterial).set_shader_parameter("seed", float(r) * 3.7)
	# 魔气垂柱（从天裂到地面）
	var col := _smoke_col(_mo_c, RIFT_H, 0.0)
	col.name = "MoSmokeCol"
	var cm := col.material_override as ShaderMaterial
	# v111：心魔是淡紫白的幻雾，妖兽是暗赤
	cm.set_shader_parameter("tint", {"xin": Color(0.62, 0.52, 0.85, 0.55), "yao": Color(0.30, 0.06, 0.04, 0.75)}.get(_mo_k, Color(0.20, 0.05, 0.28, 0.75)))
	cm.set_shader_parameter("speed", -0.10)
	col.mesh.size = Vector2(46.0, RIFT_H)
	col.position += Vector3(0, -4.0, 0)
	mojie.add_child(col)
	# 四周村落起紫焰
	for k in 5:
		var a := float(k) / 5.0 * TAU + float(r) * 0.9
		var p := _mo_c + Vector3(cos(a) * 55.0, 0, sin(a) * 55.0)
		var sm := _smoke_col(p, 40.0 + float(k % 3) * 10.0, 1.2)
		sm.name = "MoSmoke%d" % k
		var m2 := sm.material_override as ShaderMaterial
		m2.set_shader_parameter("tint", Color(0.10, 0.06, 0.12, 0.85))
		m2.set_shader_parameter("fire_col", {"xin": Color(0.85, 0.75, 1.0), "yao": Color(1.0, 0.38, 0.12)}.get(_mo_k, Color(0.75, 0.2, 1.0)))
		mojie.add_child(sm)


func _upd_mojie() -> void:
	mojie_count = 0
	if mojie == null or not mojie.visible:
		return
	var active := _mo_r >= 0
	if not _strike.is_empty():
		var st := (_clock - float(_strike["t0"])) / STRIKE_T
		if st >= 0.62 and not bool(_strike["boom"]):
			_strike["boom"] = true
			_flash(_strike["to"])
		if st >= 0.62:
			active = false
		if st >= 1.0:
			_strike = {}
			if _mo_r < 0:
				mojie.visible = false
				return
	var c := _mo_c
	rift_open = move_toward(rift_open, 1.0 if active else 0.0, 0.05)
	(mo_rift.material_override as ShaderMaterial).set_shader_parameter("open", rift_open)
	for ch in mojie.get_children():
		if str(ch.name).begins_with("MoSmoke"):
			(ch as Node3D).visible = active
	var shown := active or rift_open > 0.05
	# v111：天魔 = 魔兵 + 半数魔狼 + 魔蛟；心魔 = 少量幻影魔兵；妖兽 = 全部魔狼 + 魔蛟
	var nm: int = {"xin": 18, "yao": 0}.get(_mo_k, MO_MEN)
	var nw: int = {"xin": 0, "yao": MO_WOLF}.get(_mo_k, MO_WOLF / 2)
	mo_men.mm.visible_instance_count = nm if active else 0
	mo_wolves.mm.visible_instance_count = nw if active else 0
	mo_dragon.visible = shown and _mo_k != "xin"
	if not shown:
		return
	if active:
		# 魔兵：三股，绕城外缓缓兜圈，冲向村落又折回
		var mcol := Color(0.55, 0.45, 0.85) if _mo_k == "xin" else Color(0.16, 0.04, 0.10)
		for i in nm:
			var band := float(i % 3)
			var a := _clock * (0.05 + band * 0.012) * (1.0 if i % 2 == 0 else -1.0) + float(i) * 0.71
			var rr := 70.0 + band * 22.0 + sin(_clock * 0.3 + float(i)) * 10.0
			var p := c + Vector3(cos(a) * rr, 0, sin(a) * rr)
			p.y = gy(p.x, p.z)
			var tang := Vector3(-sin(a), 0, cos(a)) * (1.0 if i % 2 == 0 else -1.0)
			mo_men.put(i, p, atan2(tang.x, tang.z), mcol, FIG_K * 1.8)
		# 魔狼：更快，贴着外圈奔跑
		for i in nw:
			var a := _clock * 0.16 + float(i) * TAU / float(maxi(1, nw))
			var rr := 125.0 + sin(_clock * 0.5 + float(i) * 1.3) * 12.0
			var p := c + Vector3(cos(a) * rr, 0, sin(a) * rr)
			p.y = gy(p.x, p.z)
			var tang := Vector3(-sin(a), 0, cos(a))
			mo_wolves.put(i, p, atan2(tang.x, tang.z), Color(1, 1, 1), FIG_K * 2.2)
		mojie_count = nm + nw + (0 if _mo_k == "xin" else 1)
	# 魔蛟：在天裂下盘旋，上下起伏
	var da := _clock * 0.22
	var dp := c + Vector3(cos(da) * 70.0, RIFT_H - 40.0 + sin(_clock * 0.7) * 10.0, sin(da) * 70.0)
	var fwd := Vector3(-sin(da), 0.05 * cos(_clock * 0.7), cos(da))
	# 模型长轴是 +X（头在 +X 端），与 BeastRaid 同法转 90 度
	mo_dragon.transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), dp) * Transform3D(Basis(Vector3.UP, deg_to_rad(90.0)), Vector3.ZERO) * _dfit


func _flash(at: Vector3) -> void:
	var n := Node3D.new()
	n.name = "Puff"
	add_child(n)
	for k in 4:
		var s := _smoke_col(at + Vector3(float(k - 2) * 14.0, -60.0, float(k % 2) * 10.0), 70.0, 0.0)
		(s.material_override as ShaderMaterial).set_shader_parameter("tint", Color(1.0, 0.97, 0.88, 0.75))
		(s.material_override as ShaderMaterial).set_shader_parameter("speed", 0.3)
		n.add_child(s)
	_puffs.append({"node": n, "t": 4.0})
