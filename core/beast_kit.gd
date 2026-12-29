class_name BeastKit
extends RefCounted
## v119 妖兽模型库（主人 2026-12-29：妖兽建模太差、种类太少）。
## Sketchfab 带骨架动画的模型，署名见 models/CREDITS.txt：
##   狼妖 raid_wolf（dennish2010，5 个动作）、火鸦 raid_crow（alexanders823，振翅）、
##   石甲兽 raid_golem（Phons，9 个动作；贴图已离线去色成石色，原为卡通亮蓝）、山魈 raid_ape（toro_ardido，43 个动作）、黑蛟 raid_jiao（MAXDESIGN）。
## make() 返回一个外壳节点：外壳的 +Z 是正前方、原点在脚下，模型已按 size 米缩放。
## 模型缺的动作（扑咬、受击、倒地）由 SectDefense 用外壳里的 Body 节点做程序动作补上。

const KINDS := {
	"wolf": {"path": "res://models/beasts/raid_wolf.glb", "size": 1.85, "axis": "l", "yaw": 90.0, "hide": ["Plane_unnamed_0"],
		"run": "01_Run", "idle": "04_Idle", "atk": "03_creep", "hit": "", "die": "", "fly": false, "nm": "狼妖"},
	"crow": {"path": "res://models/beasts/raid_crow.glb", "size": 1.9, "axis": "l", "yaw": 180.0, "hide": [],
		"run": "root|TakeOff", "idle": "root|TakeOff", "atk": "root|TakeOff", "hit": "", "die": "", "fly": true, "nm": "火鸦"},
	"golem": {"path": "res://models/beasts/raid_golem.glb", "size": 2.0, "axis": "h", "yaw": 0.0, "hide": [],
		"run": "Walk", "idle": "Idle", "atk": "Attack1", "hit": "Defence1", "die": "", "fly": false, "nm": "石甲兽"},
	"ape": {"path": "res://models/beasts/raid_ape.glb", "size": 2.4, "axis": "h", "yaw": 0.0, "hide": [],
		"run": "RUN (GORILLA)", "idle": "IDLE 1", "atk": "ATTACK SWIPE", "hit": "damage 1", "die": "DEATH", "fly": false, "nm": "山魈"},
	"jiao": {"path": "res://models/beasts/raid_jiao.glb", "size": 14.0, "tint": Color(0.2, 0.22, 0.27), "axis": "l", "yaw": 45.0, "hide": [],
		"run": "Take 001", "idle": "Take 001", "atk": "Take 001", "hit": "", "die": "", "fly": true, "nm": "黑蛟"},
}
const LOOP_ROLES := ["run", "idle", "atk"]

static var _scenes := {}
static var _fit := {}            # kind -> {"s": 缩放, "off": 原点偏移}
static var _overlay := {}        # 颜色键 -> ShaderMaterial


static func scene(kind: String) -> PackedScene:
	if not _scenes.has(kind):
		_scenes[kind] = load(str(KINDS[kind]["path"]))
	return _scenes[kind]


## 按骨架静止姿势量身长（或身高），算出缩放和原点偏移（骨架中心落到原点、最低骨落到地面）
static func fit_of(kind: String, model: Node3D) -> Dictionary:
	if _fit.has(kind):
		return _fit[kind]
	var lo := Vector3(INF, INF, INF)
	var hi := -lo
	for sk in model.find_children("*", "Skeleton3D", true, false):
		var s := sk as Skeleton3D
		var xf := _rel(model, s)
		for b in s.get_bone_count():
			var p := xf * s.get_bone_global_rest(b).origin
			lo = lo.min(p)
			hi = hi.max(p)
	if lo.x == INF:
		lo = Vector3.ZERO
		hi = Vector3.ONE
	var k: Dictionary = KINDS[kind]
	var ext := hi - lo
	var ref := ext.y if str(k["axis"]) == "h" else maxf(ext.x, ext.z)
	var s := float(k["size"]) / maxf(ref, 0.0001)
	var f := {"s": s, "off": Vector3(-(lo.x + hi.x) * 0.5, -lo.y, -(lo.z + hi.z) * 0.5) * s}
	_fit[kind] = f
	return f


static func _rel(root: Node3D, n: Node3D) -> Transform3D:
	var xf := Transform3D.IDENTITY
	var cur: Node = n
	while cur != null and cur != root:
		if cur is Node3D:
			xf = (cur as Node3D).transform * xf
		cur = cur.get_parent()
	return xf


## 外壳（Node3D）→ Body（转向、程序动作用）→ Fit（缩放、偏移）→ 模型
static func make(kind: String, rim: Color, rim_amt := 0.55) -> Dictionary:
	var k: Dictionary = KINDS[kind]
	var shell := Node3D.new()
	shell.name = "Beast_" + kind
	var body := Node3D.new()
	body.name = "Body"
	shell.add_child(body)
	var fitn := Node3D.new()
	fitn.name = "Fit"
	body.add_child(fitn)
	var model: Node3D = scene(kind).instantiate()
	fitn.add_child(model)
	for h in k["hide"]:
		var hn := model.find_child(str(h), true, false)
		if hn != null:
			hn.queue_free()
	var f := fit_of(kind, model)
	fitn.rotation_degrees.y = float(k["yaw"])
	fitn.scale = Vector3.ONE * float(f["s"])
	fitn.position = Basis(Vector3.UP, deg_to_rad(float(k["yaw"]))) * (f["off"] as Vector3)
	var ov := overlay(rim, rim_amt)
	var mis: Array = []
	for mi in model.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		if not m.visible or m.is_queued_for_deletion():
			continue
		m.material_overlay = ov
		if k.has("tint"):
			for si in m.mesh.get_surface_count():
				var sm := m.mesh.surface_get_material(si)
				if sm is BaseMaterial3D:
					var dm := (sm as BaseMaterial3D).duplicate() as BaseMaterial3D
					# 黑蛟原模型的颜色贴图挂在自发光上（白身绿鳞），改成受光的底色再压暗成黑蛟
					if dm.emission_enabled and dm.emission_texture != null and dm.albedo_texture == null:
						dm.albedo_texture = dm.emission_texture
						dm.albedo_color = Color.WHITE
						dm.emission_enabled = false
					dm.albedo_color = dm.albedo_color * (k["tint"] as Color)
					m.set_surface_override_material(si, dm)
		mis.append(m)
	var aps := model.find_children("*", "AnimationPlayer", true, false)
	var ap: AnimationPlayer = aps[0] if not aps.is_empty() else null
	if ap != null:
		for role in LOOP_ROLES:
			var c := str(k[role])
			if c != "" and ap.has_animation(c):
				ap.get_animation(c).loop_mode = Animation.LOOP_LINEAR
		ap.playback_default_blend_time = 0.18
	return {"node": shell, "body": body, "ap": ap, "mis": mis, "kind": kind}


## 播放某个角色的动作；没有这个动作返回 false（调用方用程序动作补）
static func play(kind: String, ap: AnimationPlayer, role: String, speed := 1.0) -> bool:
	if ap == null:
		return false
	var c := str(KINDS[kind].get(role, ""))
	if c == "" or not ap.has_animation(c):
		return false
	if ap.current_animation != c:
		ap.play(c, -1, speed)
	return true


static func has_role(kind: String, role: String) -> bool:
	return str(KINDS[kind].get(role, "")) != ""


## 叠加材质：边缘灵光（妖气颜色）+ 受击泛白（实例参数 hit，和旧灵兽着色器同名）
static func overlay(rim: Color, amt: float) -> ShaderMaterial:
	var key := "%s_%.2f" % [rim.to_html(false), amt]
	if not _overlay.has(key):
		var m := ShaderMaterial.new()
		m.shader = load("res://core/beast_overlay.gdshader")
		m.set_shader_parameter("rim_col", rim)
		m.set_shader_parameter("rim_amt", amt)
		_overlay[key] = m
	return _overlay[key]


static func name_of(kind: String) -> String:
	return str(KINDS[kind]["nm"])
