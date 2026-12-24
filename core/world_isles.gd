class_name WorldIsles
extends Node3D
## v76：九州同处一片云海。除豫州（本宗）外的八州各是一座远处的浮空大岛，方位按九州地图摆放；
## 岛上是该州原主势力风格的殿宇、树木，插着「现在占据者」的旗帜（被攻下就换旗），岛上方写着「州名 · 势力」。
## 人物往来见 IsleTraffic。v90：我方在该州建了分舵，岛上就立起本宗风格的分舵殿（随等级变大）和本宗旗，名字后写分舵等级与驻守。

const ISLE_K := 1.8          # 岛整体放大（地块 2 米一格 × 1.8）
const R_K := 3.3             # 地图坐标 → 场景距离
const R_MIN := 215.0
const R_MAX := 300.0
const HOME := 4              # 豫州 = 本宗
const PLAYER_COL := Color(0.36, 0.86, 0.72)
const NONE_COL := Color(0.62, 0.62, 0.62)
## 各阵营的殿宇（GlbKit 实景模型名, 宽度米）：主殿居中，其余绕一圈；同阵营也按州错开顺序
const STYLE := {
	"zheng": [["g_estate", 11.0], ["vn_painted-memorial-archway", 6.0], ["g_tower", 5.0], ["sh_academy_age4", 5.0], ["g_courtyard", 6.0], ["vn_hexagonal-garden-pavilion", 4.0], ["sh_temple_age5", 5.0]],
	"mo": [["g_tower", 7.0], ["vn_drum-tower", 8.0], ["sh_barracks_age3", 5.5], ["g_house", 5.5], ["sh_watch_tower_age2", 3.0], ["vn_city-gate-tower", 9.0]],
	"yao": [["g_painter", 9.0], ["vn_stilt-house", 6.0], ["g_teahouse", 8.0], ["vn_round-earthen-ring-house", 7.0], ["g_painter", 6.0], ["vn_hexagonal-garden-pavilion", 4.0]],
	"fan": [["vn_palace-hall", 14.0], ["g_paifang", 8.0], ["g_tower", 5.0], ["sh_temple_age5", 5.0], ["vn_drum-tower", 7.0], ["g_house", 5.5]],
	"shang": [["g_store", 9.0], ["vn_chinese-teahouse", 8.0], ["g_estate", 8.0], ["sh_market_age4", 6.0], ["g_gatehouse", 7.0], ["vn_water-town-house", 7.0]],
	"san": [["g_courtyard", 8.0], ["vn_stilt-house", 6.0], ["g_teahouse", 8.0], ["sh_house_age2", 5.0], ["vn_loess-cave-dwelling", 8.0], ["g_painter", 6.5]],
}

var runtime: GameRuntime
var isles: Dictionary = {}    # 州序号 -> {node, base, banners, flag_mat, label, owner, br}
const BRANCH_KINDS := ["sh_temple_age3", "vn_drum-tower", "vn_palace-hall"]   # 分舵 1/2/3 级
const BRANCH_W := [5.5, 6.5, 8.0]
## v92：分舵值守弟子（只是画面）：每级一人在殿前值守，其中一人来回巡视；有弟子驻守再多一人站在旗下。
const GUARD_SCALE := 1.3
const GUARD_FAR := 220.0      # 镜头离岛超过这个距离停动画
const GUARD_WALK := 1.6       # 巡视速度 米/秒
var _t := 0.0
var _sync_acc := 99.0
var _font: Font


static func isle_layout(r: int, reg: Array) -> Vector3:
	var R: Dictionary = reg[r]
	var H: Dictionary = reg[HOME]
	var v := Vector2(float(R["x"]) - float(H["x"]), float(R["z"]) - float(H["z"]))
	var d := clampf(v.length() * R_K, R_MIN, R_MAX)
	# v85：方向按九州真实方位（Geo），距离仍按原来的地图间距
	var g := Geo.zhou_km(r) - Geo.zhou_km(HOME)
	var dir := g.normalized() if g.length() > 0.01 else (v.normalized() if v.length() > 0.01 else Vector2(1, 0))
	return Vector3(dir.x * d, 8.0 + IslandGen.h2(r, 31, 3) * 22.0, dir.y * d)


func _ready() -> void:
	_font = load("res://fonts/wenkai.ttf") as Font
	if runtime == null or runtime.world == null:
		return
	var defs: Dictionary = runtime.world.defs
	var reg: Array = defs["REG"]
	for r in reg.size():
		if r == HOME:
			continue
		var home_fac := -1
		for f in defs["FAC"]:
			if int(f["home"]) == r:
				home_fac = int(f["id"])
		isles[r] = _make_isle(r, isle_layout(r, reg), home_fac)
	sync()


func _isle_tiles(r: int) -> Array:
	var out: Array = []
	for t in IslandGen.blob(7):
		var d := Vector2(t).length()
		if d > 5.5 and IslandGen.h2(t.x + r * 17, t.y, 5.0) > 0.6:
			continue
		out.append(t)
	return out


func _make_isle(r: int, pos: Vector3, home_fac: int) -> Dictionary:
	var root := Node3D.new()
	root.name = "Isle_%d" % r
	add_child(root)
	root.position = pos
	var body := Node3D.new()
	body.name = "Body"
	root.add_child(body)
	body.scale = Vector3.ONE * ISLE_K
	body.rotation.y = IslandGen.h2(r, 33, 3) * TAU
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	IslandGen.build_into(st, _isle_tiles(r), 40.0 + r * 7.0, 2.4)
	var im := st.commit()
	im.surface_set_material(0, IslandGen.material())
	var mi := MeshInstance3D.new()
	mi.name = "Ground"
	mi.mesh = im
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mi)
	# 殿宇
	var camp := "san"
	if home_fac >= 0:
		camp = str(runtime.world.defs["FAC"][home_fac]["camp"])
	var kinds: Array = STYLE.get(camp, STYLE["san"])
	var n := kinds.size()
	for i in n:
		var kind: String = kinds[i][0]
		if not GlbKit.has(kind):
			continue
		var b := MeshInstance3D.new()
		b.name = "B_" + kind
		b.mesh = GlbKit.mesh(kind)
		b.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := (float(i) / float(maxi(1, n - 1)) + float(r) * 0.13) * TAU
		var p := Vector3(0, 0, -1.5) if i == 0 else Vector3(cos(a) * 8.5, 0, sin(a) * 8.5 + 1.0)
		b.position = p
		b.rotation.y = 0.0 if i == 0 else atan2(-p.x, -p.z)
		b.scale = Vector3.ONE * float(kinds[i][1])
		body.add_child(b)
	# 树
	for i in 7:
		# 远岛上的树用低面数松树（实景树一株两万面，八座岛撑不起）
		var tr := MeshInstance3D.new()
		tr.mesh = Mainland.pine_mesh(1, 2)   # v93：园林迎客松
		tr.scale = Vector3.ONE * (0.55 + 0.1 * float(i % 3))
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := float(i) / 7.0 * TAU + 0.4
		tr.position = Vector3(cos(a) * 12.0, 0, sin(a) * 12.0)
		tr.rotation.y = a
		body.add_child(tr)
	# v95：岛上几块实拍山石
	var rv := Flora.rock_variants()
	for i in 4:
		if rv.is_empty():
			break
		var rk := MeshInstance3D.new()
		rk.mesh = rv[(i * 3 + 1) % rv.size()]
		var a3 := float(i) / 4.0 * TAU + 1.1
		var sz := 1.4 + 0.5 * float(i % 3)
		rk.transform = Transform3D(Basis(Vector3.UP, a3 * 2.3).scaled(Vector3.ONE * sz), Vector3(cos(a3) * 13.5, -0.1, sin(a3) * 13.5))
		body.add_child(rk)
	# 旗：四面占据者旗帜（颜色随占据者变）
	var flag_mat := StandardMaterial3D.new()
	flag_mat.albedo_color = NONE_COL
	flag_mat.emission_enabled = true
	flag_mat.emission = NONE_COL
	flag_mat.emission_energy_multiplier = 0.35
	flag_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pole_mat := StandardMaterial3D.new()
	pole_mat.albedo_color = Color(0.32, 0.22, 0.16)
	var banners: Array = []
	for i in 4:
		var a := float(i) / 4.0 * TAU + PI * 0.25
		var bp := Vector3(cos(a) * 9.5, 0, sin(a) * 9.5)
		var pole := MeshInstance3D.new()
		var cm := CylinderMesh.new()
		cm.top_radius = 0.09
		cm.bottom_radius = 0.12
		cm.height = 5.0
		cm.radial_segments = 6
		pole.mesh = cm
		pole.material_override = pole_mat
		pole.position = bp + Vector3(0, 2.5, 0)
		body.add_child(pole)
		var cloth := MeshInstance3D.new()
		var qm := QuadMesh.new()
		qm.size = Vector2(1.0, 1.8)
		cloth.mesh = qm
		cloth.material_override = flag_mat
		cloth.position = bp + Vector3(0.52, 4.0, 0)
		body.add_child(cloth)
		banners.append(cloth)
	# 名字
	var lb := Label3D.new()
	lb.name = "Name"
	if _font != null:
		lb.font = _font
	lb.font_size = 40
	lb.fixed_size = true          # 屏幕上字号恒定，远近都看得清又不挡画面
	lb.pixel_size = 0.0013
	lb.outline_size = 14
	lb.outline_modulate = Color(0, 0, 0, 0.55)
	lb.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	lb.position = Vector3(0, 26.0, 0)
	root.add_child(lb)
	var bra := Node3D.new()
	bra.name = "Branch"
	bra.position = Vector3(-7.0, 0, 7.0)
	bra.visible = false
	body.add_child(bra)
	return {"node": root, "base": pos, "banners": banners, "flag_mat": flag_mat, "label": lb, "owner": null, "ph": IslandGen.h2(r, 35, 3) * TAU, "br": "", "branch": bra, "guards": []}


## 我方分舵状态：[等级 0=无, 是否有弟子驻守]
func branch_of(r: int) -> Array:
	if runtime == null or runtime.world == null or not runtime.world.has_method("ensure"):
		return [0, false]
	var b: Dictionary = runtime.world.ensure()["br"].get(str(r), {})
	var g: bool = runtime.world.has_method("garrisoned") and runtime.world.garrisoned(r)
	return [0 if b.is_empty() else int(b["lvl"]), g]


func _sync_branch(r: int, it: Dictionary, bs: Array) -> void:
	var bra: Node3D = it["branch"]
	it["guards"] = []
	for c in bra.get_children():
		bra.remove_child(c)
		c.queue_free()
	var lvl: int = bs[0]
	bra.visible = lvl > 0
	if lvl <= 0:
		return
	var kind: String = BRANCH_KINDS[clampi(lvl - 1, 0, 2)]
	if GlbKit.has(kind):
		var hall := MeshInstance3D.new()
		hall.name = "BranchHall"
		hall.mesh = GlbKit.mesh(kind)
		hall.scale = Vector3.ONE * BRANCH_W[clampi(lvl - 1, 0, 2)]
		hall.rotation.y = atan2(7.0, -7.0)
		hall.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		bra.add_child(hall)
	# 本宗旗（青绿）
	var fm := StandardMaterial3D.new()
	fm.albedo_color = PLAYER_COL
	fm.emission_enabled = true
	fm.emission = PLAYER_COL
	fm.emission_energy_multiplier = 0.5
	fm.cull_mode = BaseMaterial3D.CULL_DISABLED
	var pole := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.1
	cm.bottom_radius = 0.14
	cm.height = 8.0
	cm.radial_segments = 6
	pole.mesh = cm
	var pm := StandardMaterial3D.new()
	pm.albedo_color = Color(0.32, 0.22, 0.16)
	pole.material_override = pm
	var fp := _flag_spot(lvl)
	pole.position = fp + Vector3(0, 4.0, 0)
	bra.add_child(pole)
	var cloth := MeshInstance3D.new()
	cloth.name = "BranchFlag"
	var qm := QuadMesh.new()
	qm.size = Vector2(1.4, 2.4)
	cloth.mesh = qm
	cloth.material_override = fm
	cloth.position = fp + Vector3(0.75, 6.6, 0)
	bra.add_child(cloth)
	_add_guards(r, it, bra, lvl, bool(bs[1]))


## v92：分舵殿的侧旁（与岛心等距，不会踩进岛中央的殿宇，也不会走出岛边）。
const BR_FWD := Vector3(0.70710678, 0, -0.70710678)    # 指向岛心
const BR_SIDE := Vector3(0.70710678, 0, 0.70710678)


static func _side_off(lvl: int) -> float:
	return BRANCH_W[clampi(lvl - 1, 0, 2)] * 0.62 + 1.4


static func _flag_spot(lvl: int) -> Vector3:
	return BR_SIDE * (_side_off(lvl) + 1.2) + BR_FWD * 3.6


## v92：值守弟子站在殿侧一列，面朝外；第一人沿这一列来回巡视；驻守弟子站在旗下。
func _add_guards(r: int, it: Dictionary, bra: Node3D, lvl: int, garrison: bool) -> void:
	if not DiscipleAnim.char_assets():
		return
	var fwd := BR_SIDE          # 面朝方向（背对殿）
	var side := BR_FWD          # 站成一列的方向
	var front: Vector3 = BR_SIDE * _side_off(lvl)
	var n := clampi(lvl, 1, 3)
	var list: Array = it["guards"]
	for i in n + (1 if garrison else 0):
		var stay := i >= n          # 驻守弟子：站在旗下
		var g := 1 if (i + r) % 3 == 1 else 0
		var ch: Node3D = DiscipleAnim.instantiate_character(g)
		ch.name = "Guard_%d" % i
		var ap := AnimationPlayer.new()
		ap.name = "AP"
		ch.add_child(ap)
		ap.add_animation_library("", DiscipleAnim._char_lib)
		ch.scale = Vector3.ONE * GUARD_SCALE
		CharDress.dress(ch, 3.17 + float(r) * 2.41 + float(i) * 0.77, g, (i + r) % 3)
		for gi in ch.find_children("*", "GeometryInstance3D", true, false):
			(gi as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var walk := i == 0 and n >= 2
		var a: Vector3 = front + side * (-2.6)
		var b: Vector3 = front + side * 2.6
		var pos: Vector3
		if stay:
			pos = _flag_spot(lvl) + BR_SIDE * 0.9 - BR_FWD * 0.8
		elif walk:
			pos = a
		else:
			pos = front + side * ((float(i) - float(n) * 0.5) * 2.2 + (0.0 if n == 1 else 0.6))
		ch.position = pos
		ch.rotation.y = atan2(fwd.x, fwd.z)
		bra.add_child(ch)
		var clip := "Walk_Loop" if walk else ("Idle_FoldArms_Loop" if stay or i % 2 == 0 else "Idle_Loop")
		if ap.has_animation(clip):
			ap.play(clip)
			ap.seek(float(i) * 0.53 + float(r) * 0.31, true)
		list.append({"node": ch, "ap": ap, "walk": walk, "a": a, "b": b, "t": float(r) * 0.37, "stay": stay})


## 测试用：州 r 上的值守弟子数
func guard_count(r: int) -> int:
	return (isles[r].get("guards", []) as Array).size() if isles.has(r) else 0


func _guards_step(it: Dictionary, dt: float, cam: Camera3D) -> void:
	var gs: Array = it.get("guards", [])
	if gs.is_empty():
		return
	var near := cam == null or cam.global_position.distance_to((it["node"] as Node3D).global_position) < GUARD_FAR
	for gd in gs:
		var ap: AnimationPlayer = gd["ap"]
		if near != ap.is_playing():
			if near: ap.play()
			else: ap.pause()
		if not near or not gd["walk"]:
			continue
		var a: Vector3 = gd["a"]
		var b: Vector3 = gd["b"]
		var span := a.distance_to(b) / GUARD_WALK
		gd["t"] = fmod(float(gd["t"]) + dt, span * 2.0)
		var u := float(gd["t"]) / span
		var back := u > 1.0
		var k := 2.0 - u if back else u
		var ch: Node3D = gd["node"]
		ch.position = a.lerp(b, k)
		var dir := (a - b) if back else (b - a)
		ch.rotation.y = atan2(dir.x, dir.z)


## 州 r 的占据者：势力序号 / "P" / -1
func owner_of(r: int) -> Variant:
	if runtime == null or runtime.world == null:
		return -1
	return runtime.world.W["regions"][r]["own"]


static func owner_col(defs: Dictionary, own: Variant) -> Color:
	if own is String and own == "P":
		return PLAYER_COL
	if (own is int or own is float) and int(own) >= 0 and int(own) < defs["FAC"].size():
		return Color(str(defs["FAC"][int(own)]["col"]))
	return NONE_COL


func sync() -> void:
	if runtime == null or runtime.world == null:
		return
	var defs: Dictionary = runtime.world.defs
	for r in isles:
		var it: Dictionary = isles[r]
		var own: Variant = owner_of(r)
		var bs := branch_of(r)
		var bkey := "%d|%s" % [bs[0], str(bs[1])]
		if typeof(it["owner"]) == typeof(own) and it["owner"] == own and it["br"] == bkey:
			continue
		if it["br"] != bkey:
			it["br"] = bkey
			_sync_branch(r, it, bs)
		it["owner"] = own
		var c := owner_col(defs, own)
		var fm: StandardMaterial3D = it["flag_mat"]
		fm.albedo_color = c
		fm.emission = c
		var who := "无主"
		if own is String and own == "P":
			who = "浮空仙门"
		elif (own is int or own is float) and int(own) >= 0:
			who = runtime.world.fname(own)
		var lb: Label3D = it["label"]
		lb.text = str(defs["REG"][r]["name"]) + " · " + who
		if int(bs[0]) > 0:
			lb.text += "\n分舵 %d 级%s" % [int(bs[0]), " · 弟子驻守" if bs[1] else ""]
		lb.modulate = c.lightened(0.35)


## 岛顶落脚点（世界坐标）；k 让多个人落在不同位置
func isle_top(r: int, k := 0) -> Vector3:
	if not isles.has(r):
		return Vector3.INF
	var n: Node3D = isles[r]["node"]
	var a := float(k) * 2.1
	return n.global_position + Vector3(cos(a) * 6.0, 2.0, sin(a) * 6.0 + 4.0)


## 势力 f 的落脚岛：首府（原驻地）若还在手里就用它，否则它占的第一座岛；没有则 -1
func isle_of_faction(f: int) -> int:
	if runtime == null or runtime.world == null:
		return -1
	var home := int(runtime.world.defs["FAC"][f]["home"])
	if isles.has(home) and _same(owner_of(home), f):
		return home
	for r in isles:
		if _same(owner_of(r), f):
			return r
	return -1


static func _same(a: Variant, f: int) -> bool:
	return (a is int or a is float) and int(a) == f


func _process(dt: float) -> void:
	_t += dt
	_sync_acc += dt
	if _sync_acc >= 1.0:
		_sync_acc = 0.0
		sync()
	var cam: Camera3D = get_viewport().get_camera_3d() if is_inside_tree() else null
	for r in isles:
		var it: Dictionary = isles[r]
		var n: Node3D = it["node"]
		n.position = (it["base"] as Vector3) + Vector3(0, sin(_t * 0.25 + float(it["ph"])) * 1.6, 0)
		for b in it["banners"]:
			(b as Node3D).rotation.y = sin(_t * 1.3 + float(it["ph"])) * 0.25
		_guards_step(it, dt, cam)
