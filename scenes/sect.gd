extends Node3D
## Runtime-backed sect render. Decorative terrain is separate from save-driven entities.
signal building_selected(id: int)
signal orb_selected(id: int)
var _orb_points: Dictionary = {}
var runtime: GameRuntime
var _tris := PackedVector3Array()
var _live: Node3D
var _signature := ""
var _timer := 0.0
var _press := Vector2.ZERO
var _points: Dictionary = {}
var sky_look: SkyLook
var scenery: SectScenery
var _isl_tiles: Dictionary = {}
const SEA_Y := -42.0
const RISE_TIME := 2.6
var rising := -1
var rise_t := 0.0
var _prev_owned: Array = []
var fx: SectFx
var raid: BeastRaid
signal raid_resolved(text: String, good: bool)
const MODELS := {"hall":"hall_main","field":"spirit_field","wood":"willow_tree","mine":"spirit_stone","dorm":"hall_small","tree":"pine_tree","lamp":"stone_lantern","array":"sword_platform","train":"sword_platform","pond":"lotus","alchemy":"alchemy_furnace","forge":"alchemy_furnace","library":"library_pavilion","shield":"gate_paifang","pillar":"spirit_stone","gate":"gate_paifang","market":"hall_small","beast":"beast_qilin","mystic":"cave_mansion","tele":"sword_platform","resonance":"incense_burner","corridor":"hall_small","crystal":"spirit_stone","shanmen":"gate_paifang","bell":"bell_tower","lingguan":"library_pavilion","arena":"sword_platform","merit":"hall_small","chuangong":"library_pavilion","law":"hall_small","ancestor":"pagoda","cave":"cave_mansion"}
func _ready() -> void:
	sky_look=SkyLook.create(self,"sect",SEA_Y,110.0)
	scenery=SectScenery.new()
	scenery.name="Scenery"
	add_child(scenery)
	fx=SectFx.new()
	fx.name="Fx"
	fx.runtime=runtime
	add_child(fx)
	raid=BeastRaid.new()
	raid.name="Raid"
	raid.runtime=runtime
	raid.ground_of=ground
	add_child(raid)
	raid.resolved.connect(func(t,g): raid_resolved.emit(t,g))
	refresh_state()
	var cam:=Orbit.new()
	cam.target=Vector3(0,ground(0,0)+1,2)
	cam.dist=60
	cam.max_d=240
	cam.pan_mode=true
	cam.min_d=15
	var cd:=OS.get_environment("FUKONG_CAMDIST")
	if cd!="":cam.dist=float(cd)
	add_child(cam)
func state_signature() -> String:
	if runtime==null:return ""
	var s:=runtime.state
	var ds:=[]
	for d in s["disciples"]:ds.append([d["seed"],d["realm"],d.get("away",false),d["rank"],d.get("peak",-1),d.get("isl",0)])
	return JSON.stringify([s["buildings"],s["owned"],ds,runtime.sim.orb_payloads.map(func(o):return o["uid"])])
func refresh_state() -> void:
	if runtime==null:return
	var signature:=state_signature()
	if signature==_signature:return
	_signature=signature
	if _live!=null:
		remove_child(_live)
		_live.queue_free()
	_live=Node3D.new()
	_live.name="LiveSect"
	add_child(_live)
	_tris.clear()
	_points.clear()
	var composer:=Composer.new()
	var data:=SectSim.load_data()
	var owned_now:Array=runtime.state["owned"].duplicate()
	if not _prev_owned.is_empty() and rising<0:
		var added:=[]
		for i in owned_now.size():
			if owned_now[i] and not _prev_owned[i]:added.append(i)
		if added.size()==1:
			rising=int(added[0]);rise_t=0.0
	_prev_owned=owned_now
	_build_islands(data)
	for b in runtime.state["buildings"]:
		var model:String=MODELS.get(b["type"],"hall_small")
		var def:Dictionary=runtime.sim.B[b["type"]]
		var x:float=b["x"]+(def["s"]-1)*0.5
		var z:float=b["z"]+(def["s"]-1)*0.5
		x*=2;z*=2
		var pos:=Vector3(x,ground(x,z),z)
		var size: float = float(def["s"])*1.9*(1+0.08*(b["lvl"]-1))
		var entity:=MeshInstance3D.new()
		entity.name="BuildingMesh_"+str(int(b["id"]))
		entity.mesh=Prefab.get_mesh(model)
		entity.transform=Prefab.place(model,size,pos,float(b["rot"])*90,true)
		_live.add_child(entity)
		_points[int(b["id"])]=pos+Vector3.UP*2
		var marker:=Node3D.new()
		marker.name="Building_"+str(int(b["id"]))
		marker.position=pos
		marker.set_meta("building",b.duplicate())
		_live.add_child(marker)
	_orb_points.clear()
	for orb in runtime.sim.orb_payloads:
		var tile:Vector2i=orb["tile"]
		var pos:=Vector3(tile.x*2,ground(tile.x*2,tile.y*2)+2.5,tile.y*2)
		_orb_points[int(orb["uid"])]=pos
		var mesh:=SphereMesh.new()
		mesh.radius=0.45;mesh.height=0.9
		var material:=StandardMaterial3D.new()
		material.albedo_color=Color("92eddf");material.emission_enabled=true;material.emission=Color("69c7c2")
		mesh.material=material
		var entity:=MeshInstance3D.new()
		entity.name="Orb_"+str(int(orb["uid"]))
		entity.mesh=mesh;entity.position=pos
		_live.add_child(entity)
	var count:=0
	for d in runtime.state["disciples"]:
		if d.get("away",false):continue
		var island:int=int(d.get("isl",0))
		if island<0 or island>=data["islands"].size() or not runtime.state["owned"][island]:island=0
		# v26：弟子站在本岛真实地块上（岛形改为按地块生成后，原来的固定偏移可能落到岛外）
		var tl: Array = _isl_tiles.get(island, [])
		var tt: Vector2i = tl[int(absf(d["seed"]) * 7919.0) % tl.size()] if not tl.is_empty() else Vector2i(0, 0)
		var x:float=tt.x*2+sin(d["seed"]*17)*0.6
		var z:float=tt.y*2+cos(d["seed"]*13)*0.6
		var model:String="disciple_true" if d["rank"]>=3 else ("disciple_inner" if d["rank"]>=2 else "disciple_outer")
		composer.add(model,Prefab.place(model,1.5,Vector3(x,ground(x,z),z),d["seed"]*180))
		count+=1
	_live.set_meta("disciple_count",count)
	_live.set_meta("building_count",runtime.state["buildings"].size())
	_live.add_child(composer.build("Entities"))
func _process(delta:float)->void:
	_timer+=delta
	_rise_tick(delta)
	var wf:=_live.get_node_or_null("Waterfall") if _live!=null else null
	if wf!=null:(wf.material_override as ShaderMaterial).set_shader_parameter("t",Time.get_ticks_msec()/1000.0)
	if _timer>=0.5:
		_timer=0
		refresh_state()
func _unhandled_input(event:InputEvent)->void:
	if event is InputEventMouseButton and event.button_index==MOUSE_BUTTON_LEFT:
		if event.pressed:_press=event.position
		elif _press.distance_to(event.position)<12:_pick_building(event.position)
	elif event is InputEventScreenTouch:
		if event.pressed:_press=event.position
		elif _press.distance_to(event.position)<12:_pick_building(event.position)
func _pick_building(pos:Vector2)->void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null:return
	if raid!=null and raid.screen_hit(cam,pos):
		var e:=raid.current()
		if not e.is_empty():raid_resolved.emit("__duel__:"+str(int(e["uid"])),true)
		return
	for id in _orb_points:
		if not cam.is_position_behind(_orb_points[id]) and cam.unproject_position(_orb_points[id]).distance_to(pos)<38:
			orb_selected.emit(id)
			return
	var closest:=-1
	var distance:=55.0
	for id in _points:
		var p:Vector3=_points[id]
		if cam.is_position_behind(p):continue
		var current:=cam.unproject_position(p).distance_to(pos)
		if current<distance:distance=current;closest=id
	if closest>=0:building_selected.emit(closest)

func _index_ground(am: ArrayMesh, xf: Transform3D) -> void:
	for s in am.get_surface_count():
		var arr := am.surface_get_arrays(s)
		var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
		var idx: PackedInt32Array = arr[Mesh.ARRAY_INDEX] if arr[Mesh.ARRAY_INDEX] != null else PackedInt32Array()
		if idx.is_empty():
			for i in verts.size():
				idx.append(i)
		for i in idx:
			_tris.append(xf * verts[i])


## 浮岛表面高度：竖直射线与岛面三角形求交，取最高点。
func ground(x: float, z: float) -> float:
	var best := -INF
	for t in range(0, _tris.size(), 3):
		var a := _tris[t]
		var b := _tris[t + 1]
		var c := _tris[t + 2]
		var d := (b.z - c.z) * (a.x - c.x) + (c.x - b.x) * (a.z - c.z)
		if absf(d) < 1e-6:
			continue
		var w1 := ((b.z - c.z) * (x - c.x) + (c.x - b.x) * (z - c.z)) / d
		var w2 := ((c.z - a.z) * (x - c.x) + (a.x - c.x) * (z - c.z)) / d
		var w3 := 1.0 - w1 - w2
		if w1 >= 0.0 and w2 >= 0.0 and w3 >= 0.0:
			best = maxf(best, w1 * a.y + w2 * b.y + w3 * c.y)
	return best if best > -INF else 0.0


## v26：按地块生成所有已拥有的浮岛（一个网格），外沿花草、灵桥（连主峰）、主峰瀑布
func _build_islands(data: Dictionary) -> void:
	_isl_tiles.clear()
	for t in data["tiles"]:
		var i := int(t[2])
		if not _isl_tiles.has(i):
			_isl_tiles[i] = []
		_isl_tiles[i].append(Vector2i(int(t[0]), int(t[1])))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var rims: Array = []
	var cens: Array = []
	var info := {}
	for i in runtime.state["owned"].size():
		if not runtime.state["owned"][i] or not _isl_tiles.has(i):
			continue
		if i == rising:
			var rs := SurfaceTool.new()
			rs.begin(Mesh.PRIMITIVE_TRIANGLES)
			var rr: Dictionary = IslandGen.build_into(rs, _isl_tiles[i], 11.0 + i * 5.0, 0.75)
			var rm := rs.commit()
			rm.surface_set_material(0, IslandGen.material())
			var rmi := MeshInstance3D.new()
			rmi.name = "RisingIsland"
			rmi.mesh = rm
			rmi.position.y = SEA_Y - 14.0
			_live.add_child(rmi)
			_live.add_child(_beam_at(rr["centroid"]))
			_tris.append_array(rr["top_tris"])
			continue
		var r: Dictionary = IslandGen.build_into(st, _isl_tiles[i], 11.0 + i * 5.0, 1.0 if i == 0 else 0.75)
		info[i] = r
		rims.append(r["rim"])
		cens.append(r["centroid"])
		_tris.append_array(r["top_tris"])
	var mi := MeshInstance3D.new()
	mi.name = "Islands"
	var mesh := st.commit()
	mesh.surface_set_material(0, IslandGen.material())
	mi.mesh = mesh
	_live.add_child(mi)
	_live.add_child(SectDeco.tufts(rims, cens))
	if info.size() > 1 and info.has(0):
		var bs := SurfaceTool.new()
		bs.begin(Mesh.PRIMITIVE_TRIANGLES)
		var n := 0
		for i in info:
			if i == 0 or i == rising:
				continue
			var e: Array = SectDeco.bridge_ends(info[0]["rim"], info[i]["rim"], info[0]["centroid"], info[i]["centroid"])
			SectDeco.bridge(bs, e[0], e[1])
			n += 1
		var bm := bs.commit()
		bm.surface_set_material(0, IslandGen.material())
		var bi := MeshInstance3D.new()
		bi.name = "Bridges"
		bi.mesh = bm
		bi.set_meta("bridge_count", n)
		_live.add_child(bi)
	if info.has(0):
		var rim: PackedVector3Array = info[0]["rim"]
		var c: Vector3 = info[0]["centroid"]
		var best := -INF
		var bp := Vector3.ZERO
		for p in rim:
			var sc := (p.x - c.x) * 0.75 + (p.z - c.z)
			if sc > best:
				best = sc
				bp = p
		var out := Vector3(bp.x - c.x, 0, bp.z - c.z).normalized()
		_live.add_child(SectDeco.waterfall(bp, out, SEA_Y))


## v29 召唤浮岛：新买的一座浮岛从云海升起（2.6 秒），升到位后再接上灵桥并并入岛网格
func _rise_tick(delta: float) -> void:
	if rising < 0:
		return
	rise_t += delta
	var k := clampf(rise_t / RISE_TIME, 0.0, 1.0)
	var e := 1.0 - pow(1.0 - k, 3.0)
	var node := _live.get_node_or_null("RisingIsland") as Node3D
	if node != null:
		node.position.y = lerpf(SEA_Y - 14.0, 0.0, e)
	var beam := _live.get_node_or_null("SummonBeam") as MeshInstance3D
	if beam != null:
		(beam.material_override as StandardMaterial3D).albedo_color.a = 0.45 * (1.0 - k)
	if k >= 1.0:
		rising = -1
		_signature = ""
		refresh_state()


func _beam_at(c: Vector3) -> MeshInstance3D:
	var cm := CylinderMesh.new()
	cm.top_radius = 5.0
	cm.bottom_radius = 7.0
	cm.height = 90.0
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(0.62, 0.94, 1.0, 0.45)
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	var mi := MeshInstance3D.new()
	mi.name = "SummonBeam"
	mi.mesh = cm
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.position = Vector3(c.x, SEA_Y + 40.0, c.z)
	return mi
