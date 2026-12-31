class_name CharDress
extends RefCounted
## v80：弟子装扮——代码生成的发髻、发冠、发簪、发带、背剑、玉佩、葫芦，外加每人不同的道袍配色和衣纹。
## 发饰挂在头骨、背剑挂在胸椎、佩饰挂在骨盆上，随动作一起动。
## 网格全部由 SurfaceTool 现做（按样式缓存），材质沿用头发的 mat_locks：顶点 alpha=1 用发丝贴图，alpha=0 用顶点色（金玉、绸带）。

const GOLD := Color(0.86, 0.66, 0.30)
const JADE := Color(0.36, 0.70, 0.58)
const SILVER := Color(0.78, 0.80, 0.84)
const LACQUER := Color(0.20, 0.10, 0.08)
const RED := Color(0.66, 0.16, 0.14)
const GOURD := Color(0.72, 0.52, 0.22)
const HAIR := Color(1, 1, 1, 1)

## 重制 M4（2027-01-01）：外门袍色压深一档，和内门、真传的白袍远看就分得开
## 每个品级四套配色 [袍身, 滚边, 腰带]：外门灰蓝 / 灰绿 / 藕灰 / 麻褐；内门白底配四种滚边；真传米白金边、白底朱红、白底青、玄色金边
const PALETTES := [
	[[Color(0.34, 0.45, 0.56), Color(0.22, 0.32, 0.44), Color(0.30, 0.42, 0.34)],
	 [Color(0.42, 0.50, 0.38), Color(0.28, 0.34, 0.22), Color(0.46, 0.32, 0.20)],
	 [Color(0.46, 0.42, 0.52), Color(0.26, 0.26, 0.38), Color(0.44, 0.26, 0.28)],
	 [Color(0.54, 0.45, 0.34), Color(0.32, 0.26, 0.20), Color(0.26, 0.36, 0.40)]],
	[[Color(0.86, 0.87, 0.88), Color(0.30, 0.48, 0.72), Color(0.28, 0.42, 0.66)],
	 [Color(0.84, 0.88, 0.86), Color(0.22, 0.50, 0.46), Color(0.20, 0.42, 0.40)],
	 [Color(0.86, 0.84, 0.88), Color(0.42, 0.32, 0.60), Color(0.36, 0.28, 0.55)],
	 [Color(0.88, 0.86, 0.82), Color(0.55, 0.25, 0.22), Color(0.45, 0.20, 0.18)]],
	[[Color(0.90, 0.87, 0.80), Color(0.78, 0.60, 0.25), Color(0.66, 0.22, 0.18)],
	 [Color(0.92, 0.88, 0.84), Color(0.70, 0.28, 0.24), Color(0.78, 0.60, 0.25)],
	 [Color(0.86, 0.90, 0.88), Color(0.20, 0.50, 0.48), Color(0.78, 0.60, 0.25)],
	 [Color(0.30, 0.32, 0.40), Color(0.80, 0.64, 0.30), Color(0.66, 0.22, 0.18)]]]

## 衣纹：0 素面，1 下摆云纹带，2 袍身暗条纹，3 袖口宽边点纹
const PATTERNS := 4

## 发式（男 / 女各四种），见 _hair_mesh
const HAIR_STYLES := 4


static func h(key: float, i: int) -> float:
	var v := sin(key * 12.9898 + float(i) * 78.233) * 43758.5453
	return v - floorf(v)


## v84：发色（乘在原来的墨色上）：乌黑、黑褐、栗色、青黑、深棕
const HAIR_TINTS := [Vector3(1.0, 1.0, 1.0), Vector3(1.45, 1.12, 0.82), Vector3(1.95, 1.25, 0.78), Vector3(0.82, 0.95, 1.35), Vector3(1.6, 1.22, 0.95)]
const HAIR_W := [0.40, 0.22, 0.12, 0.14, 0.12]


static func hair_tint_of(key: float) -> int:
	var x := h(key, 8)
	for i in HAIR_W.size():
		x -= float(HAIR_W[i])
		if x < 0.0:
			return i
	return 0


## 一个弟子的装扮选择（只由种子和品级决定，存档读回来样子不变）
static func pick(key: float, g: int, r: int) -> Dictionary:
	var hair := int(h(key, 1) * HAIR_STYLES)
	if r == 2 and h(key, 2) < 0.5:
		hair = 1 if g == 0 else 3    # 真传多戴发冠 / 小冠
	# 重制 M4 身份层次：外门素衣不佩剑（偶尔挂葫芦）；内门必有腰间玉佩；真传必背剑、戴小冠
	var belt := int(h(key, 6) * 3.0) % 3
	var sword := h(key, 5) < (0.25 + 0.15 * float(r))
	if r == 0:
		belt = 2 if belt == 2 else 0
		sword = false
	elif r == 1:
		belt = 1
	else:
		belt = 1
		sword = true
	return {
		"pal": int(h(key, 3) * 4.0) % 4,
		"pat": int(h(key, 4) * PATTERNS) % PATTERNS,
		"hair": hair,
		"sword": sword,
		"crown": r == 2,
		"belt": belt,     # 0 无，1 玉佩，2 葫芦
		"height": 0.95 + h(key, 7) * 0.10,
		"hcol": hair_tint_of(key),
	}


## 给角色穿戴；r 变化（晋升）时重做。返回选择结果。
static func dress(ch: Node3D, key: float, g: int, r: int) -> Dictionary:
	var p := pick(key, g, r)
	var col: Array = PALETTES[r][p["pal"]]
	for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
		var gi := mi as GeometryInstance3D
		gi.set_instance_shader_parameter("robe_col", col[0])
		gi.set_instance_shader_parameter("trim_col", col[1])
		gi.set_instance_shader_parameter("sash_col", col[2])
		gi.set_instance_shader_parameter("pattern", float(p["pat"]))
		gi.set_instance_shader_parameter("plain", 1.0 if r == 0 else 0.0)
	set_hair_tint(ch, HAIR_TINTS[int(p["hcol"])])
	accessorize(ch, g, int(p["hair"]), bool(p["sword"]), int(p["belt"]), col[1], -1, bool(p["crown"]))
	return p


## 头发和发髻（Dress_Hair）一起换色
static func set_hair_tint(ch: Node3D, t: Vector3) -> void:
	var sk := ch.get_node_or_null("Armature/Skeleton3D")
	if sk == null:
		return
	var hm := sk.get_node_or_null("Hair") as GeometryInstance3D
	if hm != null:
		hm.set_instance_shader_parameter("hair_tint", t)
	var dm := sk.get_node_or_null("Dress_Hair/Mesh") as GeometryInstance3D
	if dm != null:
		dm.set_instance_shader_parameter("hair_tint", t)


## 只挂发饰 / 背剑 / 佩饰（长老、掌门等自带袍色的人物用）。hair 4 = 只戴冠不加髻（配银发）
static func accessorize(ch: Node3D, g: int, hair: int, sword: bool, belt: int, ribbon: Color, pattern := -1, crown_on := false, whisk := false) -> void:
	var sk := ch.get_node("Armature/Skeleton3D") as Skeleton3D
	for n in sk.get_children():
		if str(n.name).begins_with("Dress_"):
			sk.remove_child(n)
			n.queue_free()
	if pattern >= 0:
		for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
			(mi as GeometryInstance3D).set_instance_shader_parameter("pattern", float(pattern))
	# v94 新模型自带发型与发带，不再加发髻 / 冠
	if not bool(ch.get_meta("hd", false)):
		_attach(sk, "Head", "Dress_Hair", _hair_mesh(g, hair, ribbon))
	elif crown_on:
		# 重制 M4：新模型自带发髻，真传 / 长老只加一顶金冠
		_attach(sk, "Head", "Dress_Hair", _hd_crown(g))
	if whisk:
		_attach(sk, "hand_r", "Dress_Whisk", _whisk_mesh())
	# v84：新挂的发髻跟着头发的颜色走
	var hm := sk.get_node_or_null("Hair") as GeometryInstance3D
	var dm := sk.get_node_or_null("Dress_Hair/Mesh") as GeometryInstance3D
	if hm != null and dm != null:
		var t: Variant = hm.get_instance_shader_parameter("hair_tint")
		if t is Vector3:
			dm.set_instance_shader_parameter("hair_tint", t)
	if sword and not (bool(ch.get_meta("hd", false)) and g == 0):   # v94 新男弟子腰间自带佩剑
		_attach(sk, "spine_03", "Dress_Sword", _sword_mesh())
	if belt > 0:
		_attach(sk, "pelvis", "Dress_Belt", _belt_mesh(belt, g))


static func _attach(sk: Skeleton3D, bone: String, nm: String, mesh: Mesh) -> void:
	if mesh == null:
		return
	var bi := sk.find_bone(bone)
	if bi < 0:
		return
	var ba := BoneAttachment3D.new()
	ba.name = nm
	sk.add_child(ba)
	ba.bone_name = bone
	var mi := MeshInstance3D.new()
	mi.name = "Mesh"
	mi.mesh = mesh
	# 网格按“角色空间、以骨骼静止位置为原点”建模，这里抵消骨骼静止朝向
	mi.transform = Transform3D(sk.get_bone_global_rest(bi).basis.inverse(), Vector3.ZERO)
	ba.add_child(mi)


static var _cache: Dictionary = {}
static var _mat: Material


static func material() -> Material:
	if _mat == null:
		# 发丝材质的双面版本：小件网格的绕序不必讲究
		var base: ShaderMaterial = load("res://models/chars/mat_locks.tres")
		var sh := Shader.new()
		sh.code = base.shader.code.replace("shader_type spatial;", "shader_type spatial;\nrender_mode cull_disabled;")
		var m := ShaderMaterial.new()
		m.shader = sh
		m.set_shader_parameter("strands", base.get_shader_parameter("strands"))
		_mat = m
	return _mat


static func _cached(k: String, f: Callable) -> Mesh:
	if not _cache.has(k):
		var st := SurfaceTool.new()
		st.begin(Mesh.PRIMITIVE_TRIANGLES)
		f.call(st)
		st.generate_normals()
		var m := st.commit()
		if m != null and m.get_surface_count() > 0:
			m.surface_set_material(0, material())
		_cache[k] = m
	return _cache[k]


## 发式。头骨原点在后颈上方：男 y 1.60，女 y 1.55；头顶约高 0.22，后脑在 z -0.13。
static func _hair_mesh(g: int, style: int, ribbon: Color) -> Mesh:
	var rc := ribbon.lerp(Color(0.9, 0.9, 0.9), 0.15)
	if g == 1 and style == 0:
		return null    # 女弟子原发型
	return _cached("hair_%d_%d_%s" % [g, style, rc.to_html(false)], func(st: SurfaceTool) -> void:
		if g == 0:
			var top := Vector3(0, 0.215, -0.035)
			match style:
				0:  # 发髻 + 玉簪
					ellipsoid(st, top, Vector3(0.042, 0.038, 0.044), HAIR)
					hairpin(st, top + Vector3(0, 0.004, 0), 0.075, JADE)
				1:  # 发冠
					ellipsoid(st, top, Vector3(0.040, 0.036, 0.042), HAIR)
					crown(st, top + Vector3(0, -0.006, 0), 0.047, 0.040, GOLD)
					hairpin(st, top + Vector3(0, 0.010, 0), 0.085, GOLD)
				2:  # 发髻 + 发带
					ellipsoid(st, top, Vector3(0.042, 0.038, 0.044), HAIR)
					band(st, top + Vector3(0, -0.012, 0), 0.046, 0.012, rc)
					ribbons(st, top + Vector3(0, -0.01, -0.045), rc, 0.30)
				3:  # 道髻（高而尖）+ 银簪
					ellipsoid(st, top + Vector3(0, 0.012, 0), Vector3(0.034, 0.050, 0.036), HAIR)
					hairpin(st, top + Vector3(0, 0.02, 0), 0.07, SILVER)
				4:  # 只戴金冠（长老银发，不加黑髻）
					crown(st, top + Vector3(0, -0.02, 0), 0.044, 0.042, GOLD)
					hairpin(st, top + Vector3(0, 0.0, 0), 0.085, GOLD)
		else:
			# 女弟子原发型已有左右双髻（带玉饰），只往上加：0 原样，1 右髻插步摇，2 双髻垂发带，3 头顶小冠
			var top := Vector3(0, 0.215, -0.03)
			var bun_r := Vector3(-0.07, 0.19, -0.04)
			var bun_l := Vector3(0.07, 0.19, -0.04)
			match style:
				4:
					crown(st, top + Vector3(0, -0.012, 0.0), 0.034, 0.030, GOLD)
				1:
					cylinder(st, bun_r + Vector3(0.03, 0.04, 0.0), bun_r + Vector3(-0.045, -0.01, 0.0), 0.0045, GOLD, 6)
					flower(st, bun_r + Vector3(0.035, 0.045, 0.0), 0.013, GOLD)
					for k in 3:
						bead(st, bun_r + Vector3(-0.05, -0.03 - k * 0.022, 0.0), 0.007, JADE if k % 2 == 0 else GOLD)
				2:
					for b in [bun_r, bun_l]:
						band(st, b + Vector3(0, -0.005, 0), 0.04, 0.010, rc)
					ribbons(st, Vector3(0, 0.16, -0.10), rc, 0.30)
				3:
					crown(st, top + Vector3(0, -0.012, 0.0), 0.034, 0.030, GOLD)
	)


## 新模型头顶金冠（真传 / 长老）。位置按新模型头骨实测
static func _hd_crown(g: int) -> Mesh:
	return _cached("hdcrown_%d" % g, func(st: SurfaceTool) -> void:
		var top: Vector3 = HD_CROWN_TOP[g]
		crown(st, top, 0.040 if g == 0 else 0.032, 0.036 if g == 0 else 0.028, GOLD)
		if g == 0:
			hairpin(st, top + Vector3(0, 0.014, 0), 0.08, GOLD)
	)

const HD_CROWN_TOP := [Vector3(0, 0.165, -0.045), Vector3(0, 0.245, -0.02)]


## 长老拂尘：握在右手，柄朝前，银白马尾顺着手指方向垂下（静止姿态里手臂朝 -x）
static func _whisk_mesh() -> Mesh:
	return _cached("whisk", func(st: SurfaceTool) -> void:
		var grip := Vector3(-0.07, -0.01, 0.0)
		var top := grip + Vector3(0, 0, 0.20)
		cylinder(st, grip + Vector3(0, 0, -0.05), top, 0.011, LACQUER, 8)
		bead(st, grip + Vector3(0, 0, -0.055), 0.016, GOLD)
		band(st, top, 0.016, 0.02, GOLD)
		var white := Color(0.94, 0.93, 0.88)
		for k in 14:
			var a := TAU * float(k) / 14.0
			var o := Vector3(0, cos(a), sin(a)) * 0.012
			var end := top + Vector3(-0.38 - h(float(k), 3) * 0.06, cos(a) * 0.035, sin(a) * 0.035 + 0.02)
			cylinder(st, top + o, end, 0.0045, white, 4)
	)


## 背剑：剑柄从右肩后探出，剑鞘斜贴后背
static func _sword_mesh() -> Mesh:
	return _cached("sword", func(st: SurfaceTool) -> void:
		var hilt_top := Vector3(-0.15, 0.30, -0.17)
		var tip := Vector3(0.17, -0.40, -0.17)
		var dirv := (tip - hilt_top).normalized()
		var guard := hilt_top + dirv * 0.13
		cylinder(st, hilt_top, guard, 0.013, Color(0.25, 0.14, 0.10), 8)   # 缠绳剑柄
		bead(st, hilt_top - dirv * 0.012, 0.018, GOLD)                    # 剑首
		var side := dirv.cross(Vector3(0, 0, 1)).normalized()
		box_along(st, guard, dirv, side, 0.018, 0.075, 0.028, GOLD)        # 剑格
		box_along(st, guard + dirv * 0.018, dirv, side, 0.58, 0.038, 0.022, LACQUER)  # 剑鞘
		box_along(st, guard + dirv * 0.06, dirv, side, 0.025, 0.044, 0.026, GOLD)     # 鞘口箍
		box_along(st, guard + dirv * 0.56, dirv, side, 0.04, 0.042, 0.025, GOLD)      # 鞘尾
	)


## 腰间佩饰：1 玉佩（右胯）+ 红穗，2 葫芦（左胯）
static func _belt_mesh(kind: int, g: int) -> Mesh:
	var w := 0.17 if g == 0 else 0.15
	return _cached("belt_%d_%d" % [kind, g], func(st: SurfaceTool) -> void:
		if kind == 1:
			var c := Vector3(-w - 0.012, -0.08, 0.06)
			cylinder(st, c + Vector3(0, 0.07, 0), c + Vector3(0, 0.03, 0), 0.003, RED, 5)
			disc(st, c, 0.032, 0.008, JADE)
			cylinder(st, c + Vector3(0, -0.03, 0), c + Vector3(0, -0.11, 0), 0.007, RED, 6)
		else:
			var c := Vector3(w + 0.015, -0.10, 0.03)
			cylinder(st, c + Vector3(0, 0.09, 0), c + Vector3(0, 0.05, 0), 0.003, RED, 5)
			ellipsoid(st, c + Vector3(0, 0.03, 0), Vector3(0.022, 0.024, 0.022), GOURD)
			ellipsoid(st, c + Vector3(0, -0.025, 0), Vector3(0.034, 0.038, 0.034), GOURD)
			band(st, c + Vector3(0, 0.008, 0), 0.016, 0.006, RED)
	)


# ---------- 几何小件 ----------

static func _v(st: SurfaceTool, p: Vector3, uv: Vector2, c: Color) -> void:
	st.set_color(c)
	st.set_uv(uv)
	st.add_vertex(p)


static func ellipsoid(st: SurfaceTool, c: Vector3, r: Vector3, col: Color, seg := 10, rings := 7) -> void:
	var cc := col if col == HAIR else Color(col.r, col.g, col.b, 0.0)
	for i in rings:
		var a0 := PI * float(i) / rings
		var a1 := PI * float(i + 1) / rings
		for j in seg:
			var b0 := TAU * float(j) / seg
			var b1 := TAU * float(j + 1) / seg
			var p := [_sp(a0, b0), _sp(a0, b1), _sp(a1, b1), _sp(a1, b0)]
			var uv := [Vector2(float(j) / seg, float(i) / rings), Vector2(float(j + 1) / seg, float(i) / rings),
				Vector2(float(j + 1) / seg, float(i + 1) / rings), Vector2(float(j) / seg, float(i + 1) / rings)]
			for k in [0, 2, 1, 0, 3, 2]:
				_v(st, c + (p[k] as Vector3) * r, uv[k], cc)


static func _sp(a: float, b: float) -> Vector3:
	return Vector3(sin(a) * cos(b), cos(a), sin(a) * sin(b))


static func cylinder(st: SurfaceTool, a: Vector3, b: Vector3, r: float, col: Color, seg := 8) -> void:
	var cc := Color(col.r, col.g, col.b, 0.0)
	var d := (b - a).normalized()
	var u := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
	var w := d.cross(u)
	for j in seg:
		var t0 := TAU * float(j) / seg
		var t1 := TAU * float(j + 1) / seg
		var o0 := (u * cos(t0) + w * sin(t0)) * r
		var o1 := (u * cos(t1) + w * sin(t1)) * r
		var q := [a + o0, a + o1, b + o1, b + o0]
		for k in [0, 1, 2, 0, 2, 3]:
			_v(st, q[k], Vector2.ZERO, cc)
		# 两端封口
		for e in [[a, o1, o0], [b, o0, o1]]:
			_v(st, e[0], Vector2.ZERO, cc)
			_v(st, (e[0] as Vector3) + (e[1] as Vector3), Vector2.ZERO, cc)
			_v(st, (e[0] as Vector3) + (e[2] as Vector3), Vector2.ZERO, cc)


static func bead(st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	ellipsoid(st, c, Vector3.ONE * r, col, 8, 5)


static func hairpin(st: SurfaceTool, c: Vector3, half: float, col: Color) -> void:
	cylinder(st, c - Vector3(half, 0, 0), c + Vector3(half, 0, 0), 0.0045, col, 6)
	bead(st, c + Vector3(half + 0.006, 0, 0), 0.011, col)


static func crown(st: SurfaceTool, c: Vector3, r: float, hgt: float, col: Color) -> void:
	# 椭圆冠筒 + 前额小尖
	var cc := Color(col.r, col.g, col.b, 0.0)
	var seg := 14
	for j in seg:
		var t0 := TAU * float(j) / seg
		var t1 := TAU * float(j + 1) / seg
		var p0 := Vector3(cos(t0) * r, 0, sin(t0) * r * 1.1)
		var p1 := Vector3(cos(t1) * r, 0, sin(t1) * r * 1.1)
		var lift0 := hgt * (1.0 + 0.35 * maxf(0.0, sin(t0)))
		var lift1 := hgt * (1.0 + 0.35 * maxf(0.0, sin(t1)))
		var q := [c + p0, c + p1, c + p1 + Vector3(0, lift1, 0), c + p0 + Vector3(0, lift0, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			_v(st, q[k], Vector2.ZERO, cc)
	bead(st, c + Vector3(0, hgt * 1.3, r * 1.05), 0.009, JADE)


static func band(st: SurfaceTool, c: Vector3, r: float, hgt: float, col: Color) -> void:
	var cc := Color(col.r, col.g, col.b, 0.0)
	var seg := 12
	for j in seg:
		var t0 := TAU * float(j) / seg
		var t1 := TAU * float(j + 1) / seg
		var p0 := Vector3(cos(t0), 0, sin(t0)) * r
		var p1 := Vector3(cos(t1), 0, sin(t1)) * r
		var q := [c + p0 - Vector3(0, hgt * 0.5, 0), c + p1 - Vector3(0, hgt * 0.5, 0), c + p1 + Vector3(0, hgt * 0.5, 0), c + p0 + Vector3(0, hgt * 0.5, 0)]
		for k in [0, 1, 2, 0, 2, 3]:
			_v(st, q[k], Vector2.ZERO, cc)


## 两条垂在脑后的发带（双面），略向外飘
static func ribbons(st: SurfaceTool, c: Vector3, col: Color, length: float) -> void:
	var cc := Color(col.r, col.g, col.b, 0.0)
	for sx in [-1.0, 1.0]:
		var n := 6
		for i in n:
			var u0 := float(i) / n
			var u1 := float(i + 1) / n
			var p0 := c + Vector3(sx * (0.012 + u0 * 0.03), -u0 * length, -u0 * u0 * 0.05)
			var p1 := c + Vector3(sx * (0.012 + u1 * 0.03), -u1 * length, -u1 * u1 * 0.05)
			var wv := Vector3(0.012, 0, 0)
			var q := [p0 - wv, p0 + wv, p1 + wv, p1 - wv]
			for k in [0, 1, 2, 0, 2, 3]:
				_v(st, q[k], Vector2.ZERO, cc)


static func flower(st: SurfaceTool, c: Vector3, r: float, col: Color) -> void:
	for k in 5:
		var a := TAU * float(k) / 5.0
		bead(st, c + Vector3(cos(a), sin(a), 0.2) * r * 0.8, r * 0.55, col)
	bead(st, c, r * 0.45, GOLD)


static func disc(st: SurfaceTool, c: Vector3, r: float, thick: float, col: Color) -> void:
	# 玉璧：朝外（x 方向）的扁圆片，中间小孔不做（远看不出）
	cylinder(st, c - Vector3(thick * 0.5, 0, 0), c + Vector3(thick * 0.5, 0, 0), r, col, 14)


static func box_along(st: SurfaceTool, a: Vector3, d: Vector3, side: Vector3, length: float, width: float, depth: float, col: Color) -> void:
	var cc := Color(col.r, col.g, col.b, 0.0)
	var w := side * width * 0.5
	var t := d.cross(side).normalized() * depth * 0.5
	var b := a + d * length
	var corners := [a - w - t, a + w - t, a + w + t, a - w + t, b - w - t, b + w - t, b + w + t, b - w + t]
	var faces := [[0, 1, 2, 3], [5, 4, 7, 6], [0, 4, 5, 1], [1, 5, 6, 2], [2, 6, 7, 3], [3, 7, 4, 0]]
	for f in faces:
		for k in [0, 1, 2, 0, 2, 3]:
			_v(st, corners[f[k]], Vector2.ZERO, cc)
