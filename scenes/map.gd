extends Node3D
## 九州大地图（静态样机）：程序生成地形（一个网格）、地标合批、军队与旗帜用 MultiMesh。

signal region_selected(r: int)
var runtime: GameRuntime
var sky_look: SkyLook
var _world_overlay: Node3D
var _mission_nodes: Dictionary = {}
var _live_signature := ""
var _live_timer := 0.0
var _tap_start := Vector2.ZERO
const REGION_AT := [4,1,2,5,8,0,6,7,3]
const SIZE := 220.0
const N := 110
const CENTERS := [Vector2(0, 0), Vector2(-70, -60), Vector2(10, -80), Vector2(75, -55), Vector2(-85, 10),
	Vector2(80, 15), Vector2(-60, 75), Vector2(5, 85), Vector2(70, 78)]
const TINTS := [Color(0.95, 0.8, 0.4), Color(0.8, 0.3, 0.3), Color(0.9, 0.55, 0.25), Color(0.95, 0.85, 0.3),
	Color(0.55, 0.7, 0.4), Color(0.4, 0.6, 0.85), Color(0.5, 0.75, 0.55), Color(0.75, 0.5, 0.8), Color(0.6, 0.2, 0.25)]
## 任务9：首领模型高度（原 20，默认缩放下只有二十几像素；v23 放大并转向镜头）
const LEADER_SIZE := 30.0  # v62 巨像高度，名牌在头顶上方
const LEADERS := ["", "leader_dazhou", "leader_fenxiang", "leader_jinlian", "leader_sanxiu",
	"leader_tianjian", "leader_wanshou", "leader_xuannv", "leader_xuesha"]
const RIVER := [Vector2(-120, -25), Vector2(-55, -28), Vector2(-22, 12), Vector2(30, 6), Vector2(58, 40), Vector2(120, 52)]


func _ready() -> void:
	sky_look = SkyLook.create(self, "map", -20.0, 260.0)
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
	cam.min_d = 60.0
	cam.max_d = 600.0
	add_child(cam)
	var viewport_size:=get_viewport().get_visible_rect().size
	var aspect:float=viewport_size.x/maxf(1,viewport_size.y)
	cam.dist=clampf(maxf(115/(tan(deg_to_rad(25.0))*aspect),115/tan(deg_to_rad(25.0))),180,540)
	cam.far=1200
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


func _river_dist(p: Vector2) -> float:
	var best := INF
	for i in RIVER.size() - 1:
		var a: Vector2 = RIVER[i]
		var b: Vector2 = RIVER[i + 1]
		var t := clampf((p - a).dot(b - a) / (b - a).length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + (b - a) * t))
	return best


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


func height(x: float, z: float) -> float:
	var p := Vector2(x, z)
	var h := (_fbm(x * 0.018, z * 0.018) - 0.42) * 9.0 + 2.2
	var r := _region(p)
	var border := clampf(1.0 - (r.z - r.y) / 16.0, 0.0, 1.0)
	# 山脊沿边界断续起伏：低频噪声决定山段与缺口，高频噪声做峰谷
	var seg := smoothstep(0.32, 0.62, _fbm(x * 0.035 + 31.0, z * 0.035 - 17.0))
	var peaks := 3.0 + 14.0 * pow(_fbm(x * 0.09 + 7.0, z * 0.09), 1.6)
	var wide := clampf(1.0 - (r.z - r.y) / (12.0 + 10.0 * _noise(x * 0.05, z * 0.05)), 0.0, 1.0)
	h += wide * wide * peaks * (0.25 + 0.75 * seg) + border * 0.0
	h = minf(h, lerpf(-1.6, h, smoothstep(2.5, 7.0, _river_dist(p))))
	var e := maxf(absf(x), absf(z)) / (SIZE * 0.5)
	h -= smoothstep(0.82, 1.0, e) * 14.0
	return h


func _color(h: float, region: int, x: float, z: float) -> Color:
	if h <= 0.0:
		return Color(0.24, 0.5, 0.72).lerp(Color(0.12, 0.32, 0.56), clampf(-h / 2.0, 0.0, 1.0))
	var c := Color(0.86, 0.8, 0.58).lerp(Color(0.38, 0.62, 0.27), smoothstep(0.3, 1.2, h))
	c = c.lerp(Color(0.2, 0.44, 0.2), smoothstep(3.0, 7.0, h) * 0.6)
	c = c.lerp(Color(0.52, 0.48, 0.42), smoothstep(8.0, 12.0, h))
	c = c.lerp(Color(0.95, 0.95, 0.97), smoothstep(13.5, 16.0, h))
	var n := _noise(x * 0.15, z * 0.15) - 0.5
	c = c.lightened(n * 0.1) if n > 0.0 else c.darkened(-n * 0.1)
	return c.lerp(TINTS[region], 0.12)


## 共享顶点 + 索引：法线平滑、颜色渐变，消除台阶感；水面压平在 -0.3。
func _terrain() -> MeshInstance3D:
	var step := SIZE / N
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in N + 1:
		for i in N + 1:
			var x := -SIZE * 0.5 + i * step
			var z := -SIZE * 0.5 + j * step
			var h := height(x, z)
			st.set_color(_color(h, int(_region(Vector2(x, z)).x), x, z))
			st.add_vertex(Vector3(x, h if h > 0.0 else -0.3, z))
	for j in N:
		for i in N:
			var a := j * (N + 1) + i
			for k in [a, a + 1, a + N + 1, a + 1, a + N + 2, a + N + 1]:
				st.add_index(k)
	st.generate_normals()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 0.95
	st.set_material(mat)
	var mi := MeshInstance3D.new()
	mi.name = "Terrain"
	mi.mesh = st.commit()
	return mi


## v62：八方首领巨像（骨骼人物，势力配色，施法待机）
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
	while n < 70 and k < 600:
		k += 1
		var x := (_hash(k, 11) - 0.5) * SIZE * 0.85
		var z := (_hash(k, 23) - 0.5) * SIZE * 0.85
		var h := height(x, z)
		if h > 1.2 and h < 8.0:
			c.add("pine_tree", Prefab.place("pine_tree", 3.5 + _hash(k, 5) * 2.0, Vector3(x, h - 0.2, z), k * 33.0))
			n += 1
	return c.build("Landmarks")


const NAMES := ["浮空仙门", "大周皇朝", "焚香谷", "金莲寺", "散修盟", "天剑宗", "万兽山", "玄女宫", "血煞教"]
var _tags: Array = []
var _cam: Camera3D


## 云：一个 MultiMesh，1 次绘制，高空漂浮
func _clouds() -> void:
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.mesh = Prefab.get_mesh("fx_cloud_puff")
	mm.instance_count = 18
	for i in 18:
		var x := (_hash(i, 77) - 0.5) * SIZE * 0.9
		var z := (_hash(i, 91) - 0.5) * SIZE * 0.9
		var w := 16.0 + _hash(i, 3) * 14.0
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, i * 1.3), Vector3(x, 26.0 + _hash(i, 9) * 8.0, z)) * Prefab.fit("fx_cloud_puff", w, true))
	var mmi := MultiMeshInstance3D.new()
	mmi.name = "Clouds"
	mmi.multimesh = mm
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mmi)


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
		_world_overlay.add_child(marker)
		_mission_nodes[int(m["id"])]=marker
	_world_overlay.set_meta("mission_count",w.W["missions"].size())
	_world_overlay.set_meta("war_count",w.W["wars"].size())
	for tag in _tags:
		var r:int=tag[2]
		var region:Dictionary=w.W["regions"][r]
		tag[0].text=w.defs["REG"][r]["name"]+" · "+("无主" if w.same(region["own"],-1) else w.fname(region["own"]))+(" ⚔" if region["war"] else "")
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
	refresh_state()
func _process(delta:float)->void:
	if _cam==null:_cam=get_viewport().get_camera_3d()
	if _cam==null:return
	_live_timer+=delta
	if _live_timer>=0.5:_live_timer=0;refresh_state()
	for tag in _tags:
		var l:Label=tag[0]
		var p:Vector3=tag[1]
		l.visible=not _cam.is_position_behind(p)
		if l.visible:
			var viewport_size:=get_viewport().get_visible_rect().size
			l.position=_cam.unproject_position(p)-l.size*0.5
			l.position.x=clampf(l.position.x,8,maxf(8,viewport_size.x-l.size.x-8))
			l.position.y=clampf(l.position.y,125,maxf(125,viewport_size.y-l.size.y-68))
	if runtime!=null:
		for m in runtime.world.W["missions"]:
			if not _mission_nodes.has(int(m["id"])):continue
			var to:Vector2=CENTERS[REGION_AT.find(int(m["r"]))]
			var t:float=m["p"] if m["ph"]=="go" else (1.0 if m["ph"]=="stay" else 1.0-m["p"])
			var p:=CENTERS[0].lerp(to,t*t*(3-2*t))
			_mission_nodes[int(m["id"])].position=Vector3(p.x,_gy(p.x,p.y)+8+sin(t*PI)*14,p.y)
func _unhandled_input(event:InputEvent)->void:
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
