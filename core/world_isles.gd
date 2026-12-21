class_name WorldIsles
extends Node3D
## v76：九州同处一片云海。除豫州（本宗）外的八州各是一座远处的浮空大岛，方位按九州地图摆放；
## 岛上是该州原主势力风格的殿宇、树木，插着「现在占据者」的旗帜（被攻下就换旗），岛上方写着「州名 · 势力」。
## 只是画面：九州规则不变。人物往来见 IsleTraffic。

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
var isles: Dictionary = {}    # 州序号 -> {node, base, banners, flag_mat, label, owner}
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
		tr.mesh = Mainland.far_tree_mesh()
		tr.scale = Vector3.ONE * (0.55 + 0.1 * float(i % 3))
		tr.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		var a := float(i) / 7.0 * TAU + 0.4
		tr.position = Vector3(cos(a) * 12.0, 0, sin(a) * 12.0)
		tr.rotation.y = a
		body.add_child(tr)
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
	return {"node": root, "base": pos, "banners": banners, "flag_mat": flag_mat, "label": lb, "owner": null, "ph": IslandGen.h2(r, 35, 3) * TAU}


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
		if typeof(it["owner"]) == typeof(own) and it["owner"] == own:
			continue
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
	for r in isles:
		var it: Dictionary = isles[r]
		var n: Node3D = it["node"]
		n.position = (it["base"] as Vector3) + Vector3(0, sin(_t * 0.25 + float(it["ph"])) * 1.6, 0)
		for b in it["banners"]:
			(b as Node3D).rotation.y = sin(_t * 1.3 + float(it["ph"])) * 0.25
