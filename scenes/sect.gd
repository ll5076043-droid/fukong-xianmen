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
var vfx: SectVfx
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
	vfx=SectVfx.new()
	vfx.name="Vfx"
	vfx.runtime=runtime
	vfx.sect=self
	vfx.sky=sky_look
	add_child(vfx)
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
## v31 性能：增量刷新。地形 / 建筑 / 灵光 / 弟子各自判断是否变化，只重建变了的部分（原来任何一项变化都整体重建）。
var _terrain_key := 0
var _bld_key := 0
var _orb_key := 0
var _dis_key := 0
var _bld_nodes: Dictionary = {}    # id -> [mesh, marker, hash]
var _orb_nodes: Dictionary = {}    # uid -> MeshInstance3D
var _terrain_nodes: Array = []
var _dis_mm: Dictionary = {}       # model -> MultiMeshInstance3D
var _waterfall: MeshInstance3D
var _orb_mesh: SphereMesh
var _gcell: Dictionary = {}        # Vector2i -> PackedInt32Array（三角形起始下标）
const GCELL := 4.0
var _data: Dictionary = {}
var rebuild_count := 0             # 测试/浮窗用：地形整体重建次数
func state_signature() -> String:
	if runtime==null:return ""
	return "%d|%d|%d|%d" % [_terrain_sig(), _bld_sig(), _orb_sig(), _dis_sig()]
func _terrain_sig() -> int:
	return hash([runtime.state["owned"], rising])
func _bld_sig() -> int:
	return runtime.state["buildings"].hash()
func _orb_sig() -> int:
	var a := PackedInt32Array()
	for o in runtime.sim.orb_payloads:a.append(int(o["uid"]))
	return hash(a)
func _dis_sig() -> int:
	var a:=[]
	for d in runtime.state["disciples"]:a.append([d["seed"],d.get("away",false),d["rank"],d.get("isl",0)])
	return hash([a,runtime.state["owned"]])
func refresh_state() -> void:
	if runtime==null:return
	if _data.is_empty():_data=SectSim.load_data()
	if _live==null:
		_live=Node3D.new()
		_live.name="LiveSect"
		add_child(_live)
	var tk:=_terrain_sig()
	var terrain_changed:=tk!=_terrain_key
	if terrain_changed:
		_terrain_key=tk
		_rebuild_terrain()
	var bk:=_bld_sig()
	if terrain_changed or bk!=_bld_key:
		_bld_key=bk
		_sync_buildings(terrain_changed)
	var ok_:=_orb_sig()
	if terrain_changed or ok_!=_orb_key:
		_orb_key=ok_
		_sync_orbs(terrain_changed)
	var dk:=_dis_sig()
	if terrain_changed or dk!=_dis_key:
		_dis_key=dk
		_sync_disciples()
	_signature="%d|%d|%d|%d" % [tk,bk,ok_,dk]
	if vfx!=null:vfx.observe()
func _rebuild_terrain() -> void:
	rebuild_count+=1
	for n in _terrain_nodes:
		if is_instance_valid(n):
			_live.remove_child(n)
			n.queue_free()
	_terrain_nodes.clear()
	_tris.clear()
	_gcell.clear()
	var owned_now:Array=runtime.state["owned"].duplicate()
	if not _prev_owned.is_empty() and rising<0:
		var added:=[]
		for i in owned_now.size():
			if owned_now[i] and not _prev_owned[i]:added.append(i)
		if added.size()==1:
			rising=int(added[0]);rise_t=0.0
			_terrain_key=_terrain_sig()
	_prev_owned=owned_now
	var before:=_live.get_child_count()
	_build_islands(_data)
	for i in range(before,_live.get_child_count()):_terrain_nodes.append(_live.get_child(i))
	_waterfall=_live.get_node_or_null("Waterfall")
	_index_cells()
func _sync_buildings(all:bool) -> void:
	var seen:={}
	for b in runtime.state["buildings"]:
		var id:=int(b["id"])
		seen[id]=true
		var h:=(b as Dictionary).hash()
		if not all and _bld_nodes.has(id) and _bld_nodes[id][2]==h:continue
		if _bld_nodes.has(id):_free_bld(id)
		var model:String=MODELS.get(b["type"],"hall_small")
		var def:Dictionary=runtime.sim.B[b["type"]]
		var x:float=b["x"]+(def["s"]-1)*0.5
		var z:float=b["z"]+(def["s"]-1)*0.5
		x*=2;z*=2
		var pos:=Vector3(x,ground(x,z),z)
		var size: float = float(def["s"])*1.9*(1+0.08*(b["lvl"]-1))
		var entity:=MeshInstance3D.new()
		entity.name="BuildingMesh_"+str(id)
		if ArchGen.has(b["type"]):
			# v32：程序化古建筑，每种建筑一个模型；等级分三档（屋下灯笼、加层等）
			entity.mesh=ArchGen.mesh(b["type"],ArchGen.tier_of(int(b["lvl"])))
			var k:=1.0+0.08*(float(b["lvl"])-1.0)
			entity.transform=Transform3D(Basis(Vector3.UP,deg_to_rad(float(b["rot"])*90)).scaled(Vector3.ONE*k),pos)
		else:
			entity.mesh=Prefab.get_mesh(model)
			entity.transform=Prefab.place(model,size,pos,float(b["rot"])*90,true)
		_live.add_child(entity)
		_points[id]=pos+Vector3.UP*2
		var marker:=Node3D.new()
		marker.name="Building_"+str(id)
		marker.position=pos
		marker.set_meta("building",b.duplicate())
		_live.add_child(marker)
		_bld_nodes[id]=[entity,marker,h]
	for id in _bld_nodes.keys():
		if not seen.has(id):
			_free_bld(id)
			_points.erase(id)
	_live.set_meta("building_count",runtime.state["buildings"].size())
func _free_bld(id:int) -> void:
	for n in [_bld_nodes[id][0],_bld_nodes[id][1]]:
		if is_instance_valid(n):
			n.name=n.name+"_old"
			_live.remove_child(n)
			n.queue_free()
	_bld_nodes.erase(id)
func _sync_orbs(all:bool) -> void:
	if _orb_mesh==null:
		_orb_mesh=SphereMesh.new()
		_orb_mesh.radius=0.45;_orb_mesh.height=0.9;_orb_mesh.radial_segments=16;_orb_mesh.rings=8
		var material:=StandardMaterial3D.new()
		material.albedo_color=Color("92eddf");material.emission_enabled=true;material.emission=Color("69c7c2")
		_orb_mesh.material=material
	var seen:={}
	for orb in runtime.sim.orb_payloads:
		var uid:=int(orb["uid"])
		seen[uid]=true
		if _orb_nodes.has(uid) and not all:continue
		var tile:Vector2i=orb["tile"]
		var pos:=Vector3(tile.x*2,ground(tile.x*2,tile.y*2)+2.5,tile.y*2)
		_orb_points[uid]=pos
		var entity:MeshInstance3D=_orb_nodes.get(uid)
		if entity==null:
			entity=MeshInstance3D.new()
			entity.name="Orb_"+str(uid)
			entity.mesh=_orb_mesh
			entity.cast_shadow=GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			_live.add_child(entity)
			_orb_nodes[uid]=entity
		entity.position=pos
	for uid in _orb_nodes.keys():
		if not seen.has(uid):
			var n:Node=_orb_nodes[uid]
			n.name=n.name+"_old"
			_live.remove_child(n)
			n.queue_free()
			_orb_nodes.erase(uid)
			_orb_points.erase(uid)
## 弟子：每种模型一个 MultiMesh（共 3 个），增减弟子只改实例变换，不再重新合批网格。
## v33：弟子在宗门里的站位（与 _sync_disciples 同一算法），特效用
func disciple_pos(d:Dictionary) -> Vector3:
	var island:int=int(d.get("isl",0))
	if island<0 or island>=_data["islands"].size() or not runtime.state["owned"][island]:island=0
	var tl: Array = _isl_tiles.get(island, [])
	var tt: Vector2i = tl[int(absf(d["seed"]) * 7919.0) % tl.size()] if not tl.is_empty() else Vector2i(0, 0)
	var x:float=tt.x*2+sin(d["seed"]*17)*0.6
	var z:float=tt.y*2+cos(d["seed"]*13)*0.6
	return Vector3(x,ground(x,z),z)
func _sync_disciples() -> void:
	var xf:={"disciple_outer":[],"disciple_inner":[],"disciple_true":[]}
	var count:=0
	for d in runtime.state["disciples"]:
		if d.get("away",false):continue
		var island:int=int(d.get("isl",0))
		if island<0 or island>=_data["islands"].size() or not runtime.state["owned"][island]:island=0
		var tl: Array = _isl_tiles.get(island, [])
		var tt: Vector2i = tl[int(absf(d["seed"]) * 7919.0) % tl.size()] if not tl.is_empty() else Vector2i(0, 0)
		var x:float=tt.x*2+sin(d["seed"]*17)*0.6
		var z:float=tt.y*2+cos(d["seed"]*13)*0.6
		var model:String="disciple_true" if d["rank"]>=3 else ("disciple_inner" if d["rank"]>=2 else "disciple_outer")
		xf[model].append(Prefab.place(model,1.5,Vector3(x,ground(x,z),z),d["seed"]*180))
		count+=1
	for model in xf:
		var mi:MultiMeshInstance3D=_dis_mm.get(model)
		if mi==null:
			mi=MultiMeshInstance3D.new()
			mi.name="Disciples_"+model
			var mm:=MultiMesh.new()
			mm.transform_format=MultiMesh.TRANSFORM_3D
			mm.mesh=Prefab.get_mesh(model)
			mi.multimesh=mm
			add_child(mi)
			_dis_mm[model]=mi
		var arr:Array=xf[model]
		var mm:MultiMesh=mi.multimesh
		if mm.instance_count<arr.size():
			mm.instance_count=maxi(arr.size(),mm.instance_count*2+8)
		for i in arr.size():mm.set_instance_transform(i,arr[i])
		mm.visible_instance_count=arr.size()
		mi.visible=arr.size()>0
	_live.set_meta("disciple_count",count)
func disciple_instances() -> int:
	var n:=0
	for m in _dis_mm:n+=maxi(0,(_dis_mm[m] as MultiMeshInstance3D).multimesh.visible_instance_count)
	return n
func _process(delta:float)->void:
	_timer+=delta
	_rise_tick(delta)
	if _waterfall!=null and is_instance_valid(_waterfall):(_waterfall.material_override as ShaderMaterial).set_shader_parameter("t",Time.get_ticks_msec()/1000.0)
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


## 三角形按 4×4 网格建索引：地面高度查询只看所在格子里的三角形（原来每次遍历全部三角形）。
func _index_cells() -> void:
	_gcell.clear()
	for t in range(0, _tris.size(), 3):
		var a := _tris[t]
		var b := _tris[t + 1]
		var c := _tris[t + 2]
		var x0 := int(floor(minf(a.x, minf(b.x, c.x)) / GCELL))
		var x1 := int(floor(maxf(a.x, maxf(b.x, c.x)) / GCELL))
		var z0 := int(floor(minf(a.z, minf(b.z, c.z)) / GCELL))
		var z1 := int(floor(maxf(a.z, maxf(b.z, c.z)) / GCELL))
		for gx in range(x0, x1 + 1):
			for gz in range(z0, z1 + 1):
				var k := Vector2i(gx, gz)
				if not _gcell.has(k):
					_gcell[k] = PackedInt32Array()
				var arr: PackedInt32Array = _gcell[k]
				arr.append(t)
				_gcell[k] = arr


## 浮岛表面高度：竖直射线与岛面三角形求交，取最高点。
func ground(x: float, z: float) -> float:
	if _gcell.is_empty() and not _tris.is_empty():
		_index_cells()
	var cell: PackedInt32Array = _gcell.get(Vector2i(int(floor(x / GCELL)), int(floor(z / GCELL))), PackedInt32Array())
	var best := -INF
	for t in cell:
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
		_terrain_key = 0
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
