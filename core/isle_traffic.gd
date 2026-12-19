class_name IsleTraffic
extends Node3D
## v76：岛与岛之间的人物往来（御剑飞行，身后一道剑光）。只是画面，读九州状态，不改规则：
## · 本宗弟子出任务：从大殿飞往目标州的岛；任务结束飞回。
## · 贵客来访（天机待办里的来访事件）：来客从其势力的岛飞到大殿前；事件处理掉后飞回。
## · 各势力之间：平时有使者、商队往来（交好的更常走动，万宝商会最勤）；交战的两家有三人一队的剑修互袭。

const POOL := 10
const SCALE := 1.3
const SPEED := 30.0            # 米/秒
const AMBIENT_MIN := 5.0
const AMBIENT_MAX := 10.0
const FLY_CLIP := "Idle_FoldArms_Loop"
const FAR := 160.0             # 超过这个距离停动画

var runtime: GameRuntime
var isles: WorldIsles
var sect: Node3D
var flyers: Array = []         # [{node, ap, trail, tmat, busy, a, b, t, len, top, col}]
var _acc := 0.0
var _next_amb := 3.0
var _seen_m: Dictionary = {}   # 任务键 -> 州
var _seen_v: Dictionary = {}   # 来访 uid -> 势力岛
var _rng := RandomNumberGenerator.new()
var launched := 0              # 测试用：累计起飞次数
var log_kinds: Array = []      # 测试用：最近起飞的类型


func _ready() -> void:
	_rng.seed = 7601
	if not DiscipleAnim.char_assets():
		return
	for i in POOL:
		flyers.append(_make(i))


func _make(i: int) -> Dictionary:
	# 与弟子同一套取角色的方式（4.7 蒙皮路径修正 + 共享动作库），否则会是 T 字姿势
	var ch: Node3D = DiscipleAnim.instantiate_character(1 if i % 3 == 1 else 0)
	ch.name = "Flyer_%d" % i
	var ap := AnimationPlayer.new()
	ap.name = "AP"
	ch.add_child(ap)
	ap.add_animation_library("", DiscipleAnim._char_lib)
	ch.scale = Vector3.ONE * SCALE
	# v81：来往的修士也穿不同的袍子、戴不同发饰
	CharDress.dress(ch, 0.71 + float(i) * 1.913, 1 if i % 3 == 1 else 0, i % 3)
	ch.visible = false
	add_child(ch)
	if ap.has_animation(FLY_CLIP):
		ap.play(FLY_CLIP)
		ap.seek(float(i) * 0.41, true)
	for gi in ch.find_children("*", "GeometryInstance3D", true, false):
		(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var sw := MeshInstance3D.new()
	sw.name = "Sword"
	sw.mesh = DiscipleAnim.sword_mesh()
	sw.scale = Vector3.ONE * (1.5 / SCALE)
	sw.position = Vector3(0, -0.04, 0)
	ch.add_child(sw)
	# 剑光：一条细长发光带，沿飞行方向拖在身后
	var tr := MeshInstance3D.new()
	tr.name = "Trail"
	var bm := BoxMesh.new()
	bm.size = Vector3(0.1, 0.1, 1.0)
	tr.mesh = bm
	var tm := StandardMaterial3D.new()
	tm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	tm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	tm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	tm.albedo_color = Color(0.7, 0.9, 1.0, 0.5)
	tr.material_override = tm
	tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	tr.visible = false
	add_child(tr)
	return {"node": ch, "ap": ap, "trail": tr, "tmat": tm, "busy": false, "a": Vector3.ZERO, "b": Vector3.ZERO, "t": 0.0, "len": 1.0, "top": 0.0, "col": Color.WHITE, "kind": ""}


func _tint(f: Dictionary, col: Color) -> void:
	for mi in (f["node"] as Node3D).find_children("Robe", "MeshInstance3D", true, false):
		var gi := mi as GeometryInstance3D
		gi.set_instance_shader_parameter("robe_col", col.darkened(0.12))
		gi.set_instance_shader_parameter("trim_col", Color(0.86, 0.72, 0.40).lerp(col.lightened(0.5), 0.25))
		gi.set_instance_shader_parameter("sash_col", col.darkened(0.45))
	(f["tmat"] as StandardMaterial3D).albedo_color = Color(col.lightened(0.45), 0.5)


## 从 a 飞到 b；返回是否起飞（池满则不飞）
func launch(a: Vector3, b: Vector3, col: Color, kind: String) -> bool:
	if a == Vector3.INF or b == Vector3.INF:
		return false
	for f in flyers:
		if f["busy"]:
			continue
		f["busy"] = true
		f["a"] = a
		f["b"] = b
		f["t"] = 0.0
		var d := a.distance_to(b)
		f["len"] = maxf(2.0, d / SPEED)
		f["top"] = maxf(a.y, b.y) + 10.0 + d * 0.05
		f["kind"] = kind
		_tint(f, col)
		(f["node"] as Node3D).visible = true
		(f["trail"] as Node3D).visible = true
		_place(f, 0.0)
		launched += 1
		log_kinds.append(kind)
		while log_kinds.size() > 20:
			log_kinds.pop_front()
		return true
	return false


func busy_count() -> int:
	return flyers.filter(func(f): return f["busy"]).size()


func path_at(f: Dictionary, u: float) -> Vector3:
	var e := u * u * (3.0 - 2.0 * u)
	var a: Vector3 = f["a"]
	var b: Vector3 = f["b"]
	var p := a.lerp(b, e)
	var mid := lerpf(a.y, b.y, e)
	p.y = mid + pow(sin(u * PI), 2.0) * (float(f["top"]) - lerpf(a.y, b.y, 0.5))
	return p


func _place(f: Dictionary, u: float) -> void:
	var p := path_at(f, u)
	var q := path_at(f, minf(1.0, u + 0.02))
	if u >= 0.98:
		q = p + (path_at(f, 1.0) - path_at(f, 0.96))
	var v := q - p
	var n: Node3D = f["node"]
	var flat := Vector3(v.x, 0, v.z)
	if flat.length() > 0.001:
		n.global_transform = Transform3D(Basis.looking_at(-flat.normalized(), Vector3.UP).scaled(Vector3.ONE * SCALE), p)
	else:
		n.global_position = p
	var tr: Node3D = f["trail"]
	var L := clampf(SPEED * 0.35 * sin(u * PI) + 1.0, 1.0, 11.0)
	if v.length() > 0.001:
		var dir := v.normalized()
		var up := Vector3.UP if absf(dir.y) < 0.98 else Vector3.FORWARD
		# 局部 z 轴拉长（Basis.scaled 是按世界轴缩放，会把剑光拉成一片）
		tr.global_transform = Transform3D(Basis.looking_at(dir, up) * Basis.from_scale(Vector3(1, 1, L)), p - dir * (L * 0.5 + 0.4) + Vector3(0, 0.05, 0))


func hall_point(k := 0) -> Vector3:
	var c := Vector3(0, 0, 4)
	if runtime != null:
		for b in runtime.state["buildings"]:
			if b["type"] == "hall":
				var s := float(runtime.sim.B["hall"]["s"])
				c = Vector3((float(b["x"]) + (s - 1.0) * 0.5) * 2.0, 0.0, (float(b["z"]) + (s - 1.0) * 0.5) * 2.0 + 6.0)
	c += Vector3(float(k % 3 - 1) * 1.6, 0, float(k / 3) * 1.4)
	if sect != null and sect.has_method("ground"):
		c.y = float(sect.call("ground", c.x, c.z)) + 0.4
	return c


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	for f in flyers:
		if not f["busy"]:
			continue
		f["t"] = float(f["t"]) + dt
		var u := clampf(float(f["t"]) / float(f["len"]), 0.0, 1.0)
		_place(f, u)
		var ap: AnimationPlayer = f["ap"]
		ap.speed_scale = 0.0 if (cam != null and cam.global_position.distance_to((f["node"] as Node3D).global_position) > FAR) else 1.0
		if u >= 1.0:
			f["busy"] = false
			(f["node"] as Node3D).visible = false
			(f["trail"] as Node3D).visible = false
	_acc += dt
	if _acc >= 1.0:
		_acc = 0.0
		_watch()
	_next_amb -= dt
	if _next_amb <= 0.0:
		_next_amb = _rng.randf_range(AMBIENT_MIN, AMBIENT_MAX)
		ambient()


func _w() -> Dictionary:
	return runtime.world.W if runtime != null and runtime.world != null else {}


func fac_col(f: Variant) -> Color:
	return WorldIsles.owner_col(runtime.world.defs, f)


## 盯九州状态：新任务起飞、任务结束回宗；新来访飞来、处理完飞回
func _watch() -> void:
	var W := _w()
	if W.is_empty() or isles == null:
		return
	var now_m: Dictionary = {}
	for m in W.get("missions", []):
		var key := str(m.get("id", "")) + "|" + str(m.get("seed", ""))
		var r := int(m.get("r", WorldIsles.HOME))
		now_m[key] = r
		if not _seen_m.has(key) and r != WorldIsles.HOME:
			launch(hall_point(_seen_m.size()), isles.isle_top(r, _seen_m.size()), WorldIsles.PLAYER_COL, "mission_out")
	for key in _seen_m:
		if not now_m.has(key) and int(_seen_m[key]) != WorldIsles.HOME:
			launch(isles.isle_top(int(_seen_m[key]), 1), hall_point(1), WorldIsles.PLAYER_COL, "mission_back")
	_seen_m = now_m
	var now_v: Dictionary = {}
	for e in W.get("evq", []):
		if str(e.get("id", "")) != "x_visit":
			continue
		var f := int((e.get("data", {}) as Dictionary).get("f", -1))
		if f < 0:
			continue
		var uid := str(e.get("uid", ""))
		var r := isles.isle_of_faction(f)
		now_v[uid] = [r, f]
		if not _seen_v.has(uid) and r >= 0:
			launch(isles.isle_top(r), hall_point(2), fac_col(f), "visit_in")
	for uid in _seen_v:
		if not now_v.has(uid):
			var rf: Array = _seen_v[uid]
			if int(rf[0]) >= 0:
				launch(hall_point(2), isles.isle_top(int(rf[0])), fac_col(int(rf[1])), "visit_out")
	_seen_v = now_v


## 势力之间的日常往来；交战双方则是三人一队互袭
func ambient() -> void:
	var W := _w()
	if W.is_empty() or isles == null or busy_count() >= POOL - 3:
		return
	var alive: Array = []
	for i in W["fac"].size():
		if bool(W["fac"][i].get("alive", false)) and isles.isle_of_faction(i) >= 0:
			alive.append(i)
	# 交战（含本宗）
	var wars: Array = W.get("wars", []).duplicate()
	if not wars.is_empty() and _rng.randf() < 0.45:
		var w: Dictionary = wars[_rng.randi() % wars.size()]
		var sa := _side_isle(w.get("a"))
		var sb := _side_isle(w.get("b"))
		if sa != Vector3.INF and sb != Vector3.INF:
			var att: Variant = w.get("a") if _rng.randf() < 0.5 else w.get("b")
			var from := sa if att == w.get("a") else sb
			var to := sb if att == w.get("a") else sa
			for k in 3:
				launch(from + Vector3(k * 2.0 - 2.0, k * 0.8, 0), to + Vector3(k * 2.0 - 2.0, 0, k), fac_col(att), "war")
			return
	if alive.size() < 2:
		return
	# 使者 / 商队：万宝商会（6）更勤，交好的两家更常走动
	var a: int = 6 if (6 in alive and _rng.randf() < 0.35) else alive[_rng.randi() % alive.size()]
	var best := -1
	var best_s := -INF
	for b in alive:
		if b == a:
			continue
		var s := runtime.world.relation(a, b) + _rng.randf() * 60.0
		if s > best_s:
			best_s = s
			best = b
	if best < 0:
		return
	launch(isles.isle_top(isles.isle_of_faction(a), _rng.randi() % 4), isles.isle_top(isles.isle_of_faction(best), _rng.randi() % 4), fac_col(a), "envoy")


func _side_isle(s: Variant) -> Vector3:
	if s is String and s == "P":
		for r in isles.isles:
			if isles.owner_of(r) is String:
				return isles.isle_top(r)
		return hall_point(4)
	if (s is int or s is float) and int(s) >= 0:
		var r := isles.isle_of_faction(int(s))
		return isles.isle_top(r) if r >= 0 else Vector3.INF
	return Vector3.INF
