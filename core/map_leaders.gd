class_name MapLeaders
extends Node3D
## v62 大地图八方首领（对照旧版 v6.9.4）：原先是纯色低模雕像，改用弟子同一套 CC0 骨架人物，
## 按势力配色道袍、施法待机动画，巨像尺寸立在各自首府（据有的第一块领地）；势力覆灭或失去全部领地后撤下。远离镜头时停动画。
## 势力序号 f 与 world defs FAC 一致：0 天剑宗 1 玄女宫 2 血煞教 3 青丘狐族 4 万妖山 5 大周王朝 6 万宝商会 7 散修联盟

const CLIP := "Spell_Simple_Idle_Loop"
const HEIGHT := 30.0            # 巨像高度（米），模型原高约 1.82
const FEMALE := [1, 3]           # 玄女宫宫主、青丘狐王
const BEARD := [0, 5, 7]         # 天剑宗掌门、周天子、散修盟主
const FAR := 420.0

var map: Node3D
var nodes: Dictionary = {}       # 势力序号 f（0..7） -> Node3D
var _elders := SectElders.new()  # 借用长须、银发的构建


func trim_col(c: Color) -> Color:
	return Color(0.86, 0.72, 0.40).lerp(c.lightened(0.5), 0.25)


func build(i: int, tint: Color) -> Node3D:
	if not DiscipleAnim.char_assets():
		return null
	var ch: Node3D = DiscipleAnim.instantiate_character(1 if i in FEMALE else 0, false)   # v94 掌门用旧模型；v76：4.7 蒙皮路径修正
	ch.name = "Leader_%d" % i
	var ap := AnimationPlayer.new()
	ap.name = "AP"
	ch.add_child(ap)
	ap.add_animation_library("", load("res://models/chars/anims.res"))
	for mi in ch.find_children("Robe", "MeshInstance3D", true, false):
		var gi := mi as GeometryInstance3D
		gi.set_instance_shader_parameter("robe_col", tint.darkened(0.12))
		gi.set_instance_shader_parameter("trim_col", trim_col(tint))
		gi.set_instance_shader_parameter("sash_col", tint.darkened(0.45))
	if i in BEARD:
		var sks := ch.find_children("*", "Skeleton3D", true, false)
		if not sks.is_empty():
			_elders.add_beard(sks[0] as Skeleton3D, _elders.hair_material().duplicate() as StandardMaterial3D, Color(0.30, 0.24, 0.20))
	# v81：掌门戴冠、挂玉佩，袍上有下摆云纹
	var g := 1 if i in FEMALE else 0
	CharDress.accessorize(ch, g, 1 if g == 0 else 3, false, 1, trim_col(tint), 1)
	ch.visible = false
	add_child(ch)
	ap.play(CLIP)
	ap.seek(float(i) * 0.37, true)
	nodes[i] = ch
	return ch


## 立到 pos（面朝地图中央的浮空仙门）；pos 为 Vector3.INF 则撤下
func place(i: int, pos: Vector3) -> void:
	if not nodes.has(i):
		return
	var ch: Node3D = nodes[i]
	if pos == Vector3.INF:
		ch.visible = false
		return
	var yaw := atan2(-pos.x, -pos.z)
	ch.transform = Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * (HEIGHT / 1.82)), pos)
	ch.visible = true


func _process(_dt: float) -> void:
	var vp := get_viewport()
	var cam := vp.get_camera_3d() if vp != null else null
	for i in nodes:
		var n: Node3D = nodes[i]
		var ap: AnimationPlayer = n.get_node("AP")
		ap.speed_scale = 0.0 if (not n.visible or (cam != null and cam.global_position.distance_to(n.global_position) > FAR)) else 1.0


func _exit_tree() -> void:
	if is_instance_valid(_elders):
		_elders.free()
