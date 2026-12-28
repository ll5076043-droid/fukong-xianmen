extends Node3D
## 九州大地图：v85 起地形用真实地理（Geo：ETOPO 高程 + 水流汇集算出的河道），九州按《禹贡》方位落位；
## 地标合批、军队与旗帜用 MultiMesh。

signal region_selected(r: int)
var runtime: GameRuntime
var sky_look: SkyLook
var _world_overlay: Node3D
var _mission_nodes: Dictionary = {}
var _live_signature := ""
var _live_timer := 0.0
var _tap_start := Vector2.ZERO
const REGION_AT := [4,1,2,5,8,0,6,7,3]
const SIZE := 650.0          # v85：覆盖 2600 km（豫州为中心），原来 220
const N := 400
const S := SIZE / (2.0 * Geo.HALF)    # 每公里多少地图单位
const VZ := 0.0065                    # 高程（米）到地图高度的倍数（青藏高原约 29）
## 各槽位（REGION_AT 顺序）的地图坐标，由九州真实方位换算
static var CENTERS: Array = _centers()


static func _centers() -> Array:
	var out: Array = []
	for i in REGION_AT.size():
		out.append(Geo.zhou_km(REGION_AT[i]) * S)
	return out
const TINTS := [Color(0.95, 0.8, 0.4), Color(0.8, 0.3, 0.3), Color(0.9, 0.55, 0.25), Color(0.95, 0.85, 0.3),
	Color(0.55, 0.7, 0.4), Color(0.4, 0.6, 0.85), Color(0.5, 0.75, 0.55), Color(0.75, 0.5, 0.8), Color(0.6, 0.2, 0.25)]
## 任务9：首领模型高度（原 20，默认缩放下只有二十几像素；v23 放大并转向镜头）
const LEADER_SIZE := 30.0  # v62 巨像高度，名牌在头顶上方
const LEADERS := ["", "leader_dazhou", "leader_fenxiang", "leader_jinlian", "leader_sanxiu",
	"leader_tianjian", "leader_wanshou", "leader_xuannv", "leader_xuesha"]


func _ready() -> void:
	sky_look = SkyLook.create(self, "map", -20.0, 700.0)
	add_child(_terrain())
	add_child(_landmarks())
	_leaders()
	_armies()
	_clouds()
	_labels()
	var cam := Orbit.new()
	cam.pan_mode = true
	cam.pitch = -58.0
	cam.yaw = 0.0
	cam.dist = 170.0
	cam.min_d = 40.0   # v89：可拉近压低成第三人称看山川
	cam.pitch_max = -24.0   # 再平就看到地图外沿
	cam.max_d = 1100.0
	cam.tilt = true
	cam.auto_pitch = true
	cam.pitch_near = -28.0
	cam.pitch_far = -68.0
	cam.pitch_curve = 0.2
	cam.ground_of = func(x: float, z: float) -> float: return _gy(x, z)
	add_child(cam)
	# v85：镜头对准九州（豫州偏西，把梁州也框进来）
	cam.target = Vector3(-40.0, 0.0, 10.0)
	cam.bound = SIZE * 0.45
	var viewport_size:=get_viewport().get_visible_rect().size
	var aspect:float=viewport_size.x/maxf(1,viewport_size.y)
	cam.dist=clampf(maxf(150/(tan(deg_to_rad(25.0))*aspect),150/tan(deg_to_rad(25.0))),240,560)
	cam.far=2400
	cam.pitch=-28.0+(-68.0+28.0)*pow(clampf((cam.dist-cam.min_d)/(cam.max_d-cam.min_d),0.0,1.0),0.2)
	cam.apply()


func _hash(ix: int, iz: int) -> float:
	var h := ix * 374761393 + iz * 668265263
	h = (h ^ (h >> 13)) * 1274126177
	h = h ^ (h >> 16)
	return float(h & 0xffff) / 65535.0


func _noise(x: float, z: float) -> float:
	var ix := floori(x)
	var iz := floori(z)
	var fx := x - ix
	var fz := z - iz
	fx = fx * fx * (3.0 - 2.0 * fx)
	fz = fz * fz * (3.0 - 2.0 * fz)
	var a := lerpf(_hash(ix, iz), _hash(ix + 1, iz), fx)
	var b := lerpf(_hash(ix, iz + 1), _hash(ix + 1, iz + 1), fx)
	return lerpf(a, b, fz)


func _fbm(x: float, z: float) -> float:
	var v := 0.0
	var amp := 0.5
	for o in 4:
		v += _noise(x, z) * amp
		x *= 2.03
		z *= 2.03
		amp *= 0.5
	return v / 0.9375


func _region(p: Vector2) -> Vector3:
	var d1 := INF
	var d2 := INF
	var idx := 0
	for i in CENTERS.size():
		var d := p.distance_to(CENTERS[i])
		if d < d1:
			d2 = d1
			d1 = d
			idx = i
		elif d < d2:
			d2 = d
	return Vector3(idx, d1, d2)


func _km(x: float, z: float) -> Vector2:
	return Vector2(x, z) / S


## 地图高度：真实高程按 VZ 压缩；大河下切一点，海面以下压到 -0.3 由水面颜色表现
func height(x: float, z: float) -> float:
	var k := _km(x, z)
	var hm := Geo.height_m(k.x, k.y)
	if hm <= 0.0:
		return hm * 0.002 - 0.05
	var h := 0.25 + hm * VZ
	h -= Geo.river(k.x, k.y) * minf(1.2, h * 0.5)
	return h


## 顶点色乘在真实地表贴图上：九州范围内按州淡淡着色，州界一道暗线（离州中心太远的边地不染）
func _color(x: float, z: float, hm: float, slope: float) -> Color:
	var c := Color(1, 1, 1)
	if hm > 0.0:
		var r := _region(Vector2(x, z))
		var inside := 1.0 - smoothstep(55.0, 95.0, r.y)
		var edge := smoothstep(0.0, 3.0, r.z - r.y)
		var t: Color = TINTS[int(r.x)]
		c = c.lerp(Color(t.r * 1.6, t.g * 1.6, t.b * 1.6), 0.14 * inside * edge)
		c = c.darkened(0.22 * inside * (1.0 - edge))
	return c


## 共享顶点 + 索引：法线平滑、颜色渐变。
func _terrain() -> MeshInstance3D:
	var step := SIZE / N
	var hs := PackedFloat32Array()
	var hms := PackedFloat32Array()
	hs.resize((N + 1) * (N + 1))
	hms.resize((N + 1) * (N + 1))
	for j in N + 1:
		for i in N + 1:
			var x := -SIZE * 0.5 + i * step
			var z := -SIZE * 0.5 + j * step
			var k := _km(x, z)
			hms[j * (N + 1) + i] = Geo.height_m(k.x, k.y)
			hs[j * (N + 1) + i] = height(x, z)
	var verts := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(hs.size())
	cols.resize(hs.size())
	for j in N + 1:
		for i in N + 1:
			var x := -SIZE * 0.5 + i * step
			var z := -SIZE * 0.5 + j * step
			var o := j * (N + 1) + i
			var hl := hs[j * (N + 1) + maxi(0, i - 1)]
			var hr := hs[j * (N + 1) + mini(N, i + 1)]
			var hu := hs[maxi(0, j - 1) * (N + 1) + i]
			var hd := hs[mini(N, j + 1) * (N + 1) + i]
			var slope := 1.0 - Vector3(hl - hr, 2.0 * step, hu - hd).normalized().y
			verts[o] = Vector3(x, maxf(hs[o], -0.3), z)
			cols[o] = _color(x, z, hms[o], slope * 4.0)
	var idx := PackedInt32Array()
	for j in N:
		for i in N:
			var a := j * (N + 1) + i
			idx.append_array([a, a + 1, a + N + 1, a + 1, a + N + 2, a + N + 1])
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for o in verts.size():
		st.set_color(cols[o])
		var kk := _km(verts[o].x, verts[o].z)
		st.set_uv(Geo.uv(kk.x, kk.y))
		st.add_vertex(verts[o])
	for k in idx:
		st.add_index(k)
	st.generate_normals()
	st.generate_tangents()
	st.set_material(Geo.land_material(0.6))
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = st.commit()
	return mi


## v62：八方首领巨像（骨架人物，势力配色，施法待机）
var leaders: MapLeaders
func _leaders() -> void:
	leaders = MapLeaders.new()
	leaders.name = "Leaders"
	leaders.map = self
	add_child(leaders)
	for f in range(CENTERS.size() - 1):
		leaders.build(f, TINTS[f + 1])
	_sync_leaders()


func _sync_leaders() -> void:
	if leaders == null or runtime == null:
		return
	var w := runtime.world
	var fac: Array = w.W.get("fac", [])
	var regions: Array = w.W.get("regions", [])
	for f in range(CENTERS.size() - 1):
		var pos := Vector3.INF
		var alive := f < fac.size() and bool((fac[f] as Dictionary).get("alive", false))
		if alive:
			# 首府：据有的第一块领地（按领地序号），首领站在城旁
			for r in regions.size():
				var own: Variant = (regions[r] as Dictionary)["own"]
				if (own is int or own is float) and int(own) == f and not w.is_player(own):
					var ci := REGION_AT.find(r)
					if ci > 0:
						var c: Vector2 = CENTERS[ci]
						pos = Vector3(c.x, _gy(c.x, c.y), c.y)
						break
		leaders.place(f, pos)


func _gy(x: float, z: float) -> float:
	return maxf(height(x, z), 0.0)


func _landmarks() -> MeshInstance3D:
	var c := Composer.new()
	var isl := Prefab.place("floating_island", 20.0, Vector3(0, 14, 0), 0.0, true)
	c.add("floating_island", isl)
	var top := (isl * Prefab.get_mesh("floating_island").get_aabb().end).y
	c.add("hall_main", Prefab.place("hall_main", 5.0, Vector3(0, top - 1.2, 0)))
	for i in range(1, CENTERS.size()):
		var p: Vector2 = CENTERS[i]
		var city := "pagoda" if i % 2 else "hall_small"
		c.add(city, Prefab.place(city, 10.0, Vector3(p.x + 12, _gy(p.x + 12, p.y - 5), p.y - 5), i * 40.0))
	var n := 0
	var k := 0
	# v89：地图上的树改用大地远景林的树（旧 pine_tree 方块模型从侧面看是黑块），一个 MultiMesh
	var tm: Mesh = Mainland.pine_mesh(1, 2)   # v93：实景迎客松，三株一丛
	var th := maxf(0.1, tm.get_aabb().size.y)
	var xs: Array = []
	while n < 100 and k < 3000:
		k += 1
		var x := (_hash(k, 11) - 0.5) * SIZE * 0.7
		var z := (_hash(k, 23) - 0.5) * SIZE * 0.7
		var h := height(x, z)
		var kk := _km(x, z)
		if h > 2.0 and h < 14.0 and Geo.moisture(kk.x, kk.y) > 0.35:
			for j in 3:
				var ox := x + (0.0 if j == 0 else (_hash(k, 31 + j) - 0.5) * 9.0)
				var oz := z + (0.0 if j == 0 else (_hash(k, 41 + j) - 0.5) * 9.0)
				var sc := (3.0 + _hash(k, 5 + j) * 2.0) * (1.0 if j == 0 else 0.75)
				xs.append(Transform3D(Basis(Vector3.UP, k * 0.58 + j * 2.1).scaled(Vector3.ONE * sc / th), Vector3(ox, height(ox, oz) - 0.2, oz)))
			n += 1
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = tm
	mm.instance_count = xs.size()
	for i in xs.size():
		mm.set_instance_transform(i, xs[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "MapTrees"
	mmi.multimesh = mm
	add_child(mmi)
	return c.build("Landmarks")


const NAMES := ["浮空仙门", "大周皇朝", "焚香谷", "金莲寺", "散修盟", "天剑宗", "万兽山", "玄女宫", "血煞教"]
var _tags: Array = []
var _cam: Camera3D


## 云：一个 MultiMesh，1 次绘制，高空漂浮
func _clouds() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Prefab.get_mesh("fx_cloud_puff")
	mm.instance_count = 40
	for i in 40:
		var x := (_hash(i, 77) - 0.5) * SIZE * 0.9
		var z := (_hash(i, 91) - 0.5) * SIZE * 0.9
		var w := 26.0 + _hash(i, 3) * 24.0
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.3), Vector3(x, 40.0 + _hash(i, 9) * 10.0, z)) * Prefab.fit("fx_cloud_puff", w, true))
	add_child(_mist_ring())
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Clouds"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


## 地图四周一圈渐浓的云雾（内缘透明，外缘不透明，伸到地图外），遮住方形的边
func _mist_ring() -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var c := Color(0.80, 0.84, 0.90)
	var r0 := SIZE * 0.40
	var r1 := SIZE * 0.5
	var r2 := SIZE * 1.6
	var lay := [[r0, 0.0, 9.0], [r1, 0.92, 12.0], [r2, 1.0, 16.0]]
	const SEG := 64
	for l in 2:
		for i in SEG:
			var a0 := float(i) / SEG * TAU
			var a1 := float(i + 1) / SEG * TAU
			var pts: Array = []
			for q in [[l, a0], [l, a1], [l + 1, a1], [l + 1, a0]]:
				var L: Array = lay[q[0]]
				var a: float = q[1]
				# 方形外缘：按方向把半径拉到方框上
				var k := 1.0 / maxf(absf(cos(a)), absf(sin(a)))
				pts.append([Vector3(cos(a) * float(L[0]) * k, float(L[2]), sin(a) * float(L[0]) * k), float(L[1])])
			for t in [0, 1, 2, 0, 2, 3]:
				st.set_color(Color(c.r, c.g, c.b, pts[t][1]))
				st.set_normal(Vector3.UP)
				st.add_vertex(pts[t][0])
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.vertex_color_use_as_albedo = true
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	st.set_material(m)
	var mi := MeshInstance3D.new()
	mi.name = "MistRing"
	mi.mesh = st.commit()
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 势力名：画在 2D 层，不占 3D draw call，每帧按镜头投影
func _armies() -> void:
	refresh_state()
func refresh_state() -> void:
	if runtime==null:return
	var w:=runtime.world
	var signature:=JSON.stringify([w.W["regions"].map(func(r):return [r["own"],r["war"],int(r["pros"])]),w.ensure()["br"],w.W["wars"].map(func(war):return [war["a"],war["b"]]),w.W["missions"].map(func(m):return [m["id"],m["k"]])])
	_sync_leaders()
	if signature==_live_signature:return
	_live_signature=signature
	if _world_overlay!=null:
		remove_child(_world_overlay)
		_world_overlay.queue_free()
	_world_overlay=Node3D.new()
	_world_overlay.name="LiveWorld"
	add_child(_world_overlay)
	_mission_nodes.clear()
	for i in CENTERS.size():
		var r:int=REGION_AT[i]
		var region:Dictionary=w.W["regions"][r]
		var owner:Variant=region["own"]
		var p:Vector2=CENTERS[i]
		var mesh:=BoxMesh.new()
		mesh.size=Vector3(5,7 if region["war"] else 4,0.6)
		var material:=StandardMaterial3D.new()
		material.albedo_color=Color("d8c58b") if w.is_player(owner) else (Color("6c7374") if w.same(owner,-1) else TINTS[int(owner)+1])
		mesh.material=material
		var flag:=MeshInstance3D.new()
		flag.name="Region_"+str(r)
		flag.mesh=mesh
		flag.position=Vector3(p.x,_gy(p.x,p.y)+9,p.y)
		flag.set_meta("owner",owner)
		_world_overlay.add_child(flag)
		if w.ensure()["br"].has(str(r)):
			var composer:=Composer.new()
			composer.add("hall_small",Prefab.place("hall_small",8,flag.position+Vector3(7,-5,0),0,true))
			_world_overlay.add_child(composer.build("Branch_"+str(r)))
	for m in w.W["missions"]:
		_route(m)
		var marker:=MeshInstance3D.new()
		marker.name="Mission_"+str(int(m["id"]))
		var sphere:=SphereMesh.new()
		sphere.radius=1.6;sphere.height=3.2
		var material:=StandardMaterial3D.new()
		material.albedo_color=Color("83e8ce")
		material.emission_enabled=true
		material.emission=Color("3f9b9b")
		sphere.material=material
		marker.mesh=sphere
		var ml:=Label3D.new()
		ml.name="Tag"
		ml.text=str(m["dn"])+" · "+str(w.defs["MKIND"].get(m["k"],{"n":"支援"})["n"])+" · "+w.dest_name(m)
		ml.font=load("res://fonts/wenkai.ttf") as Font
		ml.font_size=22
		ml.fixed_size=true
		ml.pixel_size=0.0006
		ml.outline_size=8
		ml.modulate=Color("c8fff0")
		ml.billboard=BaseMaterial3D.BILLBOARD_ENABLED
		ml.no_depth_test=true
		ml.position=Vector3(0,4.5,0)
		marker.add_child(ml)
		_world_overlay.add_child(marker)
		_mission_nodes[int(m["id"])]=marker
	_world_overlay.set_meta("mission_count",w.W["missions"].size())
	_world_overlay.set_meta("war_count",w.W["wars"].size())
	for tag in _tags:
		var r:int=tag[2]
		var region:Dictionary=w.W["regions"][r]
		tag[0].text=w.defs["REG"][r]["name"]+" · "+("无主" if w.same(region["own"],-1) else w.fname(region["own"]))+(" ⚔" if region["war"] else "")
## v91：任务目的地（名山历练飞往山上，其余飞往州中心）
func mission_target(m:Dictionary)->Vector2:
	var mt:Array=WorldMissions.MOUNTS[int(m["mt"])] if int(m.get("mt",-1))>=0 and int(m.get("mt",-1))<WorldMissions.MOUNTS.size() else []
	if not mt.is_empty():
		return Geo.lonlat_to_km(Vector2(float(mt[2]),float(mt[3])))*S
	return CENTERS[REGION_AT.find(int(m["r"]))]


## v91：飞行路线：从本宗到目的地的弧线，一串发光小点（MultiMesh 一次绘制）
func _route(m:Dictionary)->void:
	var a:Vector2=CENTERS[0]
	var b:Vector2=mission_target(m)
	var n:=28
	var mm:=MultiMesh.new()
	mm.transform_format=MultiMesh.TRANSFORM_3D
	var sp:=SphereMesh.new()
	sp.radius=0.9;sp.height=1.8;sp.radial_segments=6;sp.rings=3
	var mat:=StandardMaterial3D.new()
	mat.shading_mode=BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color=Color(0.62,1.0,0.9,0.9) if int(m.get("mt",-1))>=0 else Color(0.85,0.95,1.0,0.55)
	mat.transparency=BaseMaterial3D.TRANSPARENCY_ALPHA
	sp.material=mat
	mm.mesh=sp
	mm.instance_count=n
	for i in n:
		var t:=(float(i)+0.5)/float(n)
		var p:Vector2=a.lerp(b,t)
		mm.set_instance_transform(i,Transform3D(Basis(),Vector3(p.x,_gy(p.x,p.y)+8+sin(t*PI)*14,p.y)))
	var mi:=MultiMeshInstance3D.new()
	mi.name="Route_"+str(int(m["id"]))
	mi.multimesh=mm
	mi.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_world_overlay.add_child(mi)


func _labels() -> void:
	var layer:=CanvasLayer.new()
	layer.layer=-1
	add_child(layer)
	var font:=load("res://fonts/wenkai.ttf") as FontFile
	for i in CENTERS.size():
		var l:=Label.new()
		l.add_theme_font_override("font",font)
		l.add_theme_font_size_override("font_size",24)
		l.add_theme_color_override("font_color",Color("fff4d5"))
		l.add_theme_color_override("font_outline_color",Color("253c43"))
		l.add_theme_constant_override("outline_size",7)
		l.mouse_filter=Control.MOUSE_FILTER_IGNORE
		layer.add_child(l)
		var p:Vector2=CENTERS[i]
		_tags.append([l,Vector3(p.x,_gy(p.x,p.y)+LEADER_SIZE+3,p.y),REGION_AT[i]])
	_live_signature=""
	_geo_labels(layer,font)
	refresh_state()


## v86：山川地名（经纬度落位），山名暖色、水名淡蓝
const GEO_NAMES := [["黄河", 110.6, 38.6, 1], ["长江", 116.4, 29.95, 1], ["泰山", 117.1, 36.25, 0], ["华山", 110.08, 34.48, 0],
	["中岳", 113.03, 34.45, 0], ["衡山", 112.65, 27.25, 0], ["恒山", 113.7, 39.67, 0], ["秦岭", 107.6, 33.75, 0],
	["太行山", 113.4, 37.2, 0], ["青藏高原", 100.9, 32.2, 0], ["四川盆地", 106.4, 29.4, 0], ["黄土高原", 107.3, 37.3, 0],
	["渤海", 120.1, 38.9, 1], ["黄海", 123.0, 35.2, 1], ["东海", 124.2, 29.6, 1], ["洞庭湖", 112.9, 29.25, 1], ["彭泽", 116.25, 29.05, 1],
	["峨眉山", 103.33, 29.52, 0], ["黄山", 118.17, 30.13, 0], ["劳山", 120.6, 36.15, 0], ["云台山", 119.3, 34.65, 0]]
var _geo_tags: Array = []
const RAIL_W := 104.0   # 右侧侧栏按钮占的宽度（逻辑像素）


func _geo_labels(layer: CanvasLayer, font: Font) -> void:
	for g in GEO_NAMES:
		var l := Label.new()
		l.text = str(g[0])
		l.add_theme_font_override("font", font)
		l.add_theme_font_size_override("font_size", 17)
		l.add_theme_color_override("font_color", Color("d8f0ff") if int(g[3]) == 1 else Color("f6e6c2"))
		l.add_theme_color_override("font_outline_color", Color("1f3448") if int(g[3]) == 1 else Color("3d3020"))
		l.add_theme_constant_override("outline_size", 5)
		l.mouse_filter = Control.MOUSE_FILTER_IGNORE
		layer.add_child(l)
		var k := Geo.lonlat_to_km(Vector2(float(g[1]), float(g[2]))) * S
		_geo_tags.append([l, Vector3(k.x, _gy(k.x, k.y) + 3.0, k.y)])


func _process(delta:float)->void:
	if _cam==null:_cam=get_viewport().get_camera_3d()
	if _cam==null:return
	_live_timer+=delta
	# v89：镜头压低到云层下时藏起云团（从下面看是黑块）
	var cl:=get_node_or_null("Clouds") as Node3D
	if cl!=null:cl.visible=_cam.global_position.y>75.0
	if _live_timer>=0.5:_live_timer=0;refresh_state()
	for tag in _tags:
		var l:Label=tag[0]
		var p:Vector3=tag[1]
		l.visible=not _cam.is_position_behind(p)
		if l.visible:
			var viewport_size:=get_viewport().get_visible_rect().size
			l.position=_cam.unproject_position(p)-l.size*0.5
			# v116：右侧留出侧栏按钮的宽度，州名不再被侧栏压住半截（宗主 2026-12-28）
			l.position.x=clampf(l.position.x,8,maxf(8,viewport_size.x-l.size.x-RAIL_W))
			l.position.y=clampf(l.position.y,125,maxf(125,viewport_size.y-l.size.y-68))
	var vs:=get_viewport().get_visible_rect().size
	for gt in _geo_tags:
		var gl:Label=gt[0]
		var gp:Vector3=gt[1]
		gl.visible=not _cam.is_position_behind(gp)
		if gl.visible:
			gl.position=_cam.unproject_position(gp)-gl.size*0.5
			gl.visible=gl.position.y>110 and gl.position.y<vs.y-60 and gl.position.x+gl.size.x<vs.x-RAIL_W
	if runtime!=null:
		for m in runtime.world.W["missions"]:
			if not _mission_nodes.has(int(m["id"])):continue
			var to:Vector2=mission_target(m)
			var t:float=m["p"] if m["ph"]=="go" else (1.0 if m["ph"]=="stay" else 1.0-m["p"])
			var p:Vector2=(CENTERS[0] as Vector2).lerp(to,t*t*(3-2*t))
			_mission_nodes[int(m["id"])].position=Vector3(p.x,_gy(p.x,p.y)+8+sin(t*PI)*14,p.y)
func _unhandled_input(event:InputEvent)->void:
	# v116：开启「触摸模拟鼠标」后，同一下触摸会再来一条模拟鼠标事件（device = -1）；场景输入只认真实触摸，避免点两次
	if event is InputEventMouse and event.device==InputEvent.DEVICE_ID_EMULATION:return
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:_tap_start=event.position
		elif _tap_start.distance_to(event.position)<12:_pick_region(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:_tap_start=event.position
		elif _tap_start.distance_to(event.position)<12:_pick_region(event.position)
func _pick_region(pos:Vector2)->void:
	if _cam==null:return
	for tag in _tags:
		if tag[0].visible and tag[0].get_global_rect().has_point(pos):
			region_selected.emit(tag[2])
			return
	var nearest:=-1
	var distance:=65.0
	for tag in _tags:
		if _cam.is_position_behind(tag[1]):continue
		var d:=_cam.unproject_position(tag[1]).distance_to(pos)
		if d<distance:distance=d;nearest=tag[2]
	if nearest>=0:region_selected.emit(nearest)
