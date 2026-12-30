class_name SectInteract
extends Node3D
## R1 场景交互层（宗门）：统一接收触摸 / 鼠标，分给镜头、建筑、弟子、虚影摆放。
## · 单击建筑：选中光圈 + 场景内环形菜单（升级 / 搬迁 / 详情 / 拆除）
## · 单击弟子：镜头跟随，顶部出现跟随条
## · 双击地面：镜头飞过去拉近；再双击拉回
## · 长按建筑：进入搬迁（虚影跟手）
## · 建造栏选卡：虚影出现在画面中央，拖动虚影换位置，按“建造”落下
## · 建造 / 搬迁 / 拆除后 12 秒内可撤销

signal placed(kind: String, tile: Vector2i)

const TAP_PX := 14.0
const LONG_SEC := 0.5
const DOUBLE_SEC := 0.32
const GHOST_GRAB_PX := 90.0

var sect: Node3D
var runtime: GameRuntime
var ui: GameUI
var cam: Orbit

# 手势
var _down := false
var _down_pos := Vector2.ZERO
var _down_ms := 0
var _moved := false
var _long_done := false
var _touch_n := 0
var _last_tap_ms := -10000
var _last_tap_pos := Vector2(-999, -999)
var _drag_ghost := false

# 选中 / 跟随
var selected_id := -1
var follow_seed := -INF
var follow_npc := ""              # v113：跟随的有名人物（elder:<i> / 州中人物 id / 使团 f<i>）
var follow_talk := ""             # 该人物在交谈页的 id，空则不能谈
var follow_roster: Button
var follow_talk_btn: Button
var _ring: MeshInstance3D

# 摆放
var mode := ""                     # "" / "place" / "move"
var place_kind := ""
var move_id := -1
var ghost_tile := Vector2i.ZERO
var ghost_rot := 0
var ghost_ok := false
var ghost_reason := ""
var _ghost: Node3D
var _ghost_mesh: MeshInstance3D
var _foot: MeshInstance3D
var _ghost_mat: StandardMaterial3D
var _foot_mat: StandardMaterial3D
var _beam_mat: StandardMaterial3D
var _bounce := 0.0

# 界面
var overlay: Control
var menu: Control
var menu_title: Label
var menu_btns: Dictionary = {}
var place_bar: PanelContainer
var place_label: Label
var place_ok_btn: Button
var follow_bar: PanelContainer
var follow_label: Label
# v62+：点弟子看详情（跟随时的弟子卡）
var follow_por: TextureRect
var follow_info: Label
var follow_xp: ProgressBar
var follow_traits: Label
var follow_promote: Button
var _card_tick := 0.0
var undo_bar: PanelContainer
var undo_label: Label
var _layer: CanvasLayer


func _ready() -> void:
	cam = sect.get_viewport().get_camera_3d() as Orbit
	if cam != null:
		cam.external_input = true
	_build_ring()
	_build_ui()


# ------------------------------------------------------------------ 输入 ----
func _unhandled_input(ev: InputEvent) -> void:
	# v116：开启「触摸模拟鼠标」后，同一下触摸会再来一条模拟鼠标事件（device = -1）；场景输入只认真实触摸，避免点两次
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
		return
	if ev is InputEventScreenTouch:
		var t: InputEventScreenTouch = ev
		_touch_n = maxi(0, _touch_n + (1 if t.pressed else -1))
		if t.index == 0:
			if t.pressed:
				_press(t.position)
			else:
				_release(t.position)
		if not _drag_ghost and cam != null:
			cam.handle(ev)
		if t.pressed and t.index > 0:
			_moved = true
	elif ev is InputEventScreenDrag:
		var d: InputEventScreenDrag = ev
		if d.index == 0:
			_drag(d.position)
		if not _drag_ghost and cam != null:
			cam.handle(ev)
	elif ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		if mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press(mb.position)
			else:
				_release(mb.position)
		if not _drag_ghost and cam != null:
			cam.handle(ev)
	elif ev is InputEventMouseMotion:
		var mm: InputEventMouseMotion = ev
		if mm.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag(mm.position)
		if not _drag_ghost and cam != null:
			cam.handle(ev)
	elif cam != null:
		cam.handle(ev)


func _press(pos: Vector2) -> void:
	_down = true
	_down_pos = pos
	_down_ms = Time.get_ticks_msec()
	_moved = false
	_long_done = false
	_drag_ghost = false
	if mode != "" and _ghost != null and cam != null:
		var gp := _ghost.global_position + Vector3.UP * 1.5
		if not cam.is_position_behind(gp) and cam.unproject_position(gp).distance_to(pos) < GHOST_GRAB_PX:
			_drag_ghost = true


func _drag(pos: Vector2) -> void:
	if not _down:
		return
	if pos.distance_to(_down_pos) > TAP_PX:
		_moved = true
	if _drag_ghost:
		var g: Vector3 = sect.screen_to_ground(pos + Vector2(0, -40))
		if g != Vector3.INF:
			_set_ghost_tile(_tile_for(g, _kind_size()))


func _release(pos: Vector2) -> void:
	if not _down:
		return
	_down = false
	if _drag_ghost:
		_drag_ghost = false
		return
	if _moved or _long_done or _touch_n > 0:
		return
	var now := Time.get_ticks_msec()
	if now - _last_tap_ms < DOUBLE_SEC * 1000.0 and pos.distance_to(_last_tap_pos) < 50.0:
		_last_tap_ms = -10000
		_double_tap(pos)
		return
	_last_tap_ms = now
	_last_tap_pos = pos
	tap(pos)


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("交互", _p0)


func _process_body(delta: float) -> void:
	if _down and not _moved and not _long_done and _touch_n <= 1 and (Time.get_ticks_msec() - _down_ms) > LONG_SEC * 1000.0:
		_long_done = true
		long_press(_down_pos)
	_update_ring(delta)
	_update_ghost(delta)
	if follow_npc != "" and sect.npc_pos(follow_npc) == Vector3.INF:
		stop_follow()
	_update_ui()


# ------------------------------------------------------------------ 动作 ----
func tap(pos: Vector2) -> void:
	# R4：守山时点屏就是出剑
	var df: Variant = sect.get("defense")
	if df != null and (df as SectDefense).active:
		(df as SectDefense).tap(pos)
		return
	if mode != "":
		# 摆放中：点地面直接把虚影移过去
		var g: Vector3 = sect.screen_to_ground(pos)
		if g != Vector3.INF:
			_set_ghost_tile(_tile_for(g, _kind_size()))
		return
	var hit := pick(pos)
	match hit.get("kind", ""):
		"raid", "orb":
			sect.handle_tap(pos)
			_close_menu()
		"building":
			select_building(int(hit["id"]))
			tap_crystal(int(hit["id"]))
		"disciple":
			start_follow(float(hit["seed"]))
		"npc":
			start_follow_npc(str(hit["key"]))
		_:
			_close_menu()
			stop_follow()


func _double_tap(pos: Vector2) -> void:
	if mode != "" or cam == null:
		return
	var g: Vector3 = sect.screen_to_ground(pos)
	if g == Vector3.INF:
		return
	_vibrate(12)
	if cam.goal_dist() < 34.0 and cam.goal_target().distance_to(g) < 8.0:
		cam.focus_at(g, 60.0)
	else:
		cam.focus_at(g, 26.0)


func long_press(pos: Vector2) -> void:
	if mode != "":
		return
	var hit := pick(pos)
	if hit.get("kind", "") == "building":
		_vibrate(30)
		begin_move(int(hit["id"]))
	elif hit.get("kind", "") == "disciple":
		_vibrate(20)
		start_follow(float(hit["seed"]))
	elif hit.get("kind", "") == "npc":
		_vibrate(20)
		start_follow_npc(str(hit["key"]))


## 屏幕点 → 命中什么（灵兽、灵光、建筑、弟子）
func pick(pos: Vector2) -> Dictionary:
	if cam == null:
		return {}
	var r: Dictionary = sect.pick_at(pos)
	if not r.is_empty():
		return r
	return {}


# ------------------------------------------------------------- 选中 / 菜单 ----
func select_building(id: int) -> void:
	stop_follow()
	selected_id = id
	_bounce = 1.0
	_vibrate(10)
	var b: Dictionary = runtime.actions.find_building(id)
	if b.is_empty():
		_close_menu()
		return
	var def: Dictionary = runtime.sim.B[b["type"]]
	menu_title.text = "%s · %d 级" % [str(def["name"]), int(b["lvl"])]
	var up: Dictionary = runtime.sim.up_cost(b["type"], b["lvl"])
	var maxed: bool = int(b["lvl"]) >= SectSim.MAXLVL
	(menu_btns["upgrade"] as Button).text = "升级\n" + ("已满级" if maxed else _cost_short(up))
	(menu_btns["upgrade"] as Button).disabled = maxed or not runtime.sim.can_pay(up)
	(menu_btns["demolish"] as Button).visible = b["type"] != "hall"
	menu.visible = true
	menu.scale = Vector2(0.6, 0.6)
	menu.modulate.a = 0.0
	var tw := menu.create_tween().set_parallel(true).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tw.tween_property(menu, "scale", Vector2.ONE, 0.22)
	tw.tween_property(menu, "modulate:a", 1.0, 0.15)


func _close_menu() -> void:
	selected_id = -1
	if menu != null:
		menu.visible = false


func _menu_action(key: String) -> void:
	var id := selected_id
	if id < 0:
		return
	match key:
		"upgrade":
			_exec("upgrade", {"id": id})
			select_building(id)
			sect.pulse_building(id)
		"move":
			_close_menu()
			begin_move(id)
		"detail":
			_close_menu()
			var b: Dictionary = runtime.actions.find_building(id)
			if ui != null and not b.is_empty():
				ui.focused_building = id
				ui.selected_tile = Vector2i(b["x"], b["z"])
				ui.selected_kind = b["type"]
				ui.selected_island = runtime.sim.isl_of(b)
				ui.open_page("build")
		"demolish":
			_close_menu()
			_exec("demolish", {"id": id})


func _exec(id: String, p: Dictionary) -> Dictionary:
	if ui != null:
		return ui.execute(id, p)
	var r: Dictionary = GameCommands.new(runtime).run(id, p)
	sect.refresh_state()
	return r


# ------------------------------------------------------------------ 跟随 ----
func start_follow(seed: float) -> void:
	_close_menu()
	follow_npc = ""
	follow_seed = seed
	if cam != null:
		cam.follow = func() -> Vector3: return sect.anim.pos_of(follow_seed) if sect.anim != null else Vector3.INF
		if cam.goal_dist() > 40.0:
			cam.set_goal(null, 30.0)
	refresh_card()


## v113：点有名人物：镜头跟着他，弹人物卡
func start_follow_npc(key: String) -> void:
	_close_menu()
	follow_seed = -INF
	follow_npc = key
	if cam != null:
		cam.follow = func() -> Vector3: return sect.npc_pos(follow_npc) if follow_npc != "" else Vector3.INF
		var far: bool = not key.begins_with("elder:") and sect.mainland != null and sect.mainland.life != null and sect.mainland.life.trav_pts.has(key)
		if far:
			cam.set_goal(null, 70.0)
		elif cam.goal_dist() > 40.0:
			cam.set_goal(null, 30.0)
	refresh_card()


## 人物卡内容：[名字, 身份一行, 详情一行, 交谈 id]
func npc_card(key: String) -> Array:
	var ai: AiController = runtime.ai if runtime.get("ai") != null else null
	if key.begins_with("elder:"):
		var i := int(key.substr(6))
		var post: Dictionary = SectElders.POSTS[clampi(i, 0, SectElders.POSTS.size() - 1)]
		var where: String = {"hall": "大殿", "chuangong": "传功殿", "law": "执法堂"}.get(str(post["t"]), "")
		var nm := str(post["name"])
		var tid := ""
		if str(post["t"]) == "chuangong" and ai != null:
			var n0: Variant = ai.npc_of("elder")
			if n0 is Dictionary:
				nm = str(n0["name"])
				tid = "elder"
		return [nm, "浮空仙门 · 长老 · 驻守%s" % where, "平日抱臂立于殿前；弟子突破时就近施法护法，突破第四境以上三位长老一同护法。", tid]
	if key.begins_with("f") and key.substr(1).is_valid_int() and runtime.world != null:
		var f := int(key.substr(1))
		var F: Dictionary = runtime.world.defs["FAC"][f]
		var rel := int(runtime.world.relation(f, "P"))
		var tr: Dictionary = runtime.world.defs["TRAIT"].get(str(F["trait"]), {})
		return ["%s·%s" % [str(F["title"]), str(F["leader"])], "%s来访使团 · %s" % [str(F["name"]), str(runtime.world.defs["CAMP"].get(str(F["camp"]), ""))],
			"性情%s · 志在%s · 与本宗好感 %d" % [str(tr.get("n", "")), str(F["goal"]), rel], key]
	var R: Realms = runtime.realms
	if R != null and (R.st()["npcs"] as Dictionary).has(key):
		var n: Dictionary = R.npc(key)
		var traits: Array = []
		for t in n.get("tr", []):
			traits.append(str(Realms.TRAITS.get(str(t), {}).get("n", t)))
		var st := ""
		if int(n.get("go", -1)) >= 0:
			st = "正从%s赶往%s" % [R.reg_name(int(n["r"])), R.reg_name(int(n["go"]))]
		elif sect.mainland != null and sect.mainland.life != null and sect.mainland.life.guest_pts.has(key):
			st = "登门拜访本宗"
		else:
			st = "身在%s" % R.reg_name(int(n["r"]))
		return [R.full_name(n), "%s · %s" % [str(n.get("org", "")), st],
			"性格：%s · 对本宗好感 %d" % ["、".join(PackedStringArray(traits)) if not traits.is_empty() else "寻常", int(n.get("fav", 0))], key]
	return ["", "", "", ""]


func talk_followed() -> void:
	if follow_talk == "" or ui == null:
		return
	ui.talk_target = follow_talk
	ui.open_page("talk")


const RANKS := ["杂役", "外门", "内门", "真传"]
const REALMS := ["炼气", "筑基", "金丹", "元婴", "化神", "渡劫"]


func disciple_index(seed: float) -> int:
	var ds: Array = runtime.state["disciples"]
	for i in ds.size():
		if float(ds[i]["seed"]) == seed:
			return i
	return -1


## 弟子卡：名字、身份、境界、修为进度、在做什么、资质、性情志向、晋升
func refresh_card() -> void:
	if follow_label == null:
		return
	if follow_npc != "":
		var cd := npc_card(follow_npc)
		follow_label.text = GameUI.plain(str(cd[0]))
		follow_info.text = GameUI.plain(str(cd[1]))
		follow_traits.text = GameUI.plain(str(cd[2]))
		follow_talk = str(cd[3])
		follow_xp.visible = false
		follow_promote.visible = false
		follow_roster.visible = false
		follow_talk_btn.visible = follow_talk != ""
		follow_por.texture = ArtKit.face(follow_npc)   # v120 长老、势力首领有立绘头像
		follow_por.visible = follow_por.texture != null
		return
	follow_por.visible = true
	follow_roster.visible = true
	var d := _disciple(follow_seed)
	follow_talk = AiController.disciple_key(d) if not d.is_empty() else ""
	follow_talk_btn.visible = follow_talk != ""
	if d.is_empty():
		follow_label.text = "跟随弟子"
		follow_info.text = ""
		follow_traits.text = ""
		follow_xp.visible = false
		follow_promote.visible = false
		follow_por.texture = null
		return
	var rk := clampi(int(d.get("rank", 0)), 0, 3)
	var realm := clampi(int(d.get("realm", 0)), 0, 5)
	follow_label.text = str(d.get("name", "弟子"))
	var st: String = "外出" if d.get("away", false) else ("闭关 %.0f 秒" % float(d.get("secl", 0)) if float(d.get("secl", 0)) > 0 else str(Codex.JOBS.get(str(d.get("job", "")), str(d.get("job", "")))))
	follow_info.text = "%s · %s · %s" % [RANKS[rk], REALMS[realm], st]
	if realm < 5 and float(d.get("xp", 0)) >= float(SectSim.XP_NEED[realm]) and int(runtime.state["level"]) < SectSim.realm_gate(realm + 1) and not WorldExtended.JS_COMPAT:
		follow_info.text += " · 宗门 %d 阶方可突破%s" % [SectSim.realm_gate(realm + 1), REALMS[realm + 1]]
	var need: int = SectSim.XP_NEED[realm]
	follow_xp.visible = true
	follow_xp.max_value = maxf(1.0, float(need))
	follow_xp.value = float(d.get("xp", 0))
	follow_xp.tooltip_text = "修为 %.1f/%d" % [float(d.get("xp", 0)), need]
	var tr := "悟性 %d · 根骨 %d" % [int(d.get("comp", 0)), int(d.get("bone", 0))]
	if runtime.world != null:
		var pv: Dictionary = runtime.world.profile_view(d)
		tr += " · %s · 志向：%s" % [str(pv.get("pers", "")), str(pv.get("asp", ""))]
	follow_traits.text = GameUI.plain(tr)
	follow_por.texture = UiTheme.tex("res://art/ui/portraits/%s.png" % GameUI.portrait_key(d, rk))
	var i := disciple_index(follow_seed)
	var pr: Dictionary = runtime.actions.promotion(i) if i >= 0 else {}
	follow_promote.visible = not pr.is_empty()
	follow_promote.disabled = pr.is_empty() or not (bool(pr.get("ok", false)) and runtime.sim.can_pay(pr.get("cost", {})))


func promote_followed() -> void:
	var i := disciple_index(follow_seed)
	if i < 0:
		return
	var r := _exec("promote", {"index": i})
	if bool(r.get("ok", false)):
		_vibrate(20)
	refresh_card()


func open_roster() -> void:
	if ui != null:
		ui.open_page("disciples")


func stop_follow() -> void:
	follow_seed = -INF
	follow_npc = ""
	if cam != null:
		cam.follow = Callable()


func following() -> bool:
	return (follow_seed != -INF or follow_npc != "") and cam != null and cam.follow.is_valid()


func _disciple(seed: float) -> Dictionary:
	for d in runtime.state["disciples"]:
		if float(d["seed"]) == seed:
			return d
	return {}


# ------------------------------------------------------------------ 摆放 ----
func begin_place(kind: String) -> void:
	if not runtime.sim.B.has(kind):
		return
	if runtime.sim.B[kind].get("unique", false) and runtime.actions.count_building(kind) > 0:
		if ui != null and ui.hud != null:
			ui.hud.show_toast("%s只能建一座" % str(runtime.sim.B[kind]["name"]))
		return
	cancel_place()
	_close_menu()
	stop_follow()
	mode = "place"
	place_kind = kind
	move_id = -1
	ghost_rot = 0
	_make_ghost(kind, 1, int(runtime.state.get("nextId", -1)))
	var c: Vector3 = sect.screen_to_ground(sect.get_viewport().get_visible_rect().size * Vector2(0.5, 0.55))
	var t := _tile_for(c, _kind_size()) if c != Vector3.INF else Vector2i.ZERO
	_set_ghost_tile(_nearest_ok(t))
	if ui != null:
		ui.placing = true
		ui.close()


func begin_move(id: int) -> void:
	var b: Dictionary = runtime.actions.find_building(id)
	if b.is_empty():
		return
	cancel_place()
	_close_menu()
	stop_follow()
	mode = "move"
	move_id = id
	place_kind = b["type"]
	ghost_rot = int(b["rot"])
	_make_ghost(place_kind, int(b["lvl"]), id)
	sect.set_building_hidden(id, true)
	_set_ghost_tile(Vector2i(b["x"], b["z"]))
	if ui != null:
		ui.placing = true
		ui.close()


func rotate_ghost() -> void:
	ghost_rot = (ghost_rot + 1) % 4
	_bounce = 1.0
	_vibrate(8)
	_set_ghost_tile(ghost_tile)


func confirm_place() -> bool:
	if mode == "" or not ghost_ok:
		_vibrate(40)
		return false
	var r: Dictionary
	if mode == "place":
		r = _exec("place", {"kind": place_kind, "x": ghost_tile.x, "z": ghost_tile.y, "rot": ghost_rot})
	else:
		sect.set_building_hidden(move_id, false)
		r = _exec("move", {"id": move_id, "x": ghost_tile.x, "z": ghost_tile.y, "rot": ghost_rot})
	if r.get("ok", false):
		_vibrate(25)
		placed.emit(place_kind, ghost_tile)
		_end_place()
		return true
	return false


## v116：宗门场景被释放（切到九州 / 观摩）时，挂在 ui.root 上的 SceneOverlay 一并释放，
## 否则摆放条 / 菜单 / 跟随条会留在屏幕上、按钮失效，还会盖住新宗门的摆放条（云机实测）。
func _exit_tree() -> void:
	if overlay != null and is_instance_valid(overlay) and _layer == null:
		overlay.queue_free()
	overlay = null
	if ui != null and is_instance_valid(ui):
		ui.placing = false


func cancel_place() -> void:
	if mode == "move" and move_id >= 0:
		sect.set_building_hidden(move_id, false)
	_end_place()


func _end_place() -> void:
	mode = ""
	move_id = -1
	if _ghost != null:
		_ghost.queue_free()
		_ghost = null
	if ui != null:
		ui.placing = false
		if ui.hud != null:
			ui.hud.refresh()


func _kind_size() -> int:
	return int(runtime.sim.B[place_kind]["s"]) if runtime.sim.B.has(place_kind) else 1


func _tile_for(p: Vector3, s: int) -> Vector2i:
	return Vector2i(roundi(p.x / 2.0 - (s - 1) * 0.5), roundi(p.z / 2.0 - (s - 1) * 0.5))


func _check(t: Vector2i) -> String:
	if mode == "move":
		return runtime.actions.place_check(place_kind, t.x, t.y, move_id, false)
	return runtime.actions.place_check(place_kind, t.x, t.y)


## 从 t 起向外找第一个能放的格子（找不到就原地）
func _nearest_ok(t: Vector2i) -> Vector2i:
	for r in 9:
		for dx in range(-r, r + 1):
			for dz in range(-r, r + 1):
				if maxi(absi(dx), absi(dz)) != r:
					continue
				var c := t + Vector2i(dx, dz)
				var why := _check(c)
				if why == "" or why == "资源不足":
					return c
	return t


func _set_ghost_tile(t: Vector2i) -> void:
	if t != ghost_tile:
		_bounce = maxf(_bounce, 0.6)
		if mode != "":
			_vibrate(6)
	ghost_tile = t
	ghost_reason = _check(t)
	ghost_ok = ghost_reason == ""
	if _ghost == null:
		return
	var s := _kind_size()
	var x := (t.x + (s - 1) * 0.5) * 2.0
	var z := (t.y + (s - 1) * 0.5) * 2.0
	var y: float = sect.ground(x, z)
	_ghost.position = Vector3(x, y, z)
	_ghost.rotation = Vector3(0, deg_to_rad(ghost_rot * 90.0), 0)
	var col := Color(0.35, 1.0, 0.6) if ghost_ok else Color(1.0, 0.32, 0.25)
	_ghost_mat.albedo_color = Color(col.r, col.g, col.b, 0.5)
	_ghost_mat.emission = col * 0.45
	_foot_mat.albedo_color = Color(col.r, col.g, col.b, 0.7)
	_beam_mat.albedo_color = Color(col.r, col.g, col.b, 0.3)


func _make_ghost(kind: String, lvl: int, id := -1) -> void:
	_ghost = Node3D.new()
	_ghost.name = "PlaceGhost"
	sect.add_child(_ghost)
	_ghost_mesh = MeshInstance3D.new()
	_ghost_mesh.name = "GhostMesh"
	var m: Dictionary = sect.mesh_for(kind, lvl, id)
	_ghost_mesh.mesh = m["mesh"]
	_ghost_mesh.transform = m["xf"]
	_ghost_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost_mat = StandardMaterial3D.new()
	_ghost_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_ghost_mat.emission_enabled = true
	_ghost_mat.no_depth_test = true
	_ghost_mat.render_priority = 3
	_ghost_mat.cull_mode = BaseMaterial3D.CULL_BACK
	_ghost_mesh.material_override = _ghost_mat
	_ghost.add_child(_ghost_mesh)
	var s := float(runtime.sim.B[kind]["s"])
	var pm := PlaneMesh.new()
	pm.size = Vector2(s * 2.0 - 0.15, s * 2.0 - 0.15)
	_foot = MeshInstance3D.new()
	_foot.name = "Footprint"
	_foot.mesh = pm
	_foot.position.y = 0.12
	_foot_mat = StandardMaterial3D.new()
	_foot_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_foot_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_foot_mat.albedo_texture = _foot_tex()
	_foot_mat.uv1_scale = Vector3(s, s, 1)
	_foot_mat.no_depth_test = true
	_foot_mat.render_priority = 2
	_foot.material_override = _foot_mat
	_foot.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(_foot)
	# 光柱：远看也能找到虚影
	var cm := CylinderMesh.new()
	cm.top_radius = s * 0.75
	cm.bottom_radius = s * 0.95
	cm.height = 9.0
	cm.cap_top = false
	cm.cap_bottom = false
	var beam := MeshInstance3D.new()
	beam.name = "GhostBeam"
	beam.mesh = cm
	beam.position.y = 4.5
	_beam_mat = StandardMaterial3D.new()
	_beam_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_beam_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_beam_mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	_beam_mat.albedo_texture = _beam_tex()
	beam.material_override = _beam_mat
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ghost.add_child(beam)


static var _bt: ImageTexture
static func _beam_tex() -> ImageTexture:
	if _bt != null:
		return _bt
	var img := Image.create_empty(4, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		var a := pow(float(y) / 63.0, 1.6)
		for x in 4:
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_bt = ImageTexture.create_from_image(img)
	return _bt


static var _ft: ImageTexture
static func _foot_tex() -> ImageTexture:
	if _ft != null:
		return _ft
	var img := Image.create_empty(64, 64, false, Image.FORMAT_RGBA8)
	for y in 64:
		for x in 64:
			var e := mini(mini(x, 63 - x), mini(y, 63 - y))
			var a := 1.0 if e < 4 else (0.35 if e < 7 else 0.12)
			img.set_pixel(x, y, Color(1, 1, 1, a))
	_ft = ImageTexture.create_from_image(img)
	return _ft


func _update_ghost(delta: float) -> void:
	if _ghost == null:
		return
	_bounce = maxf(0.0, _bounce - delta * 3.0)
	var t := Time.get_ticks_msec() / 1000.0
	var lift := 0.6 + sin(t * 3.0) * 0.15 + _bounce * 0.8
	_ghost_mesh.position.y = lift
	_foot_mat.albedo_color.a = 0.38 + 0.18 * sin(t * 5.0)


# ------------------------------------------------------------------ 光圈 ----
func _build_ring() -> void:
	var tm := TorusMesh.new()
	tm.inner_radius = 0.92
	tm.outer_radius = 1.0
	tm.rings = 48
	tm.ring_segments = 6
	_ring = MeshInstance3D.new()
	_ring.name = "SelectRing"
	_ring.mesh = tm
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = Color(1.0, 0.86, 0.45, 0.85)
	_ring.material_override = m
	_ring.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ring.visible = false
	add_child(_ring)


func _update_ring(_delta: float) -> void:
	var id := selected_id if mode == "" else -1
	if id < 0 or not sect.has_building(id):
		_ring.visible = false
		return
	var info: Dictionary = sect.building_info(id)
	_ring.visible = true
	var t := Time.get_ticks_msec() / 1000.0
	var r: float = info["r"] * (1.0 + 0.05 * sin(t * 4.0) + _bounce * 0.25)
	_ring.position = info["pos"] + Vector3.UP * 0.15
	_ring.scale = Vector3(r, 1.0, r)
	_bounce = maxf(0.0, _bounce - _delta * 2.5)


# ------------------------------------------------------------------ 界面 ----
func _build_ui() -> void:
	if ui != null and ui.root != null:
		overlay = Control.new()
		ui.root.add_child(overlay)
		ui.root.move_child(overlay, 0)
	else:
		_layer = CanvasLayer.new()
		add_child(_layer)
		overlay = Control.new()
		_layer.add_child(overlay)
	overlay.name = "SceneOverlay"
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
	# 环形菜单
	menu = Control.new()
	menu.name = "BuildingMenu"
	menu.mouse_filter = Control.MOUSE_FILTER_IGNORE
	menu.size = Vector2(0, 0)
	menu.visible = false
	overlay.add_child(menu)
	menu_title = Label.new()
	menu_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	menu_title.add_theme_font_size_override("font_size", 20)
	menu_title.add_theme_color_override("font_color", Color("f3e3b0"))
	menu_title.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	menu_title.add_theme_constant_override("outline_size", 6)
	menu_title.size = Vector2(260, 30)
	menu_title.position = Vector2(-130, -164)
	menu.add_child(menu_title)
	var spots := {"upgrade": Vector2(-228, -74), "move": Vector2(-112, -122), "detail": Vector2(4, -122), "demolish": Vector2(120, -74)}
	var names := {"upgrade": "升级", "move": "搬迁", "detail": "详情", "demolish": "拆除"}
	for k in spots:
		var b := Button.new()
		b.name = "Menu_" + k
		b.text = names[k]
		b.custom_minimum_size = Vector2(108, 64)
		b.size = Vector2(108, 64)
		b.position = spots[k]
		b.add_theme_font_size_override("font_size", 19)
		var col := Color("c45a4a") if k == "demolish" else UiTheme.GOLD_DIM
		b.add_theme_stylebox_override("normal", UiTheme.box(Color(0.07, 0.06, 0.05, 0.92), col, 2, 32, 8, 6))
		b.add_theme_stylebox_override("hover", UiTheme.box(Color(0.14, 0.11, 0.07, 0.95), col, 2, 32, 8, 6))
		b.add_theme_stylebox_override("pressed", UiTheme.box(Color(0.22, 0.16, 0.08, 0.95), col, 2, 32, 8, 6))
		b.add_theme_stylebox_override("disabled", UiTheme.box(Color(0.07, 0.06, 0.05, 0.6), Color(0.4, 0.4, 0.4), 1, 32, 8, 6))
		b.pressed.connect(func() -> void: AudioKit.sfx("click"); _menu_action(k))
		menu.add_child(b)
		menu_btns[k] = b
	# 摆放条
	place_bar = _bar("PlaceBar")
	var pv := VBoxContainer.new()
	place_bar.add_child(pv)
	place_label = Label.new()
	place_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	place_label.add_theme_font_size_override("font_size", 19)
	pv.add_child(place_label)
	var ph := HBoxContainer.new()
	ph.alignment = BoxContainer.ALIGNMENT_CENTER
	ph.add_theme_constant_override("separation", 12)
	pv.add_child(ph)
	_bar_btn(ph, "取消", func() -> void: cancel_place())
	_bar_btn(ph, "旋转", func() -> void: rotate_ghost())
	place_ok_btn = _bar_btn(ph, "建造", func() -> void: confirm_place())
	place_ok_btn.name = "PlaceConfirm"
	# 跟随条
	follow_bar = _bar("FollowBar")
	var fv := VBoxContainer.new()
	fv.add_theme_constant_override("separation", 6)
	follow_bar.add_child(fv)
	var fh := HBoxContainer.new()
	fh.add_theme_constant_override("separation", 10)
	fv.add_child(fh)
	follow_por = TextureRect.new()
	follow_por.name = "CardPortrait"
	follow_por.custom_minimum_size = Vector2(64, 64)
	follow_por.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	follow_por.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	fh.add_child(follow_por)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 2)
	fh.add_child(col)
	follow_label = Label.new()
	follow_label.name = "CardName"
	follow_label.add_theme_font_size_override("font_size", 21)
	follow_label.add_theme_color_override("font_color", UiTheme.GOLD)
	col.add_child(follow_label)
	follow_info = Label.new()
	follow_info.name = "CardInfo"
	follow_info.add_theme_font_size_override("font_size", 17)
	col.add_child(follow_info)
	follow_xp = ProgressBar.new()
	follow_xp.name = "CardXp"
	follow_xp.show_percentage = false
	follow_xp.custom_minimum_size = Vector2(0, 10)
	col.add_child(follow_xp)
	follow_traits = Label.new()
	follow_traits.name = "CardTraits"
	follow_traits.add_theme_font_size_override("font_size", 16)
	follow_traits.add_theme_color_override("font_color", UiTheme.DIM)
	follow_traits.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	fv.add_child(follow_traits)
	var bh := HBoxContainer.new()
	bh.alignment = BoxContainer.ALIGNMENT_CENTER
	bh.add_theme_constant_override("separation", 10)
	fv.add_child(bh)
	follow_promote = _bar_btn(bh, "晋升", func() -> void: promote_followed())
	follow_promote.name = "CardPromote"
	follow_roster = _bar_btn(bh, "门人录", func() -> void: open_roster())
	follow_roster.name = "CardRoster"
	follow_talk_btn = _bar_btn(bh, "交谈", func() -> void: talk_followed())
	follow_talk_btn.name = "CardTalk"
	_bar_btn(bh, "停止", func() -> void: stop_follow()).name = "CardStop"
	# 撤销条
	undo_bar = _bar("UndoBar")
	var uh := HBoxContainer.new()
	uh.add_theme_constant_override("separation", 10)
	undo_bar.add_child(uh)
	undo_label = Label.new()
	undo_label.add_theme_font_size_override("font_size", 18)
	undo_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	uh.add_child(undo_label)
	var ub := _bar_btn(uh, "撤销", func() -> void: _exec("undo", {}))
	ub.name = "UndoBtn"


func _bar(n: String) -> PanelContainer:
	var p := PanelContainer.new()
	p.name = n
	p.add_theme_stylebox_override("panel", UiTheme.box(Color(0.06, 0.05, 0.04, 0.9), UiTheme.GOLD_DIM, 1, 14, 14, 8))
	p.visible = false
	overlay.add_child(p)
	return p


func _bar_btn(parent: Node, text: String, cb: Callable) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(96, 52)
	b.add_theme_font_size_override("font_size", 19)
	b.pressed.connect(func() -> void: AudioKit.sfx("click"))
	b.pressed.connect(cb)
	parent.add_child(b)
	return b


func _update_ui() -> void:
	if overlay == null or not is_instance_valid(overlay):
		return
	var vs := overlay.get_viewport_rect().size
	var hidden_by_sheet := ui != null and ui.sheet != null and ui.sheet.visible
	# 菜单跟着建筑走
	if menu.visible:
		if selected_id < 0 or not sect.has_building(selected_id) or hidden_by_sheet or mode != "":
			menu.visible = false
		else:
			var info: Dictionary = sect.building_info(selected_id)
			var p: Vector3 = info["pos"] + Vector3.UP * info["h"] * 0.9
			if cam.is_position_behind(p):
				menu.visible = false
			else:
				var sp := cam.unproject_position(p)
				menu.position = Vector2(clampf(sp.x, 236, vs.x - 236), clampf(sp.y, 260, vs.y - 60))
	# 摆放条
	place_bar.visible = mode != "" and not hidden_by_sheet
	if place_bar.visible:
		var def: Dictionary = runtime.sim.B[place_kind]
		var head := ("搬迁 " if mode == "move" else "建造 ") + str(def["name"])
		var cost := "" if mode == "move" else " · " + _cost_short(def.get("cost", {}))
		place_label.text = head + cost + ("" if ghost_ok else "\n" + ghost_reason)
		place_label.add_theme_color_override("font_color", Color("e9e4d4") if ghost_ok else Color("ff9a86"))
		place_ok_btn.disabled = not ghost_ok
		place_ok_btn.text = "搬到这" if mode == "move" else "建造"
		var w := minf(vs.x - 40.0, 460.0)
		place_bar.size = Vector2(w, 0)
		place_bar.position = Vector2((vs.x - w) * 0.5, vs.y - 150.0)
	# 跟随条
	follow_bar.visible = following() and not hidden_by_sheet and mode == ""
	if follow_bar.visible:
		var w2 := minf(vs.x - 40.0, 420.0)
		follow_bar.size = Vector2(w2, 0)
		follow_bar.position = Vector2((vs.x - w2) * 0.5, vs.y * 0.3)
		_card_tick += get_process_delta_time()
		if _card_tick > 0.5:
			_card_tick = 0.0
			refresh_card()
	# 撤销条
	var uk := ""
	if ui != null and ui.commands != null:
		uk = ui.commands.undo_kind()
	undo_bar.visible = uk != "" and mode == "" and not hidden_by_sheet
	if undo_bar.visible:
		undo_label.text = "%s完成 · %d 秒内可撤销" % [{"place": "建造", "move": "搬迁", "demolish": "拆除"}.get(uk, ""), ceili(ui.commands.undo_left())]
		var w3 := minf(vs.x - 40.0, 420.0)
		undo_bar.size = Vector2(w3, 0)
		undo_bar.position = Vector2((vs.x - w3) * 0.5, (vs.y * 0.3 + follow_bar.size.y + 10.0 if follow_bar.visible else vs.y * 0.2))


func _cost_short(c: Dictionary) -> String:
	var names := {"stone": "灵石", "wood": "灵木", "herb": "灵药", "pill": "灵丹", "qi": "灵气", "ore": "玄铁"}
	var parts: Array = []
	for k in c:
		parts.append("%s%d" % [names.get(k, k), int(c[k])])
	return " ".join(parts) if not parts.is_empty() else "免费"


func _vibrate(ms: int) -> void:
	if AppSettings.get_b("vibrate") and OS.has_feature("mobile"):
		Input.vibrate_handheld(ms)


## R5：轻触灵晶簇即聚气（冷却中只弹菜单，不报错）
func tap_crystal(id: int) -> bool:
	var b: Dictionary = runtime.actions.find_building(id)
	if b.is_empty() or str(b["type"]) != "crystal":
		return false
	if Time.get_ticks_msec() / 1000.0 < float(runtime.crystal_cd.get(id, 0.0)):
		return false
	var r: Dictionary = _exec("crystal", {"id": id})
	if r.get("ok", false):
		var vfx: Variant = sect.get("vfx")
		if vfx != null:
			(vfx as SectVfx).fx_crystal((vfx as SectVfx).building_pos(b), int(r.get("gain", 0)))
		_vibrate(15)
		return true
	return false
