class_name SectPets
extends Node3D
## v60 灵兽园里的瑞兽：每座灵兽园一只（Quaternius 鹿改瑞兽材质，CC0），
## 在园里漫步、低头吃草、抬头张望；夜里鳞片灵光更亮。只用自己的随机数，不动游戏随机数。

const QILIN := "res://models/beasts/qilin.glb"
const BODY_LEN := 1.05        # 瑞兽身长（米），园子内宽约 1.7 米
const WALK_SPEED := 0.38
const IDLE_CLIPS := ["Idle", "Idle_2", "Eating", "Idle_Headlow"]

var sect: Node3D
var pets: Dictionary = {}      # building id -> Dictionary
var rng := RandomNumberGenerator.new()
var _scene: PackedScene
var _mats: Array = []          # part -> ShaderMaterial


func _ready() -> void:
	rng.seed = 6060


func material(part: int) -> ShaderMaterial:
	if _mats.is_empty():
		var sh: Shader = load("res://core/qilin.gdshader")
		for i in 5:
			var m := ShaderMaterial.new()
			m.shader = sh
			m.set_shader_parameter("part", i)
			_mats.append(m)
	return _mats[part]


## 绑定网格里各面的部位：鹿身 [腹, 主体, 鼻, 角蹄, 眼]，鹿角单独一个网格
static func part_of(mesh_name: String, surf: int) -> int:
	if mesh_name.contains("Horn"):
		return 2
	return [1, 0, 3, 2, 4][clampi(surf, 0, 4)]


func make_qilin() -> Node3D:
	if _scene == null:
		_scene = load(QILIN)
	var n: Node3D = _scene.instantiate()
	n.name = "Qilin"
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		for s in m.mesh.get_surface_count():
			m.set_surface_override_material(s, material(part_of(String(m.name), s)))
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	if not aps.is_empty():
		var ap := aps[0] as AnimationPlayer
		for an in ap.get_animation_list():
			var a := ap.get_animation(an)
			if an.ends_with("Walk") or an.ends_with("Idle") or an.ends_with("Idle_2") or an.ends_with("Eating") or an.ends_with("Idle_Headlow"):
				a.loop_mode = Animation.LOOP_LINEAR
		ap.playback_default_blend_time = 0.3
	return n


## 按模型实际包围盒缩放到 BODY_LEN（只量一次）
var _fit := -1.0
func fit_scale(n: Node3D) -> float:
	if _fit > 0.0:
		return _fit
	n.scale = Vector3.ONE
	var box := AABB()
	var first := true
	for mi in n.find_children("*", "MeshInstance3D", true, false):
		var m := mi as MeshInstance3D
		var bb: AABB = (n.global_transform.affine_inverse() * m.global_transform) * m.get_aabb()
		box = bb if first else box.merge(bb)
		first = false
	var ln := maxf(box.size.x, box.size.z)
	_fit = BODY_LEN / ln if ln > 0.001 else 0.5
	return _fit


func _ap(n: Node) -> AnimationPlayer:
	var aps := n.find_children("*", "AnimationPlayer", true, false)
	return aps[0] as AnimationPlayer if not aps.is_empty() else null


func play(p: Dictionary, clip: String) -> void:
	var ap: AnimationPlayer = p["ap"]
	if ap == null:
		return
	var full := "AnimalArmature|" + clip
	if ap.has_animation(full) and ap.current_animation != full:
		ap.play(full)
		ap.seek(rng.randf() * 0.5, true)
	p["clip"] = clip


## sect 在建筑同步后调用：homes 为 {building id: [中心, 朝向角]}
func sync(homes: Dictionary) -> void:
	for id in pets.keys():
		if not homes.has(id):
			var p: Dictionary = pets[id]
			if is_instance_valid(p["node"]):
				(p["node"] as Node).queue_free()
			pets.erase(id)
	for id in homes.keys():
		var h: Array = homes[id]
		var c: Vector3 = h[0]
		if pets.has(id):
			var p0: Dictionary = pets[id]
			if (p0["home"] as Vector3).distance_to(c) < 0.05:
				continue
			p0["home"] = c
			(p0["node"] as Node3D).global_position = c
			continue
		var n := make_qilin()
		add_child(n)
		n.scale = Vector3.ONE * fit_scale(n)
		n.global_position = c
		n.rotation.y = float(h[1]) + PI
		var p := {"node": n, "ap": _ap(n), "home": c, "goal": c, "state": "idle", "t": rng.randf_range(1.0, 3.0), "clip": ""}
		pets[id] = p
		play(p, IDLE_CLIPS[rng.randi() % IDLE_CLIPS.size()])


func _process(dt: float) -> void:
	for id in pets.keys():
		_tick(pets[id], dt)


func _tick(p: Dictionary, dt: float) -> void:
	var n: Node3D = p["node"]
	if not is_instance_valid(n):
		return
	p["t"] = float(p["t"]) - dt
	if p["state"] == "idle":
		if float(p["t"]) <= 0.0:
			var a := rng.randf() * TAU
			var r := rng.randf_range(0.15, 0.42)
			var c: Vector3 = p["home"]
			p["goal"] = c + Vector3(cos(a) * r, 0, sin(a) * r)
			p["state"] = "walk"
			p["t"] = 6.0
			play(p, "Walk")
	else:
		var g: Vector3 = p["goal"]
		var d := Vector3(g.x - n.global_position.x, 0, g.z - n.global_position.z)
		if d.length() < 0.05 or float(p["t"]) <= 0.0:
			p["state"] = "idle"
			p["t"] = rng.randf_range(3.0, 7.0)
			play(p, IDLE_CLIPS[rng.randi() % IDLE_CLIPS.size()])
		else:
			n.rotation.y = lerp_angle(n.rotation.y, atan2(d.x, d.z), minf(1.0, dt * 3.0))
			var fwd := Vector3(sin(n.rotation.y), 0, cos(n.rotation.y))
			n.global_position += fwd * WALK_SPEED * dt * clampf(fwd.dot(d.normalized()), 0.0, 1.0)
			n.global_position.y = (p["home"] as Vector3).y


## 夜里灵光更亮（0..1）
func set_glow(k: float) -> void:
	for id in pets.keys():
		var n: Node3D = pets[id]["node"]
		if is_instance_valid(n):
			for mi in n.find_children("*", "MeshInstance3D", true, false):
				(mi as GeometryInstance3D).set_instance_shader_parameter("glow", k)
