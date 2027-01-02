class_name SectFauna
extends Node3D
## 重制 M4 灵兽（纯环境，不可点、不给奖励、无战斗属性）：
##   仙鹤：白鹳骨架模型（vinish.dev，CC BY 4.0，见 CREDITS），白天不时从云外飞来，落在主岛空地上走动、啄食、引颈，
##     有弟子走近就振翅飞走；夜里不来。空中路径：云外起点 → 抬高的弧线 → 滑翔落地；离开时反向爬升。
##   灵鹿：Quaternius 鹿（CC0）改成月白毛色，两只在主岛空地上漫步、低头吃草、抬头张望，绕开建筑和岛外，弟子走近就让开。
## 栖息点 / 行走点只取主岛上没被建筑、树、香炉占的格子（和弟子走路同一张格子表）。
## 远处（镜头 > FAR_ANIM）停骨骼动画，> FAR_HIDE 隐藏；逻辑照走，回到近处接着原来的动作，不重置。
## 只用自己的随机数，不碰游戏随机数，不写存档。

const STORK := "res://models/birds/white-stork.glb"
const DEER := "res://models/beasts/deer.glb"
const CRANE_N := 3
const DEER_N := 2
const CRANE_K := 0.85          # 白鹳原身高约 1.0，缩到 0.85 格（弟子 1.24 格）
const DEER_K := 0.2            # 鹿原身长约 5，缩到约 1.0 格
const CRANE_WALK := 0.32
const DEER_WALK := 0.42
const SHY_R := 1.3             # 弟子走近到这个距离，鹤飞走 / 鹿让开
const FAR_ANIM := 46.0
const FAR_HIDE := 95.0
const FLY_T := 9.0             # 从云外飞到落点的秒数

var sect: Node3D
var rng := RandomNumberGenerator.new()
var cranes: Array = []
var deer: Array = []
var night := false
var _scan := 0.0
var _tiles: Array = []


func _ready() -> void:
	rng.seed = 4410
	if ResourceLoader.exists(STORK):
		var ps: PackedScene = load(STORK)
		for i in CRANE_N:
			var n: Node3D = ps.instantiate()
			n.name = "Crane%d" % i
			n.visible = false
			add_child(n)
			_crane_look(n)
			var ap := n.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap != null:
				for c in ["Fly", "Glide", "Walk", "Idle", "Peck"]:
					var a := ap.get_animation(c)
					if a != null:
						a.loop_mode = Animation.LOOP_LINEAR
				ap.playback_default_blend_time = 0.35
			cranes.append({"node": n, "ap": ap, "st": "away", "t": 6.0 + 14.0 * i + rng.randf() * 10.0, "clip": "",
				"from": Vector3.ZERO, "to": Vector3.ZERO, "goal": Vector3.ZERO, "k": 0.0, "yaw": 0.0})
	if ResourceLoader.exists(DEER):
		var pd: PackedScene = load(DEER)
		for i in DEER_N:
			var n2: Node3D = pd.instantiate()
			n2.name = "Deer%d" % i
			n2.visible = false
			add_child(n2)
			_deer_coat(n2)
			var ap2 := n2.find_child("AnimationPlayer", true, false) as AnimationPlayer
			if ap2 != null:
				for c in ["Walk", "Idle", "Idle_2", "Eating", "Idle_Headlow"]:
					var a2 := ap2.get_animation("AnimalArmature|" + c)
					if a2 != null:
						a2.loop_mode = Animation.LOOP_LINEAR
				ap2.playback_default_blend_time = 0.4
			deer.append({"node": n2, "ap": ap2, "st": "idle", "t": rng.randf_range(1.0, 4.0), "clip": "", "goal": Vector3.ZERO,
				"placed": false, "yaw": rng.randf() * TAU})


## 白鹳改仙鹤相：红腿红嘴换成鹤的乌腿、灰绿嘴（羽色黑白本来就像）
func _crane_look(n: Node3D) -> void:
	var tint := {"Leg": Color(0.2, 0.19, 0.18), "Beak": Color(0.6, 0.6, 0.5)}
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s) as BaseMaterial3D
			if src == null or not tint.has(src.resource_name):
				continue
			var d := src.duplicate() as BaseMaterial3D
			d.albedo_color = tint[src.resource_name]
			m.set_surface_override_material(s, d)


## 月白毛色：原来的棕色三档换成偏冷的白，保留明暗层次
func _deer_coat(n: Node3D) -> void:
	var tint := {"Main_Light": Color(0.95, 0.94, 0.9), "Main": Color(0.86, 0.84, 0.8), "Main_Dark": Color(0.7, 0.69, 0.67),
		"Eye_Lighter": Color(0.55, 0.78, 0.85)}
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			var src := m.mesh.surface_get_material(s) as BaseMaterial3D
			if src == null or not tint.has(src.resource_name):
				continue
			var d := src.duplicate() as BaseMaterial3D
			d.albedo_color = tint[src.resource_name]
			if src.resource_name == "Main_Light":
				d.emission_enabled = true
				d.emission = Color(0.55, 0.85, 1.0)
				d.emission_energy_multiplier = 0.06
			m.set_surface_override_material(s, d)


## 主岛可落脚的格子（世界坐标，格心）
func _free_tiles() -> Array:
	var out: Array = []
	var anim: Variant = sect.get("anim") if sect != null else null
	if anim == null:
		return out
	var isl: Dictionary = sect.get("_isl_tiles") if sect.get("_isl_tiles") != null else {}
	var arr: Variant = isl.get(0, null)
	if arr == null:
		return out
	var land: Dictionary = anim._land
	var occ: Dictionary = anim._occ
	for t in arr:
		var tt: Vector2i = t
		if occ.has(tt):
			continue
		# 四邻也都在岛上、不贴建筑：离崖边和墙根远一点
		var ok := true
		for dv: Vector2i in [Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1)]:
			var nb: Vector2i = tt + dv
			if occ.has(nb) or not land.has(nb):
				ok = false
				break
		if ok:
			out.append(Vector3(float(tt.x) * 2.0, 0, float(tt.y) * 2.0))
	return out


func _ground(p: Vector3) -> float:
	var g: float = sect.ground(p.x, p.z)
	return 0.0 if g == -INF else g


func _clear_line(a: Vector3, b: Vector3) -> bool:
	var anim: Variant = sect.get("anim")
	if anim == null:
		return true
	return not anim._blocked(a, b)


## 离这里最近的弟子（水平距离）
func _near_disciple(p: Vector3) -> Vector3:
	var anim: Variant = sect.get("anim")
	var best := Vector3.INF
	var bd := INF
	if anim == null:
		return best
	for k in anim.brains:
		var q: Vector3 = anim.brains[k]["pos"]
		var d := Vector2(q.x - p.x, q.z - p.z).length()
		if d < bd:
			bd = d
			best = q
	return best


func _play(e: Dictionary, clip: String, deer_clip := false) -> void:
	if str(e["clip"]) == clip:
		return
	e["clip"] = clip
	var ap: AnimationPlayer = e["ap"]
	var nm := ("AnimalArmature|" + clip) if deer_clip else clip
	if ap != null and ap.has_animation(nm):
		ap.play(nm)


func _lod(e: Dictionary, cam: Camera3D) -> void:
	var n: Node3D = e["node"]
	var ap: AnimationPlayer = e["ap"]
	var d := cam.global_position.distance_to(n.global_position) if cam != null else 0.0
	var show := bool(e.get("out", false)) and d < FAR_HIDE
	n.visible = show
	if ap != null:
		ap.active = show and d < FAR_ANIM


func _process(dt: float) -> void:
	if sect == null:
		return
	var _p0 := Prof.t0()
	var cam := get_viewport().get_camera_3d() if is_inside_tree() else null
	var nt := DetailMat.night > 0.5
	if nt != night:
		set_night(nt)
	_scan -= dt
	if _scan <= 0.0:
		_scan = 2.0
		_tiles = _free_tiles()
	var tiles: Array = _tiles
	for c in cranes:
		_tick_crane(c, dt, tiles)
		_lod(c, cam)
	for e in deer:
		_tick_deer(e, dt, tiles)
		_lod(e, cam)
	Prof.add("灵兽", _p0)


# ---------- 仙鹤 ----------
func _tick_crane(c: Dictionary, dt: float, tiles: Array) -> void:
	var n: Node3D = c["node"]
	c["t"] = float(c["t"]) - dt
	match str(c["st"]):
		"away":
			c["out"] = false
			if float(c["t"]) > 0.0 or night or tiles.is_empty():
				if float(c["t"]) <= 0.0:
					c["t"] = 5.0
				return
			var to: Vector3 = tiles[rng.randi() % tiles.size()]
			to += Vector3(rng.randf_range(-0.5, 0.5), 0, rng.randf_range(-0.5, 0.5))
			to.y = _ground(to)
			var a := rng.randf() * TAU
			c["from"] = to + Vector3(cos(a) * 70.0, 26.0 + rng.randf() * 10.0, sin(a) * 70.0)
			c["to"] = to
			c["k"] = 0.0
			c["st"] = "in"
			c["out"] = true
			_play(c, "Fly")
		"in", "leave":
			var leave := str(c["st"]) == "leave"
			c["k"] = minf(1.0, float(c["k"]) + dt / (FLY_T * (0.8 if leave else 1.0)))
			var k := float(c["k"])
			var a2: Vector3 = c["from"]
			var b2: Vector3 = c["to"]
			var e := k if leave else 1.0 - pow(1.0 - k, 2.0)   # 落地前减速、起飞时加速
			var p := a2.lerp(b2, e)
			p.y = lerpf(a2.y, b2.y, e) + sin(k * PI) * 6.0
			var dir := b2 - a2
			n.rotation = Vector3(0, atan2(dir.x, dir.z), 0)
			n.position = p
			n.scale = Vector3.ONE * CRANE_K
			if not leave and k > 0.72:
				_play(c, "Glide")
			if k >= 1.0:
				if leave:
					c["st"] = "away"
					c["t"] = rng.randf_range(25.0, 70.0)
					c["out"] = false
				else:
					c["st"] = "idle"
					c["t"] = rng.randf_range(1.5, 3.0)
					c["stay"] = rng.randf_range(30.0, 60.0)
					c["yaw"] = n.rotation.y
					_play(c, "Idle")
		"idle", "walk":
			c["stay"] = float(c["stay"]) - dt
			var dq := _near_disciple(n.position)
			var shy := dq != Vector3.INF and Vector2(dq.x - n.position.x, dq.z - n.position.z).length() < SHY_R
			if shy or night or float(c["stay"]) <= 0.0:
				var a3 := rng.randf() * TAU
				if shy:
					a3 = atan2(n.position.x - dq.x, n.position.z - dq.z)   # 背着弟子飞走
				c["from"] = n.position
				c["to"] = n.position + Vector3(sin(a3) * 70.0, 30.0, cos(a3) * 70.0)
				c["k"] = 0.0
				c["st"] = "leave"
				_play(c, "Fly")
				return
			if str(c["st"]) == "idle":
				if float(c["t"]) <= 0.0:
					var r := rng.randf()
					if r < 0.45:
						var a4 := rng.randf() * TAU
						var g := n.position + Vector3(cos(a4), 0, sin(a4)) * rng.randf_range(0.8, 2.2)
						if _on_land(g) and _clear_line(n.position, g):
							c["goal"] = g
							c["st"] = "walk"
							c["t"] = 8.0
							_play(c, "Walk")
							return
					var clip := "Peck" if r < 0.75 else ("Call" if r < 0.85 else "Idle")
					c["t"] = rng.randf_range(2.0, 4.5)
					_play(c, clip)
			else:
				_walk_to(c, n, CRANE_WALK, dt)
				if str(c["st"]) == "idle":
					_play(c, "Idle")


func _on_land(p: Vector3) -> bool:
	var anim: Variant = sect.get("anim")
	if anim == null:
		return false
	var t := Vector2i(int(round(p.x / 2.0)), int(round(p.z / 2.0)))
	return (anim._land as Dictionary).has(t) and not (anim._occ as Dictionary).has(t) and float(sect.ground(p.x, p.z)) != -INF


## 走向 goal：先转身再迈步；到了或超时转回 idle
func _walk_to(e: Dictionary, n: Node3D, speed: float, dt: float) -> void:
	var g: Vector3 = e["goal"]
	var d := Vector3(g.x - n.position.x, 0, g.z - n.position.z)
	if d.length() < 0.06 or float(e["t"]) <= 0.0:
		e["st"] = "idle"
		e["t"] = rng.randf_range(2.0, 5.0)
		return
	var want := atan2(d.x, d.z)
	n.rotation.y = lerp_angle(n.rotation.y, want, minf(1.0, dt * 3.5))
	var fwd := Vector3(sin(n.rotation.y), 0, cos(n.rotation.y))
	var p := n.position + fwd * speed * dt * clampf(fwd.dot(d.normalized()), 0.0, 1.0)
	p.y = _ground(p)
	n.position = p


# ---------- 灵鹿 ----------
func _tick_deer(e: Dictionary, dt: float, tiles: Array) -> void:
	var n: Node3D = e["node"]
	if not bool(e["placed"]):
		if tiles.is_empty():
			e["out"] = false
			return
		var p0: Vector3 = tiles[rng.randi() % tiles.size()]
		p0.y = _ground(p0)
		n.position = p0
		n.rotation.y = float(e["yaw"])
		n.scale = Vector3.ONE * DEER_K
		e["placed"] = true
		e["out"] = true
		_play(e, "Idle", true)
	# 岛变了、脚下格子被新建筑占了：换个空地重新出现
	if not tiles.is_empty() and not _on_land(n.position):
		e["placed"] = false
		return
	e["t"] = float(e["t"]) - dt
	if str(e["st"]) == "idle":
		var dq := _near_disciple(n.position)
		var shy := dq != Vector3.INF and Vector2(dq.x - n.position.x, dq.z - n.position.z).length() < SHY_R
		if float(e["t"]) <= 0.0 or shy:
			var base := rng.randf() * TAU
			if shy:
				base = atan2(n.position.x - dq.x, n.position.z - dq.z)
			for i in 6:
				var a := base + (rng.randf_range(-0.6, 0.6) if shy else rng.randf() * TAU)
				var g := n.position + Vector3(sin(a), 0, cos(a)) * rng.randf_range(1.5, 4.0)
				if _on_land(g) and _clear_line(n.position, g):
					e["goal"] = g
					e["st"] = "walk"
					e["t"] = 14.0
					_play(e, "Walk", true)
					return
			e["t"] = rng.randf_range(2.0, 4.0)
			var cl: Array = ["Eating", "Idle", "Idle_2", "Idle_Headlow", "Eating"]
			_play(e, str(cl[rng.randi() % cl.size()]), true)
	else:
		_walk_to(e, n, DEER_WALK, dt)
		if str(e["st"]) == "idle":
			_play(e, "Eating" if rng.randf() < 0.5 else "Idle", true)
		var ap: AnimationPlayer = e["ap"]
		if ap != null and str(e["clip"]) == "Walk":
			ap.speed_scale = 1.0


## 夜里鹤不来、在岛上的飞走；鹿的月白毛色在夜里略亮
func set_night(on: bool) -> void:
	night = on
	for e in deer:
		for mi in (e["node"] as Node3D).find_children("*", "MeshInstance3D", true, false):
			var m := mi as MeshInstance3D
			for s in m.mesh.get_surface_count():
				var mt := m.get_surface_override_material(s) as BaseMaterial3D
				if mt != null and mt.emission_enabled:
					mt.emission_energy_multiplier = 0.22 if on else 0.06


func visible_count() -> int:
	var c := 0
	for e in cranes + deer:
		if bool(e.get("out", false)):
			c += 1
	return c
