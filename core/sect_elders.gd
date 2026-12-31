class_name SectElders
extends Node3D
## v61 宗门长老（对照旧版 v6.9.4）：大殿、传功殿、执法堂门前各站一位长老。
## 用弟子同一套人物（Quaternius CC0，同骨架）换长老道袍配色、银发、长须；平时抱臂站立，
## 弟子突破时最近的长老施法护法（突破到第 4 境以上三位一起施法）。远处停动画省电。

const POSTS := [
	{"t": "hall", "name": "大长老", "dz": 2.0, "dx": 0.7},
	{"t": "chuangong", "name": "传功长老", "dz": 1.12, "dx": 0.0},
	{"t": "law", "name": "执法长老", "dz": 1.12, "dx": 0.0}]
# 长老道袍：袍 / 边 / 腰带
const ROBES := [
	[Color(0.36, 0.26, 0.40), Color(0.78, 0.64, 0.36), Color(0.56, 0.22, 0.18)],
	[Color(0.18, 0.30, 0.46), Color(0.82, 0.70, 0.40), Color(0.80, 0.66, 0.30)],
	[Color(0.20, 0.20, 0.22), Color(0.66, 0.16, 0.12), Color(0.70, 0.58, 0.30)]]
const IDLE := "Idle_FoldArms_Loop"
const CAST_IN := "Spell_Simple_Shoot"
const CAST_LOOP := "Spell_Simple_Idle_Loop"
const CAST_SECS := 3.0
const FAR := 40.0

var sect: Node3D
var vfx: Node
var elders: Array = []        # Dictionary per post (or empty {})
var _hair_mat: StandardMaterial3D
var _beard_mesh: ArrayMesh
var _beard_mat: StandardMaterial3D


func _ready() -> void:
	for i in POSTS.size():
		elders.append({})


func hair_material() -> StandardMaterial3D:
	if _hair_mat == null:
		var src: StandardMaterial3D = load("res://models/chars/mat_hair.tres")
		_hair_mat = src.duplicate()
		_hair_mat.albedo_color = Color(0.86, 0.85, 0.82)
		_hair_mat.roughness = 0.55
	return _hair_mat


func beard_material() -> StandardMaterial3D:
	if _beard_mat == null:
		_beard_mat = hair_material().duplicate()
		_beard_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	return _beard_mat


## 长须：从下巴垂下的扁锥，带发丝贴图 UV（模型空间，单位米，未缩放）
func beard_mesh() -> ArrayMesh:
	if _beard_mesh != null:
		return _beard_mesh
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rings := 6
	var segs := 10
	var length := 0.26
	var pts: Array = []
	for r in rings + 1:
		var t := float(r) / rings
		var w := lerpf(0.065, 0.006, pow(t, 0.8))
		var d := lerpf(0.035, 0.004, t)
		var row: Array = []
		for s in segs + 1:
			var a := PI * float(s) / segs   # 只做前半圈（贴着下巴）
			row.append(Vector3(cos(a) * w, -t * length, sin(a) * d + t * 0.075 + t * t * 0.03))
		pts.append(row)
	for r in rings:
		for s in segs:
			var a: Vector3 = pts[r][s]
			var b: Vector3 = pts[r][s + 1]
			var c: Vector3 = pts[r + 1][s + 1]
			var e: Vector3 = pts[r + 1][s]
			var uv := func(rr: int, ss: int) -> Vector2: return Vector2(float(ss) / segs, float(rr) / rings)
			for tri in [[a, b, c, [r, s], [r, s + 1], [r + 1, s + 1]], [a, c, e, [r, s], [r + 1, s + 1], [r + 1, s]]]:
				for k in 3:
					var ix: Array = tri[3 + k]
					st.set_uv(uv.call(int(ix[0]), int(ix[1])))
					st.add_vertex(tri[k])
	st.generate_normals()
	st.generate_tangents()
	_beard_mesh = st.commit()
	return _beard_mesh


func _head_bone(sk: Skeleton3D) -> int:
	for i in sk.get_bone_count():
		var n := sk.get_bone_name(i).to_lower()
		if n == "head" or n.ends_with("head"):
			return i
	return -1


func make_elder(idx: int) -> Node3D:
	if not DiscipleAnim.char_assets():
		return null
	var ch: Node3D = DiscipleAnim.instantiate_character(0)   # v95：长老也换新模型（银发 + 长须）；v76：4.7 蒙皮路径修正（原来直接实例化会不蒙皮）
	ch.name = "Elder_%d" % idx
	var ap := AnimationPlayer.new()
	ap.name = "AP"
	ch.add_child(ap)
	ap.add_animation_library("", load("res://models/chars/anims.res"))
	ap.playback_default_blend_time = 0.3
	var col: Array = ROBES[idx % ROBES.size()]
	for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
		var gi := mi as GeometryInstance3D
		gi.set_instance_shader_parameter("robe_col", col[0])
		gi.set_instance_shader_parameter("trim_col", col[1])
		gi.set_instance_shader_parameter("sash_col", col[2])
		gi.set_instance_shader_parameter("silver", 1.0)
	for nm in ["Hair", "Eyebrows"]:
		for mi in ch.find_children(nm, "MeshInstance3D", true, false):
			(mi as MeshInstance3D).material_override = hair_material()
	var sks := ch.find_children("*", "Skeleton3D", true, false)
	if not sks.is_empty():
		add_beard(sks[0] as Skeleton3D, beard_material())
	# v81：长老戴金冠、腰挂玉佩或葫芦，衣纹按人不同
	CharDress.accessorize(ch, 0, 4, false, 1 + idx % 2, col[1], [1, 3, 2, 1][idx % 4], true, true)
	return ch


## 给人物骨架挂长须（挂在头骨上，跟着动画走）。mat 为空用银须；给了 col 就把材质染成这个颜色
func add_beard(sk: Skeleton3D, mat: StandardMaterial3D = null, col := Color(-1, 0, 0)) -> MeshInstance3D:
	var hb := _head_bone(sk)
	if hb < 0:
		return null
	if mat == null:
		mat = beard_material()
	if col.r >= 0.0:
		mat.albedo_color = col
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var att := BoneAttachment3D.new()
	att.name = "BeardAtt"
	sk.add_child(att)
	att.bone_idx = hb
	var beard := MeshInstance3D.new()
	beard.name = "Beard"
	beard.mesh = beard_mesh()
	beard.material_override = mat
	# 头骨静止姿势下：下巴在头骨原点前下方
	var rest := sk.get_bone_global_rest(hb)
	var want := Transform3D(Basis(), rest.origin + Vector3(0, 0.012, 0.098))
	beard.transform = rest.affine_inverse() * want
	att.add_child(beard)
	return beard


func play(e: Dictionary, clip: String) -> void:
	var ap: AnimationPlayer = (e["node"] as Node).get_node("AP")
	if ap.has_animation(clip) and ap.current_animation != clip:
		ap.play(clip)
	e["clip"] = clip


func _building(t: String) -> Dictionary:
	if sect == null or sect.get("runtime") == null:
		return {}
	for b in sect.runtime.state["buildings"]:
		if String(b["type"]) == t:
			return b
	return {}


## sect 在建筑同步后调用
func sync() -> void:
	for i in POSTS.size():
		var post: Dictionary = POSTS[i]
		var b := _building(String(post["t"]))
		var e: Dictionary = elders[i]
		if b.is_empty():
			if not e.is_empty():
				if is_instance_valid(e["node"]):
					(e["node"] as Node).queue_free()
				elders[i] = {}
			continue
		if e.is_empty():
			var n := make_elder(i)
			if n == null:
				continue
			add_child(n)
			e = {"node": n, "name": post["name"], "cast": 0.0, "clip": "", "bid": int(b["id"])}
			elders[i] = e
			play(e, IDLE)
			(n.get_node("AP") as AnimationPlayer).seek(float(i) * 0.7, true)
		_place(e, b, post)


func _center(b: Dictionary) -> Vector3:
	var def: Dictionary = sect.runtime.sim.B[b["type"]]
	return Vector3((float(b["x"]) + (float(def["s"]) - 1.0) * 0.5) * 2.0, 0, (float(b["z"]) + (float(def["s"]) - 1.0) * 0.5) * 2.0)


## 这个点是否落在别的建筑占地里（格子 2 米，占地半宽 = 规格 s）
func blocked(p: Vector3, own_id: int) -> bool:
	for b in sect.runtime.state["buildings"]:
		if int(b["id"]) == own_id:
			continue
		var c := _center(b)
		var h: float = float(sect.runtime.sim.B[b["type"]]["s"]) + 0.15
		if absf(p.x - c.x) < h and absf(p.z - c.z) < h:
			return true
	return false


## 门前站位，被别的建筑挡住就换到门前两侧、侧面、背面
func spots(post: Dictionary, size: float) -> Array:
	var dz := float(post["dz"])
	var dx := float(post["dx"])
	var side := size + 0.2
	return [Vector3(dx, 0, dz), Vector3(-dx - 0.8 if dx >= 0.0 else 0.8, 0, dz), Vector3(0.8, 0, dz),
		Vector3(side, 0, 0.3), Vector3(-side, 0, 0.3), Vector3(0, 0, -side)]


func _place(e: Dictionary, b: Dictionary, post: Dictionary) -> void:
	var def: Dictionary = sect.runtime.sim.B[b["type"]]
	var c := _center(b)
	var k := 1.0 + 0.08 * (float(b["lvl"]) - 1.0)
	var ry := deg_to_rad(float(b["rot"]) * 90.0)
	var pick := Vector3.INF
	var face := ry
	for loc in spots(post, float(def["s"])):
		var off := Basis(Vector3.UP, ry) * (loc as Vector3) * k
		var p := Vector3(c.x + off.x, 0, c.z + off.z)
		if not blocked(p, int(b["id"])):
			pick = p
			var lv := loc as Vector3
			face = ry if lv.z > 0.5 else ry + atan2(lv.x, lv.z)
			break
	if pick == Vector3.INF:
		var off0 := Basis(Vector3.UP, ry) * Vector3(float(post["dx"]), 0, float(post["dz"])) * k
		pick = Vector3(c.x + off0.x, 0, c.z + off0.z)
	pick.y = float(sect.call("ground", pick.x, pick.z))
	var n: Node3D = e["node"]
	n.transform = Transform3D(Basis(Vector3.UP, face).scaled(Vector3.ONE * DiscipleAnim.CH_SCALE * 1.04), pick)
	e["pos"] = pick
	e["face"] = face
	e["bid"] = int(b["id"])


func nearest(p: Vector3) -> Dictionary:
	var best: Dictionary = {}
	var bd := 1e9
	for e in elders:
		if e.is_empty() or not e.has("pos"):
			continue
		var d := (e["pos"] as Vector3).distance_to(p)
		if d < bd:
			bd = d
			best = e
	return best


func cast(e: Dictionary, at := Vector3.INF) -> bool:
	if e.is_empty() or float(e["cast"]) > 0.0:
		return false
	e["cast"] = CAST_SECS
	play(e, CAST_IN)
	var n: Node3D = e["node"]
	if at != Vector3.INF:
		var d := at - n.global_position
		if Vector2(d.x, d.z).length() > 0.2:
			n.rotation.y = atan2(d.x, d.z)
	if vfx != null and vfx.has_method("burst"):
		var hand := n.global_position + Vector3(0, 1.0, 0) + n.global_transform.basis.z.normalized() * 0.25
		vfx.call("burst", hand, Color(0.75, 0.95, 1.0), 14, 1.6, 0.1, 0.8)
	return true


## SectVfx 发现弟子突破时调用
func on_break(p: Vector3, realm: int) -> int:
	var n := 0
	if realm >= 4:
		for e in elders:
			if cast(e, p):
				n += 1
	elif cast(nearest(p), p):
		n = 1
	return n


func _process(dt: float) -> void:
	var cam := get_viewport().get_camera_3d() if get_viewport() != null else null
	for e in elders:
		if e.is_empty() or not is_instance_valid(e["node"]):
			continue
		var n: Node3D = e["node"]
		var ap: AnimationPlayer = n.get_node("AP")
		var far := cam != null and cam.global_position.distance_to(n.global_position) > FAR
		ap.speed_scale = 0.0 if far else 1.0
		if float(e["cast"]) > 0.0:
			e["cast"] = float(e["cast"]) - dt
			if String(e["clip"]) == CAST_IN and not ap.is_playing():
				play(e, CAST_LOOP)
			elif String(e["clip"]) == CAST_IN and ap.current_animation_position > ap.current_animation_length * 0.95:
				play(e, CAST_LOOP)
			if float(e["cast"]) <= 0.0:
				play(e, IDLE)
				n.rotation.y = float(e.get("face", n.rotation.y))


func _building_by_id(id: int) -> Dictionary:
	if sect == null:
		return {}
	for b in sect.runtime.state["buildings"]:
		if int(b["id"]) == id:
			return b
	return {}


func names() -> Array:
	var out: Array = []
	for e in elders:
		if not e.is_empty():
			out.append(String(e["name"]))
	return out
