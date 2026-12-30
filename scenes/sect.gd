extends Node3D
## Runtime-backed sect render. Decorative terrain is separate from save-driven entities.
signal building_selected(id: int)
signal orb_selected(id: int)
var _orb_points: Dictionary = {}
var runtime: GameRuntime
var ui: GameUI
var interact: SectInteract
var _ready_done := false
var _tris := PackedVector3Array()
var _live: Node3D
var _signature := ""
var _timer := 0.0
var _press := Vector2.ZERO
var _points: Dictionary = {}
var sky_look: SkyLook
var scenery: SectScenery
var world_isles: WorldIsles
var traffic: IsleTraffic
var mainland: Mainland
var mview: MainlandView
var _isl_tiles: Dictionary = {}
var peaks: SectPeaks
const SEA_Y := -42.0
const RISE_TIME := 2.6
var rising := -1
var rise_t := 0.0
var _prev_owned: Array = []
var fx: SectFx
var vfx: SectVfx
var post: PostFx
var raid: BeastRaid
var defense: SectDefense  # R4 守山实战
var pets: SectPets  # v60 灵兽园瑞兽
var elders: SectElders  # v61 三位长老
var props: SectProps
var _rims: Array = []
var _cens: Array = []
var fall_pt := Vector3.INF   # 重制 M3：主峰瀑布崖口（溪流终点）
var fall_out := Vector3.ZERO
var _bridge_pts: Array = []
signal raid_resolved(text: String, good: bool)
const MODELS := {"hall":"hall_main","field":"spirit_field","wood":"willow_tree","mine":"spirit_stone","dorm":"hall_small","tree":"pine_tree","lamp":"stone_lantern","array":"sword_platform","train":"sword_platform","pond":"lotus","alchemy":"alchemy_furnace","forge":"alchemy_furnace","library":"library_pavilion","shield":"gate_paifang","pillar":"spirit_stone","gate":"gate_paifang","market":"hall_small","beast":"beast_qilin","mystic":"cave_mansion","tele":"sword_platform","resonance":"incense_burner","corridor":"hall_small","crystal":"spirit_stone","shanmen":"gate_paifang","bell":"bell_tower","lingguan":"library_pavilion","arena":"sword_platform","merit":"hall_small","chuangong":"library_pavilion","law":"hall_small","ancestor":"pagoda","cave":"cave_mansion"}
func _ready() -> void:
	ErrorLog.push("sect","建场景开始")
	sky_look=SkyLook.create(self,"sect",SEA_Y,110.0)
	scenery=SectScenery.new()
	scenery.name="Scenery"
	add_child(scenery)
	# v101：本宗场景里不再摆出其他势力的浮岛与岛间往来（owner 2026-12-26）；去别的势力从九州地图传送（scenes/visit.gd）
	# v77：云海之下的九州大地
	mainland=Mainland.new()
	mainland.runtime=runtime
	add_child(mainland)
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
	post=PostFx.new()
	add_child(post)
	vfx.post=post
	raid=BeastRaid.new()
	raid.name="Raid"
	raid.runtime=runtime
	raid.ground_of=ground
	add_child(raid)
	raid.resolved.connect(func(t,g): raid_resolved.emit(t,g))
	defense=SectDefense.new()
	defense.name="Defense"
	defense.sect=self
	defense.runtime=runtime
	defense.ui=ui
	defense.vfx=vfx
	if ui!=null:defense.commands=ui.commands
	add_child(defense)
	pets=SectPets.new()
	pets.name="Pets"
	pets.sect=self
	add_child(pets)
	elders=SectElders.new()
	elders.name="Elders"
	elders.sect=self
	elders.vfx=vfx
	add_child(elders)
	props=SectProps.new()
	props.name="Props"
	props.runtime=runtime
	props.sect=self
	add_child(props)
	ErrorLog.push("sect","组件就绪，刷新状态")
	refresh_state()
	_finish_setup()
## v48：镜头和交互单独建。refresh_state 万一在真机上中途出错，main 会再调一次这里，保证至少有镜头能看到画面。
func _finish_setup() -> void:
	if _ready_done:return
	ErrorLog.push("sect","状态刷新完，建镜头")
	var cam:=Orbit.new()
	cam.target=Vector3(0,ground(0,0)+1,2)
	cam.dist=60
	# 重制 M1-F：默认镜头按主殿位置、占地和屏幕宽高比求距离，让主殿连台基约占画面宽度三成（原来固定 60，主殿只占一成）
	var hv := default_view(get_viewport().get_visible_rect().size)
	if not hv.is_empty():
		cam.target=hv["target"]
		cam.dist=float(hv["dist"])
	cam.max_d=360
	cam.bound=175.0   # v89：能飞到四周石柱峰（原来 100）
	cam.tilt=true
	cam.pan_mode=true
	cam.min_d=7  # R3：真人比例角色，允许拉近看
	var cd:=OS.get_environment("FUKONG_CAMDIST")
	if cd!="":cam.dist=float(cd)
	cam.auto_pitch=true
	add_child(cam)
	# v102：九州传闻 + 下到云下看大陆
	mview=MainlandView.new()
	add_child(mview)
	mview.setup(self,runtime,cam)
	interact=SectInteract.new()
	interact.name="Interact"
	interact.sect=self
	interact.runtime=runtime
	interact.ui=ui
	add_child(interact)
	_ready_done=true
## 重制 M1-F：主殿默认构图。返回 {target, dist}；没有主殿返回空。
const VIEW_FRAC := 0.32
func default_view(vp: Vector2) -> Dictionary:
	if runtime == null:
		return {}
	for b in runtime.state["buildings"]:
		if str(b["type"]) != "hall":
			continue
		var sz := float(runtime.sim.B["hall"]["s"])
		var x := (float(b["x"]) + (sz - 1.0) * 0.5) * 2.0
		var z := (float(b["z"]) + (sz - 1.0) * 0.5) * 2.0
		var w := sz * VAR_W * (1.0 + 0.08 * (float(b["lvl"]) - 1.0)) * 1.05   # 殿身连台基
		var aspect := clampf(vp.x / maxf(1.0, vp.y), 0.3, 2.5)
		var hfov := 2.0 * atan(tan(deg_to_rad(25.0)) * aspect)
		var d := w / (VIEW_FRAC * 2.0 * tan(hfov * 0.5))
		return {"target": Vector3(x, ground(x, z) + 1.0, z + 1.0), "dist": clampf(d, 22.0, 60.0)}
	return {}
## v31 性能：增量刷新。地形 / 建筑 / 灵光 / 弟子各自判断是否变化，只重建变了的部分（原来任何一项变化都整体重建）。
var _terrain_key := 0
var _bld_key := 0
var _orb_key := 0
var _dis_key := 0
var _bld_key_prev := 0
var _bld_seen: Dictionary = {}
var _bld_nodes: Dictionary = {}    # id -> [mesh, marker, hash]
var _orb_nodes: Dictionary = {}    # uid -> Node3D（OrbLook）
var _terrain_nodes: Array = []
var _corridors: Dictionary = {}   # id -> MeshInstance3D，只轮询长廊
var _lod_acc := 0.0
var _dis_mm: Dictionary = {}       # model -> MultiMeshInstance3D
var _waterfall: MeshInstance3D
var _orb_mesh: SphereMesh
var _gcell: Dictionary = {}        # Vector2i -> PackedInt32Array（三角形起始下标）
const GCELL := 4.0
const CORRIDOR_NEAR := 32.0
const CORRIDOR_FAR := 80.0
const LOD_MARGIN := 4.0
var _data: Dictionary = {}
var rebuild_count := 0             # 测试/浮窗用：地形整体重建次数
func state_signature() -> String:
	if runtime==null:return ""
	return "%d|%d|%d|%d" % [_terrain_sig(), _bld_sig(), _orb_sig(), _dis_sig()]
func _terrain_sig() -> int:
	return hash([runtime.state["owned"], rising, (runtime.state.get("xt", []) as Array).size()])
func _bld_sig() -> int:
	return runtime.state["buildings"].hash()
func _orb_sig() -> int:
	var a := PackedInt32Array()
	for o in runtime.sim.orb_payloads:a.append(int(o["uid"]))
	return hash(a)
func _dis_sig() -> int:
	var a:=[]
	for d in runtime.state["disciples"]:a.append([d["seed"],d.get("away",false),d["rank"],d.get("isl",0),d.get("job",""),d["realm"],float(d.get("secl",0))>0])
	return hash([a,runtime.state["owned"],runtime.state["buildings"].size()])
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
		var _a:=Prof.t0()
		_rebuild_terrain()
		Prof.add("重建地形",_a)
	var bk:=_bld_sig()
	if terrain_changed or bk!=_bld_key:
		_bld_key=bk
		var _b:=Prof.t0()
		_sync_buildings(terrain_changed)
		Prof.add("重建建筑",_b)
		var _c:=Prof.t0()
		if props!=null:props.rebuild(_rims,_cens)
		Prof.add("重建摆件",_c)
	var ok_:=_orb_sig()
	if terrain_changed or ok_!=_orb_key:
		_orb_key=ok_
		var _d:=Prof.t0()
		_sync_orbs(terrain_changed)
		Prof.add("灵光",_d)
	var dk:=_dis_sig()
	if terrain_changed or dk!=_dis_key or bk!=_bld_key_prev:
		_bld_key_prev=bk
		_dis_key=dk
		var _e:=Prof.t0()
		_sync_disciples()
		Prof.add("重建弟子",_e)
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
		var fk := flora_kind(b["type"])
		if fk >= 0:
			# R6：灵林、灵树改用自制枝叶树（原来的低模方块树太粗）
			entity.mesh=Flora.tree_mesh(fk, id % 3)
			var kf:=0.92*(1.0+0.08*(float(b["lvl"])-1.0))
			entity.transform=Transform3D(Basis(Vector3.UP,deg_to_rad(float(b["rot"])*90+float(id%7)*20)).scaled(Vector3.ONE*kf),pos)
		elif variant_of(str(b["type"]), int(b["lvl"]), id) != "":
			# v77：同类建筑不再一个样：部分换成 CC BY 实景古建筑模型（按建筑编号轮换）
			var gk := variant_of(str(b["type"]), int(b["lvl"]), id)
			entity.mesh=GlbKit.mesh(gk)
			BuildTint.apply(entity, id)   # v82：同款建筑瓦色、墙色按编号不同
			var kw:=float(def["s"])*VAR_W*(1.0+0.08*(float(b["lvl"])-1.0))
			entity.transform=Transform3D(Basis(Vector3.UP,deg_to_rad(float(b["rot"])*90)).scaled(Vector3.ONE*kw),pos)
		elif ArchGen.has(b["type"]):
			# v32：程序化古建筑，每种建筑一个模型；等级分三档（屋下灯笼、加层等）
			entity.mesh=ArchGen.mesh(arch_kind(str(b["type"]), id),ArchGen.tier_of(int(b["lvl"])))
			if entity.mesh.surface_get_material(0) is ShaderMaterial:
				BuildTint.apply_inst(entity, id)   # v83：程序化建筑也按座换瓦色、墙色
			else:
				BuildTint.apply(entity, id)
			var k:=1.0+0.08*(float(b["lvl"])-1.0)
			entity.transform=Transform3D(Basis(Vector3.UP,deg_to_rad(float(b["rot"])*90)).scaled(Vector3.ONE*k),pos)
			if b["type"] == "corridor" and GlbKit.has("corridor") and entity.mesh == GlbKit.mesh("corridor"):
				_corridors[id] = entity
				entity.set_meta("lod_scale", k)
		else:
			entity.mesh=Prefab.get_mesh(model)
			entity.transform=Prefab.place(model,size,pos,float(b["rot"])*90,true)
		_live.add_child(entity)
		if _ready_done and not all:_pop_in(entity, _bld_seen.has(id))
		_bld_seen[id]=true
		_points[id]=pos+Vector3.UP*2
		var marker:=Node3D.new()
		marker.name="Building_"+str(id)
		marker.position=pos
		marker.set_meta("building",b.duplicate())
		_live.add_child(marker)
		if fk < 0:
			_add_props(marker, str(b["type"]), id, float(def["s"]), float(b["rot"])*90)
		# v115：接触阴影（建筑占地约 1.25 倍；树小一圈、淡一点）
		marker.add_child(ContactAO.make(float(def["s"])*2.0*(1.25 if fk < 0 else 0.7), 0.45 if fk < 0 else 0.32))
		_bld_nodes[id]=[entity,marker,h]
	for id in _bld_nodes.keys():
		if not seen.has(id):
			_free_bld(id)
			_points.erase(id)
	_live.set_meta("building_count",runtime.state["buildings"].size())
	_sync_pets()
	if elders!=null:elders.sync()
	_build_path_mask()
## v60：每座灵兽园一只瑞兽，站在园子草坪上（石台顶 0.09，随等级缩放）
func _sync_pets() -> void:
	if pets==null:return
	var homes:={}
	for b in runtime.state["buildings"]:
		if String(b["type"])!="beast":continue
		var id:=int(b["id"])
		if not _bld_nodes.has(id):continue
		var e:Node3D=_bld_nodes[id][0]
		var k:=1.0+0.08*(float(b["lvl"])-1.0)
		homes[id]=[e.position+Vector3.UP*0.092*k, deg_to_rad(float(b["rot"])*90)]
	pets.sync(homes)

## 只替换网格，保留节点、点选、隐藏状态和建造动画。按原始等级缩放计算距离，避免弹跳时切档。
func _update_corridors(eye: Vector3) -> void:
	for id in _corridors:
		var mi: MeshInstance3D = _corridors[id]
		var distance := eye.distance_to(mi.global_position) / float(mi.get_meta("lod_scale"))
		var last := int(mi.get_meta("lod", -1))
		var near_limit := CORRIDOR_NEAR + (LOD_MARGIN if last == 0 else -LOD_MARGIN)
		var far_limit := CORRIDOR_FAR + (-LOD_MARGIN if last == 2 else LOD_MARGIN)
		var lod := 0 if distance < near_limit else (2 if distance > far_limit else 1)
		if last != lod:
			mi.mesh = GlbKit.mesh("corridor") if lod == 0 else ArchGen.corridor_lod_mesh(lod == 2)
			mi.set_meta("lod", lod)


func _free_bld(id:int) -> void:
	_corridors.erase(id)
	for n in [_bld_nodes[id][0],_bld_nodes[id][1]]:
		if is_instance_valid(n):
			n.name=n.name+"_old"
			_live.remove_child(n)
			n.queue_free()
	_bld_nodes.erase(id)
func _sync_orbs(all:bool) -> void:
	var motes:bool=str(AppSettings.get_s("quality"))!="low"
	var seen:={}
	for orb in runtime.sim.orb_payloads:
		var uid:=int(orb["uid"])
		seen[uid]=true
		if _orb_nodes.has(uid) and not all:continue
		var tile:Vector2i=orb["tile"]
		var pos:=Vector3(tile.x*2,ground(tile.x*2,tile.y*2)+2.5,tile.y*2)
		_orb_points[uid]=pos
		var entity:Node3D=_orb_nodes.get(uid)
		if entity==null:
			# v74：灵核 + 旋涡气晕 + 盘旋灵丝（OrbLook）
			entity=OrbLook.make(uid,motes)
			entity.name="Orb_"+str(uid)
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
## v34：弟子由 DiscipleAnim 驱动（走路、干活、打坐、御剑），每种弟子仍是一个 MultiMesh。
var anim: DiscipleAnim
## 弟子当前位置（特效用）；还没生成时退回旧的站位算法
func disciple_pos(d:Dictionary) -> Vector3:
	if anim!=null:
		var p:Vector3=anim.pos_of(float(d["seed"]))
		if p!=Vector3.INF:return p
	var island:int=int(d.get("isl",0))
	if island<0 or island>=_data["islands"].size() or not runtime.state["owned"][island]:island=0
	var tl: Array = _isl_tiles.get(island, [])
	var tt: Vector2i = tl[int(absf(d["seed"]) * 7919.0) % tl.size()] if not tl.is_empty() else Vector2i(0, 0)
	var x:float=tt.x*2+sin(d["seed"]*17)*0.6
	var z:float=tt.y*2+cos(d["seed"]*13)*0.6
	return Vector3(x,ground(x,z),z)
func _sync_disciples() -> void:
	if anim==null:
		anim=DiscipleAnim.new()
		anim.name="DiscipleAnim"
		anim.runtime=runtime
		anim.sect=self
		add_child(anim)
		_dis_mm=anim._mm
	anim.sync()
	_live.set_meta("disciple_count",anim.count())
func disciple_instances() -> int:
	return anim.visible_count() if anim!=null else 0
func _process(delta:float)->void:
	var _p0:=Prof.t0()
	_process_body(delta)
	Prof.add("宗门场景",_p0)
func _process_body(delta:float)->void:
	_timer+=delta
	if not _corridors.is_empty():
		_lod_acc -= delta
		if _lod_acc <= 0.0:
			_lod_acc = 0.1
			var cam := get_viewport().get_camera_3d()
			if cam != null:
				_update_corridors(cam.global_position)
	_rise_tick(delta)
	if runtime!=null and runtime.has_meta("defend_req") and defense!=null:
		runtime.remove_meta("defend_req")
		defense.start()
	if _waterfall!=null and is_instance_valid(_waterfall):(_waterfall.material_override as ShaderMaterial).set_shader_parameter("t",Time.get_ticks_msec()/1000.0)
	if _timer>=0.5:
		_timer=0
		refresh_state()
var _last_orb_pos:=Vector3.ZERO
## R5：拾取灵光后的飘字与连击光效（main 执行 orb 命令后调用）
func on_orb(id:int, r:Dictionary)->void:
	if vfx==null or not r.get("ok",false):return
	var p:Vector3=_orb_points.get(id, _last_orb_pos)
	vfx.fx_orb(p, int(r.get("gain",0)), int(r.get("combo",1)))
	if int(r.get("combo",1))>=2 and AppSettings.get_b("vibrate") and Input.has_method("vibrate_handheld"):
		Input.vibrate_handheld(10)
## R5：一键布局后在中轴放法阵
func on_layout()->void:
	if vfx==null:return
	var c:=Vector3(0, ground(0,0), 0)
	vfx.rune(c, 7.0, Color(1.0,0.85,0.5), 3.0)
	vfx.ring(c, 12.0, Color(1.0,0.85,0.5), 2.2)
## R1：灵兽 / 灵光的点击仍走原逻辑；建筑选中改由 SectInteract 弹场景菜单
func handle_tap(pos:Vector2)->void:
	_pick_building(pos)
func _pick_building(pos:Vector2)->void:
	var cam:=get_viewport().get_camera_3d()
	if cam==null:return
	if raid!=null and raid.screen_hit(cam,pos):
		var e:=raid.current()
		if not e.is_empty():raid_resolved.emit("__duel__:"+str(int(e["uid"])),true)
		return
	for id in _orb_points:
		if not cam.is_position_behind(_orb_points[id]) and cam.unproject_position(_orb_points[id]).distance_to(pos)<38:
			_last_orb_pos=_orb_points[id]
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
	_bridge_pts = []
	for t in data["tiles"] + (runtime.state.get("xt", []) as Array):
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
			var rr: Dictionary = IslandGen.build_into(rs, _isl_tiles[i], 11.0 + i * 5.0, 0.75, SectSim.isle_theme(i))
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
		var r: Dictionary = IslandGen.build_into(st, _isl_tiles[i], 11.0 + i * 5.0, 1.25 if i == 0 else 0.9, SectSim.isle_theme(i))   # v86：主峰岛身更厚重；v101 岛底改浅、各岛地貌不同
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
	# v101：各岛按地貌沿外沿点缀景物
	var drims := {}
	var dcens := {}
	for i in info:
		drims[i] = info[i]["rim"]
		dcens[i] = info[i]["centroid"]
	var deco := SectIsleDecor.new()
	deco.name = "IsleDecor"
	_live.add_child(deco)
	deco.setup(drims, dcens)
	_rims = rims
	_cens = cens
	# v86：主峰四周的石柱副峰群（只是景）
	if info.has(0):
		peaks = SectPeaks.new()
		peaks.name = "Peaks"
		_live.add_child(peaks)
		peaks.setup(data, info[0]["centroid"], info[0]["rim"], runtime.state["owned"])
	# v101：岛与岛之间不再架浮桥，弟子跨岛一律御剑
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
		fall_pt = bp
		fall_out = out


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


# ---------------------------------------------------------------- R1 交互支持 ----
## 屏幕点 → 岛面上的点（沿视线步进再二分）；打不到岛返回 Vector3.INF
func screen_to_ground(pos: Vector2) -> Vector3:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector3.INF
	var o := cam.project_ray_origin(pos)
	var d := cam.project_ray_normal(pos)
	var prev := 0.0
	var t := 1.0
	while t < 500.0:
		var p := o + d * t
		if absf(p.x) < 160.0 and absf(p.z) < 160.0 and not _gcell.get(Vector2i(int(floor(p.x / GCELL)), int(floor(p.z / GCELL))), PackedInt32Array()).is_empty():
			if p.y <= ground(p.x, p.z):
				var lo := prev
				var hi := t
				for i in 12:
					var m := (lo + hi) * 0.5
					var q := o + d * m
					if q.y <= ground(q.x, q.z):
						hi = m
					else:
						lo = m
				return o + d * hi
		prev = t
		t += 1.0 + t * 0.02
	return Vector3.INF


## 点中了什么：raid / orb / building / disciple
func pick_at(pos: Vector2) -> Dictionary:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return {}
	if raid != null and raid.screen_hit(cam, pos):
		return {"kind": "raid"}
	for id in _orb_points:
		if not cam.is_position_behind(_orb_points[id]) and cam.unproject_position(_orb_points[id]).distance_to(pos) < 38:
			return {"kind": "orb", "id": id}
	# 弟子：离手指 30 像素内最近的
	var best_d := 30.0
	var best_seed := -INF
	if anim != null:
		for dd in runtime.state["disciples"]:
			if dd.get("away", false):
				continue
			var p: Vector3 = anim.pos_of(float(dd["seed"]))
			if p == Vector3.INF or cam.is_position_behind(p + Vector3.UP):
				continue
			var sd := cam.unproject_position(p + Vector3.UP * 0.9).distance_to(pos)
			if sd < best_d:
				best_d = sd
				best_seed = float(dd["seed"])
	# v113：有名有姓的人物（长老、岛上访客、云下官道上赶路的州中人物）
	var best_npc := ""
	var npc_d := 30.0
	for np in npc_points():
		var q: Vector3 = np[1]
		if cam.is_position_behind(q):
			continue
		var nd := cam.unproject_position(q).distance_to(pos)
		if nd < npc_d and nd < best_d:
			npc_d = nd
			best_npc = str(np[0])
	# 建筑：先看手指下的岛面落在哪座建筑的占地里，再退回到屏幕距离
	var g := screen_to_ground(pos)
	if g != Vector3.INF:
		var tile := Vector2i(int(floor(g.x / 2.0 + 0.5)), int(floor(g.z / 2.0 + 0.5)))
		for b in runtime.state["buildings"]:
			var sz: int = int(runtime.sim.B[b["type"]]["s"])
			if tile.x >= int(b["x"]) and tile.x < int(b["x"]) + sz and tile.y >= int(b["z"]) and tile.y < int(b["z"]) + sz:
				# 手指落在建筑占地里：人物要点得很准才算点人（长老就站在殿门口）
				if best_npc != "" and npc_d < 12.0:
					return {"kind": "npc", "key": best_npc}
				if best_seed != -INF and best_d < 18.0:
					return {"kind": "disciple", "seed": best_seed}
				return {"kind": "building", "id": int(b["id"])}
	if best_npc != "":
		return {"kind": "npc", "key": best_npc}
	if best_seed != -INF:
		return {"kind": "disciple", "seed": best_seed}
	var closest := -1
	var distance := 46.0
	for id in _points:
		var p: Vector3 = _points[id]
		if cam.is_position_behind(p):
			continue
		var cur := cam.unproject_position(p).distance_to(pos)
		if cur < distance:
			distance = cur
			closest = id
	if closest >= 0:
		return {"kind": "building", "id": closest}
	return {}


## v113：可点的人物 [key, 头顶附近的世界坐标]。key：elder:<岗位>、州中人物 id、使团 f<势力>
func npc_points() -> Array:
	var out: Array = []
	if elders != null:
		for i in elders.elders.size():
			var e: Dictionary = elders.elders[i]
			if not e.is_empty() and is_instance_valid(e["node"]):
				out.append(["elder:%d" % i, (e["node"] as Node3D).global_position + Vector3.UP * 0.9])
	var L: MainlandLife = mainland.life if mainland != null else null
	if L != null:
		for k in L.guest_pts:
			out.append([str(k), L.to_global(L.guest_pts[k]) + Vector3.UP * 0.9])
		if mview != null and mview.viewing:
			for k in L.trav_pts:
				out.append([str(k), L.to_global(L.trav_pts[k]) + Vector3.UP * 3.0])
	return out


## v113：人物 key 的当前位置（跟随镜头用），找不到返回 INF
func npc_pos(key: String) -> Vector3:
	for np in npc_points():
		if str(np[0]) == key:
			return (np[1] as Vector3) - Vector3.UP * 0.9
	return Vector3.INF


func has_building(id: int) -> bool:
	return _bld_nodes.has(id)


## 建筑中心、半径、高度（选中光圈 / 菜单定位用）
func building_info(id: int) -> Dictionary:
	var b := runtime.actions.find_building(id)
	if b.is_empty() or not _bld_nodes.has(id):
		return {"pos": Vector3.ZERO, "r": 1.0, "h": 2.0}
	var mi: MeshInstance3D = _bld_nodes[id][0]
	var s := float(runtime.sim.B[b["type"]]["s"])
	var h := 3.0
	if is_instance_valid(mi) and mi.mesh != null:
		h = mi.mesh.get_aabb().size.y * mi.transform.basis.get_scale().y
	var m: Node3D = _bld_nodes[id][1]
	return {"pos": m.position, "r": s * 1.15 + 0.4, "h": clampf(h, 1.5, 14.0)}


## 某种建筑的模型和局部变换（虚影用），和正式摆放一致
## R6：用自制树模型的建筑（灵林 = 绿树，灵树 = 花树）；其余返回 -1
static func flora_kind(kind: String) -> int:
	match kind:
		"wood": return Flora.GREEN
		"tree": return Flora.BLOSSOM
	return -1


## v77/v78：建筑外观轮换。返回 GlbKit 模型名，空串则用程序化模型。
## 同类建筑按编号在几种样式间轮换；"sh:" 开头的是 Seahill 五时代模型，等级越高时代越新（木构灰瓦 → 琉璃金顶）。
const VAR_W := 1.9
const VARIANTS := {
	# v81：每类再加款式（同类建筑按编号轮换）
	# v96：有实景模型的种类不再用程序化方块模型（去掉 ""），并加入第三批写实殿宇 / 佛塔
	# 重制 M2：弟子舍改用自制三款（ArchGen dorm0..2，按编号轮换，见 arch_kind），不再走实景轮换
	"shanmen": ["g_paifang", "vn_painted-memorial-archway", "x_archway", "vn_city-gate-tower"],
	"library": ["sh:academy", "g_estate", "g_temple"],
	# 重制 M2：坊市改用自制三款（ArchGen market0..2，按编号轮换）
	"bell": ["vn_drum-tower", "sh:watch_tower"],
	"lingguan": ["g_imperial", "sh:temple", "vn_hexagonal-garden-pavilion"],
	"chuangong": ["sh:academy", "g_temple", "g_estate"],
	"merit": ["g_temple", "sh:temple"],
	"law": ["sh:barracks", "g_imperial", "g_tower"],
	"ancestor": ["g_pagoda", "sh:temple"],
	"train": ["sh:archery_range"],
	"beast": ["sh:stable"],
	"cave": ["vn_loess-cave-dwelling"],
	"mine": ["sh:mining_camp"],
	"forge": ["sh:siege_workshop"],
	"alchemy": ["vn_hexagonal-garden-pavilion"],
	# v97：法阵类、莲池、石灯也换成实景模型
	"crystal": ["x_crystal"],
	"resonance": ["x_armillary"],
	"pillar": ["x_pillar"],
	"tele": ["x_portal"],
	"array": ["x_rune"],
	"mystic": ["x_arch"],
	"lamp": ["x_lantern"],
	"pond": ["x_pond"],
	# v98
	"gate": ["x_ascend"],
	"shield": ["x_shield"],
	"field": ["x_field"],
}
## v79：建筑周边摆件（CC0 宫苑摆件包）。每项 [模型, 宽(米), 横向偏移, 前后偏移, 朝向角]；
## 偏移以建筑半边长为单位，1 = 占地边缘，略大于 1 = 摆在门前 / 屋角外；随建筑朝向转。
const PROPS := {
	"hall": [["sf_komainu", 2.0, 0.0, 1.22, 0.0], ["cz_bronze_tripod_cauldron", 0.9, -1.25, 1.2, 0.0], ["cz_stone_incense_burner", 0.55, 1.25, 1.2, 0.0]],
	"shanmen": [["sf_komainu", 2.1, 0.0, 1.25, 0.0], ["cz_ceremonial_banner_pole", 0.6, -1.25, 0.9, 0.0], ["cz_ceremonial_banner_pole", 0.6, 1.25, 0.9, 0.0]],
	"ancestor": [["cz_stone_incense_burner", 0.6, 0.0, 1.3, 0.0], ["cz_standing_garden_lantern", 0.4, -1.2, 1.15, 0.0], ["cz_standing_garden_lantern", 0.4, 1.2, 1.15, 0.0]],
	"lingguan": [["cz_standing_garden_lantern", 0.4, -1.2, 1.15, 0.0], ["cz_standing_garden_lantern", 0.4, 1.2, 1.15, 0.0]],
	"chuangong": [["cz_standing_garden_lantern", 0.4, -1.2, 1.15, 0.0], ["cz_standing_garden_lantern", 0.4, 1.2, 1.15, 0.0]],
	"merit": [["cz_standing_garden_lantern", 0.4, -1.2, 1.15, 0.0], ["cz_standing_garden_lantern", 0.4, 1.2, 1.15, 0.0]],
	"law": [["cz_standing_garden_lantern", 0.4, -1.2, 1.15, 0.0], ["cz_standing_garden_lantern", 0.4, 1.2, 1.15, 0.0]],
	"library": [["cz_bonsai_in_glazed_pot", 0.45, -1.2, 1.15, 0.0], ["cz_scholars_stone", 0.9, 1.25, -0.9, 0.0]],
	"bell": [["cz_bronze_bell_on_frame", 1.4, 1.3, 0.0, 90.0]],
	"train": [["cz_training_dummy", 0.6, -1.2, 1.2, 0.0], ["cz_polearm_weapon_rack", 1.2, 1.3, 0.0, 90.0]],
	"arena": [["cz_ceremonial_drum_on_stand", 1.0, -1.15, 1.15, 30.0], ["cz_pennant_pair_on_poles", 1.0, 1.15, 1.15, 0.0]],
	"alchemy": [["cz_bronze_tripod_cauldron", 0.8, 1.25, 1.15, 0.0]],
	"cave": [["cz_bamboo_clump", 1.0, 1.25, 0.4, 0.0]],
	"beast": [["cz_bamboo_clump", 1.0, -1.25, -1.0, 0.0]],
	"pond": [["cz_garden_stone_bench", 1.0, 1.2, 1.15, 0.0]],
}
## 弟子舍按编号轮换：井 / 盆景 / 石凳 / 什么都不放（低面数梅树、假山和写实场景不搭，不用）
const DORM_PROPS := [[["cz_courtyard_well", 1.4, 1.25, 0.9, 90.0]], [["cz_bonsai_in_glazed_pot", 0.45, -1.2, 1.1, 0.0]], [["cz_garden_stone_bench", 1.0, 0.0, 1.2, 0.0]], []]


static func props_for(kind: String, id: int) -> Array:
	if kind == "dorm":
		return DORM_PROPS[absi(id) % DORM_PROPS.size()]
	return PROPS.get(kind, [])


func _add_props(marker: Node3D, kind: String, id: int, half: float, rot_deg: float) -> void:
	var bs := Basis(Vector3.UP, deg_to_rad(rot_deg))
	for e in props_for(kind, id):
		var pk: String = e[0]
		if not GlbKit.has(pk):
			continue
		var mi := MeshInstance3D.new()
		mi.name = "Prop_" + pk.substr(3)
		mi.mesh = GlbKit.mesh(pk)
		var lp := bs * Vector3(float(e[2]) * half, 0.0, float(e[3]) * half)
		var wp := marker.position + lp
		lp.y = ground(wp.x, wp.z) - marker.position.y
		mi.transform = Transform3D(Basis(Vector3.UP, deg_to_rad(rot_deg + float(e[4]))).scaled(Vector3.ONE * float(e[1])), lp)
		marker.add_child(mi)


## v98：一级起就用砖木瓦房（第 2 款），不再用茅草木屋（第 1 款）；之后每两级换一款
static func age_of(lvl: int) -> int:
	return clampi((lvl + 1) / 2 + 1, 2, 5)

## 重制 M2：程序化模型的款式名。弟子舍三款按编号轮换，其他种类原样
static func arch_kind(kind: String, id: int) -> String:
	if kind == "dorm" or kind == "market":
		return "%s%d" % [kind, absi(id) % 3 if id >= 0 else 0]
	return kind


static func variant_of(kind: String, lvl: int, id: int) -> String:
	var g := ""
	if kind == "hall":
		var t := ArchGen.tier_of(lvl)
		# 重制 M1-C：主殿改用自制分模块殿宇（ArchGen._k_hall 三档），建造预览 mesh_for 与落地实体同一路径
		return ""
	elif VARIANTS.has(kind):
		var v: Array = VARIANTS[kind]
		g = v[absi(id) % v.size()]
		if g.begins_with("sh:"):
			var a := age_of(lvl)
			while a > 1 and not GlbKit.has("sh_%s_age%d" % [g.substr(3), a]):
				a -= 1
			g = "sh_%s_age%d" % [g.substr(3), a]
	return g if g != "" and GlbKit.has(g) else ""


## 重制 M2：建造 / 搬迁虚影与落成实体同模。id 给出时（新建用 nextId，搬迁用原 id）按同一轮换规则选实景模型。
func mesh_for(kind: String, lvl: int, id := -1) -> Dictionary:
	if id >= 0:
		var gk := variant_of(kind, lvl, id)
		if gk != "" and flora_kind(kind) < 0:
			var def0: Dictionary = runtime.sim.B[kind]
			var kw := float(def0["s"]) * VAR_W * (1.0 + 0.08 * (float(lvl) - 1.0))
			return {"mesh": GlbKit.mesh(gk), "xf": Transform3D(Basis().scaled(Vector3.ONE * kw), Vector3.ZERO)}
	var fk := flora_kind(kind)
	if fk >= 0:
		var kf := 0.92 * (1.0 + 0.08 * (float(lvl) - 1.0))
		return {"mesh": Flora.tree_mesh(fk, 0), "xf": Transform3D(Basis().scaled(Vector3.ONE * kf), Vector3.ZERO)}
	if ArchGen.has(kind):
		var k := 1.0 + 0.08 * (float(lvl) - 1.0)
		return {"mesh": ArchGen.mesh(arch_kind(kind, id), ArchGen.tier_of(lvl)), "xf": Transform3D(Basis().scaled(Vector3.ONE * k), Vector3.ZERO)}
	var model: String = MODELS.get(kind, "hall_small")
	var def: Dictionary = runtime.sim.B[kind]
	var size: float = float(def["s"]) * 1.9 * (1 + 0.08 * (lvl - 1))
	return {"mesh": Prefab.get_mesh(model), "xf": Prefab.place(model, size, Vector3.ZERO, 0.0, true)}


func set_building_hidden(id: int, h: bool) -> void:
	if _bld_nodes.has(id) and is_instance_valid(_bld_nodes[id][0]):
		(_bld_nodes[id][0] as Node3D).visible = not h


## 升级时建筑“弹”一下
func pulse_building(id: int) -> void:
	if not _bld_nodes.has(id):
		return
	var mi: Node3D = _bld_nodes[id][0]
	if is_instance_valid(mi):
		_pop_in(mi, true)


## 新建筑落下：从高处压下来、回弹；已有建筑（升级/搬迁）只回弹
func _pop_in(n: Node3D, existed: bool) -> void:
	var base := n.transform
	var sc := base.basis.get_scale()
	var rot := base.basis.orthonormalized()
	if existed:
		var tw := n.create_tween()
		tw.tween_method(func(k: float) -> void:
			var sy := 1.0 + sin(k * PI * 2.0) * 0.12 * (1.0 - k)
			var sxz := 1.0 - sin(k * PI * 2.0) * 0.06 * (1.0 - k)
			n.transform = Transform3D(rot.scaled(Vector3(sc.x * sxz, sc.y * sy, sc.z * sxz)), base.origin), 0.0, 1.0, 0.5)
		return
	var tw2 := n.create_tween()
	tw2.tween_method(func(k: float) -> void:
		var e := 1.0 - pow(1.0 - minf(k / 0.55, 1.0), 3.0)
		var drop := (1.0 - e) * 6.0
		var w := maxf(0.0, (k - 0.55) / 0.45)
		var sy := 1.0 - sin(w * PI) * 0.18 * (1.0 - w * 0.5)
		var sxz := 1.0 + sin(w * PI) * 0.1 * (1.0 - w * 0.5)
		var grow := lerpf(0.3, 1.0, e)
		n.transform = Transform3D(rot.scaled(Vector3(sc.x * sxz * grow, sc.y * sy * grow, sc.z * sxz * grow)), base.origin + Vector3.UP * drop), 0.0, 1.0, 0.7)


# ---------------------------------------------------------------- R2 土路 ----
const PATH_RECT := Vector4(-160.0, -160.0, 320.0, 320.0)
const PATH_RES := 256
var path_mask_tex: ImageTexture
var _path_img: Image


func _stamp(img: Image, wx: float, wz: float, r: float, v: float) -> void:
	var k := PATH_RES / PATH_RECT.z
	var cx := (wx - PATH_RECT.x) * k
	var cz := (wz - PATH_RECT.y) * k
	var rp := r * k
	for y in range(maxi(0, int(cz - rp - 1)), mini(PATH_RES, int(cz + rp + 2))):
		for x in range(maxi(0, int(cx - rp - 1)), mini(PATH_RES, int(cx + rp + 2))):
			var d := Vector2(x + 0.5 - cx, y + 0.5 - cz).length() / maxf(rp, 0.001)
			if d < 1.0:
				var a := v * (1.0 - smoothstep(0.55, 1.0, d))
				var old := img.get_pixel(x, y).r
				if a > old:
					img.set_pixel(x, y, Color(a, a, a))


## 建筑四周一圈土地 + 每座建筑到大殿的小路
func _build_path_mask() -> void:
	if _path_img == null:
		_path_img = Image.create_empty(PATH_RES, PATH_RES, false, Image.FORMAT_L8)
	_path_img.fill(Color(0, 0, 0))
	var hall_c := Vector3.INF
	var centers: Array = []
	for b in runtime.state["buildings"]:
		var s := float(runtime.sim.B[b["type"]]["s"])
		var c := Vector3((float(b["x"]) + (s - 1.0) * 0.5) * 2.0, 0.0, (float(b["z"]) + (s - 1.0) * 0.5) * 2.0)
		if b["type"] == "hall":
			hall_c = c
		centers.append([c, s])
		if b["type"] == "hall":
			# 重制 M1-D：主殿自带石台基，不再垫一整块方石板；改为门前石道——门口舒展、往外收窄并顺势转折
			var fw := Basis(Vector3.UP, deg_to_rad(float(b.get("rot", 0)) * 90.0))
			var n := 14
			for i in n:
				var t := float(i) / float(n - 1)
				var along := s + 0.4 + t * 6.5
				var bend := sin(t * PI * 0.9) * 1.1
				var q: Vector3 = c + fw * Vector3(bend, 0, along)
				_stamp(_path_img, q.x, q.z, lerpf(1.7, 0.75, sqrt(t)), 0.9)
			continue
		# 占地一圈：几个圆盖住方形；半径按编号略有出入，边缘不成规则方块
		var bid := int(b["id"])
		for ox in [-0.5, 0.5]:
			for oz in [-0.5, 0.5]:
				var jr := 0.82 + 0.3 * fposmod(sin(float(bid) * 12.9898 + ox * 7.1 + oz * 3.7) * 43758.5453, 1.0)
				_stamp(_path_img, c.x + ox * s * 1.2, c.z + oz * s * 1.2, s * 0.95 * jr, 0.95)
	if hall_c != Vector3.INF:
		for e in centers:
			var c: Vector3 = e[0]
			if c == hall_c:
				continue
			var d := hall_c.distance_to(c)
			if d > 36.0:
				continue
			var steps := int(d / 0.8) + 1
			for i in steps + 1:
				var t := float(i) / float(steps)
				var p := c.lerp(hall_c, t)
				# 微微弯一点
				var side := Vector3(-(hall_c.z - c.z), 0, hall_c.x - c.x).normalized() * sin(t * PI) * 1.2
				_stamp(_path_img, p.x + side.x, p.z + side.z, 0.85, 0.8)
	if path_mask_tex == null:
		path_mask_tex = ImageTexture.create_from_image(_path_img)
	else:
		path_mask_tex.update(_path_img)
	DetailMat.set_path_mask(path_mask_tex, PATH_RECT)


func path_at(x: float, z: float) -> float:
	if _path_img == null:
		return 0.0
	var px := int((x - PATH_RECT.x) / PATH_RECT.z * PATH_RES)
	var pz := int((z - PATH_RECT.y) / PATH_RECT.w * PATH_RES)
	if px < 0 or pz < 0 or px >= PATH_RES or pz >= PATH_RES:
		return 0.0
	return _path_img.get_pixel(px, pz).r
