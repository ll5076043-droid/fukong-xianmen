class_name FootGround
extends SkeletonModifier3D
## R5 脚底接地：坡地/台阶上按两脚脚下的真实地面高度修正落脚点。
## 在动画之后、TwoBoneIK3D 之前运行：读动画给出的脚位，算出目标点和膝盖朝向点，
## 下坡一侧把胯压低（腿够得着），再交给引擎自带的 TwoBoneIK3D 解腿。
## 只在近景 LOD 打开（DiscipleAnim 控制 active / want），远景零开销；不碰存档与模拟随机数。

const MAX_OFF := 0.22        # 世界单位：一级台阶以内才修；更大的落差多半是岛沿/悬空，不去够它
const BLEND := 8.0           # 开关淡入淡出速度，切换动作/LOD 时不跳

var ground: Callable         # func(x: float, z: float) -> float，即 sect.ground
var want := false            # 由 DiscipleAnim 每帧设置：此刻是否应该贴地
var weight := 0.0
var ik: TwoBoneIK3D
var targets: Array[Marker3D] = []
var poles: Array[Marker3D] = []
var last_off := Vector2.ZERO  # 测试用：最近一帧左右脚的修正量（世界单位）
var _feet := PackedInt32Array()
var _knees := PackedInt32Array()
var _pelvis := -1
var _foot_basis: Array[Basis] = [Basis(), Basis()]
var post: FootGroundPost


static func attach(sk: Skeleton3D, ground_fn: Callable) -> FootGround:
	var fg := FootGround.new()
	fg.name = "FootGround"
	fg.ground = ground_fn
	sk.add_child(fg)
	var ik3 := TwoBoneIK3D.new()
	ik3.name = "LegIK"
	sk.add_child(ik3)
	fg.ik = ik3
	# IK 解完腿以后把脚掌朝向还原成动画里的朝向（否则踩台阶时脚尖会跟着小腿翘起/扎下）
	var pst := FootGroundPost.new()
	pst.name = "FootAlign"
	pst.src = fg
	sk.add_child(pst)
	fg.post = pst
	ik3.set_setting_count(2)
	var sides := ["l", "r"]
	for i in 2:
		var s: String = sides[i]
		var t := Marker3D.new()
		t.name = "FootTarget_" + s
		var p := Marker3D.new()
		p.name = "KneePole_" + s
		sk.add_child(t)
		sk.add_child(p)
		t.top_level = true
		p.top_level = true
		fg.targets.append(t)
		fg.poles.append(p)
		ik3.set_root_bone_name(i, "thigh_" + s)
		ik3.set_middle_bone_name(i, "calf_" + s)
		ik3.set_end_bone_name(i, "foot_" + s)
		ik3.set_target_node(i, ik3.get_path_to(t))
		ik3.set_pole_node(i, ik3.get_path_to(p))
		fg._feet.append(sk.find_bone("foot_" + s))
		fg._knees.append(sk.find_bone("calf_" + s))
	fg._pelvis = sk.find_bone("pelvis")
	ik3.influence = 0.0
	fg.influence = 1.0
	return fg


func _process_modification_with_delta(delta: float) -> void:
	var sk := get_skeleton()
	if sk == null or _pelvis < 0 or not ground.is_valid():
		return
	weight = move_toward(weight, 1.0 if want else 0.0, delta * BLEND) if delta > 0.0 else weight
	ik.influence = weight
	if weight <= 0.0:
		last_off = Vector2.ZERO
		return
	var xf := sk.global_transform
	var sy := maxf(0.001, xf.basis.get_scale().y)
	var base_y := xf.origin.y
	var off := [0.0, 0.0]
	var feet: Array[Vector3] = []
	for i in 2:
		var gp := sk.get_bone_global_pose(_feet[i])
		_foot_basis[i] = gp.basis
		var fw := xf * gp.origin
		feet.append(fw)
		var d := float(ground.call(fw.x, fw.z)) - base_y
		off[i] = d if absf(d) <= MAX_OFF else 0.0
	last_off = Vector2(off[0], off[1]) * weight
	# 下坡那只脚够不着：胯按较低一侧压下去（只压不抬，抬胯会显得踮脚）
	var drop := minf(0.0, minf(off[0], off[1])) * weight
	var pp := sk.get_bone_pose_position(_pelvis)
	var parent := sk.get_bone_parent(_pelvis)
	var up_local := Vector3(0, drop / sy, 0)
	if parent >= 0:
		up_local = sk.get_bone_global_pose(parent).basis.inverse() * up_local
	sk.set_bone_pose_position(_pelvis, pp + up_local)
	var fwd := xf.basis.z.normalized()
	for i in 2:
		targets[i].global_position = feet[i] + Vector3(0, off[i], 0)
		var kw := xf * sk.get_bone_global_pose(_knees[i]).origin
		poles[i].global_position = kw + fwd * 0.5 + Vector3(0, off[i], 0)


func align_feet(sk: Skeleton3D) -> void:
	if weight <= 0.0:
		return
	for i in 2:
		var parent := sk.get_bone_parent(_feet[i])
		var pb := sk.get_bone_global_pose(parent).basis if parent >= 0 else Basis()
		var want_local := (pb.inverse() * _foot_basis[i]).orthonormalized()
		var cur := sk.get_bone_pose_rotation(_feet[i])
		sk.set_bone_pose_rotation(_feet[i], cur.slerp(want_local.get_rotation_quaternion(), weight))
