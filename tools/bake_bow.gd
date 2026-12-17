extends SceneTree
## 生成"拱手行礼"动画 res://models/chars/anim_bow.res（Bow，2.2 秒，不循环）。
## 素材库里没有行礼片段：以 Idle_Loop 为底，解析两骨 IK 把双手合到胸前（左掌包右拳），同时腰背前躬。
## 用法：godot --headless --path . --script tools/bake_bow.gd   [SHOT=png 出预览]
const LEN := 2.2
const STEP := 1.0 / 15.0

var sk: Skeleton3D
var b := {}

func _init() -> void:
	call_deferred("run")

func bone(n: String) -> int:
	if not b.has(n):
		b[n] = sk.find_bone(n)
	return int(b[n])

func gpose(n: String) -> Transform3D:
	return sk.get_bone_global_pose(bone(n))

## 把某根骨头的全局朝向改成 new_basis（骨架空间），换算回本地写入
func set_global_basis(n: String, nb: Basis) -> void:
	var i := bone(n)
	var p := sk.get_bone_parent(i)
	var pb := sk.get_bone_global_pose(p).basis if p >= 0 else Basis()
	sk.set_bone_pose_rotation(i, (pb.inverse() * nb).orthonormalized().get_rotation_quaternion())

func rotate_global(n: String, axis: Vector3, ang: float) -> void:
	set_global_basis(n, Basis(axis.normalized(), ang) * gpose(n).basis)

func aim(n: String, from_dir: Vector3, to_dir: Vector3) -> void:
	var a := from_dir.normalized()
	var c := to_dir.normalized()
	var ax := a.cross(c)
	if ax.length() < 1e-6:
		return
	rotate_global(n, ax, a.signed_angle_to(c, ax))

## 解析两骨 IK：side "l"/"r"，target 腕部目标，pole 肘部朝向
func arm_ik(s: String, target: Vector3, pole: Vector3) -> void:
	var sp := gpose("upperarm_" + s).origin
	var ep := gpose("lowerarm_" + s).origin
	var wp := gpose("hand_" + s).origin
	var la := sp.distance_to(ep)
	var lb := ep.distance_to(wp)
	var to := target - sp
	var d := clampf(to.length(), absf(la - lb) + 0.001, la + lb - 0.001)
	var dir := to.normalized()
	var cos_a := (la * la + d * d - lb * lb) / (2.0 * la * d)
	var a := acos(clampf(cos_a, -1.0, 1.0))
	var pl := (pole - sp)
	pl = (pl - dir * pl.dot(dir)).normalized()
	var elbow := sp + dir * cos(a) * la + pl * sin(a) * la
	aim("upperarm_" + s, ep - sp, elbow - sp)
	var ep2 := gpose("lowerarm_" + s).origin
	var wp2 := gpose("hand_" + s).origin
	aim("lowerarm_" + s, wp2 - ep2, (sp + dir * d) - ep2)

func smooth(x: float) -> float:
	x = clampf(x, 0.0, 1.0)
	return x * x * (3.0 - 2.0 * x)

func run() -> void:
	var ch := DiscipleAnim.instantiate_character(0)
	root.add_child(ch)
	sk = ch.get_node("Armature/Skeleton3D")
	var lib: AnimationLibrary = load("res://models/chars/anims.res")
	var idle := lib.get_animation("Idle_Loop")
	var ap := AnimationPlayer.new()
	ch.add_child(ap)
	ap.add_animation_library("", lib)
	ap.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
	ap.play("Idle_Loop", 0.0)
	ap.seek(0.0, true)
	ap.advance(0.0)
	# 体型基准（骨架空间）：+Z 向前，+Y 向上，左右按左右肩
	var arm := gpose("upperarm_l").origin.distance_to(gpose("lowerarm_l").origin) + gpose("lowerarm_l").origin.distance_to(gpose("hand_l").origin)
	var right := Vector3(-1, 0, 0)  # 角色面朝 +Z，右手在 -X
	var fwd := Vector3(0, 0, 1)
	var up := Vector3(0, 1, 0)
	var chest0 := gpose("spine_03")
	var sh_mid := (gpose("upperarm_l").origin + gpose("upperarm_r").origin) * 0.5
	# 手腕目标：肩下 0.20 臂长、身前 0.50 臂长，左右各偏 0.07 臂长（双掌交叠于胸前）
	var hand_c := sh_mid - up * arm * 0.20 + fwd * arm * 0.50
	var off_l := chest0.basis.inverse() * (hand_c - right * arm * 0.07 - chest0.origin)
	var off_r := chest0.basis.inverse() * (hand_c + right * arm * 0.07 - chest0.origin)
	print("arm=%.3f right=%s" % [arm, str(right)])
	var bow := idle.duplicate(true) as Animation
	bow.length = LEN
	bow.loop_mode = Animation.LOOP_NONE
	for t in bow.get_track_count():
		while bow.track_get_key_count(t) > 0:
			bow.track_remove_key(t, 0)
	var times: Array[float] = []
	var tt := 0.0
	while tt < LEN - 0.001:
		times.append(tt)
		tt += STEP
	times.append(LEN)
	for time in times:
		ap.seek(fmod(time, idle.length), true)
		ap.advance(0.0)
		# 抬手合拳 0→0.45s 起，1.6→2.2 放下；躬身 0.45→0.9 低下，1.25→1.7 抬起
		var wh := smooth(time / 0.45) * (1.0 - smooth((time - 1.6) / 0.6))
		var wb := smooth((time - 0.45) / 0.45) * (1.0 - smooth((time - 1.25) / 0.45))
		var rest := {}
		for n in ["spine_02", "spine_03", "neck_01", "upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r", "hand_l", "hand_r"]:
			rest[n] = sk.get_bone_pose_rotation(bone(n))
		rotate_global("spine_02", Vector3.RIGHT, deg_to_rad(12.0) * wb)
		rotate_global("spine_03", Vector3.RIGHT, deg_to_rad(12.0) * wb)
		rotate_global("neck_01", Vector3.RIGHT, deg_to_rad(8.0) * wb)
		var ch3 := gpose("spine_03")
		for s in ["l", "r"]:
			var tgt := ch3.origin + ch3.basis * (off_l if s == "l" else off_r)
			var side := -right if s == "l" else right
			var pole := gpose("lowerarm_" + s).origin + side * arm * 0.6 - up * arm * 0.6
			arm_ik(s, tgt, pole)
			# 手掌立起、掌心朝内：腕部绕前臂转向身体中线
			var hb := gpose("hand_" + s).basis
			set_global_basis("hand_" + s, Basis(fwd, deg_to_rad(60.0) * (1.0 if s == "l" else -1.0)) * hb)
		for n in ["upperarm_l", "lowerarm_l", "upperarm_r", "lowerarm_r", "hand_l", "hand_r"]:
			var q: Quaternion = sk.get_bone_pose_rotation(bone(n))
			sk.set_bone_pose_rotation(bone(n), (rest[n] as Quaternion).slerp(q, wh))
		for t in bow.get_track_count():
			var path := str(bow.track_get_path(t))
			var bn := path.get_slice(":", 1)
			var bi := sk.find_bone(bn)
			if bi < 0:
				continue
			match bow.track_get_type(t):
				Animation.TYPE_ROTATION_3D:
					bow.rotation_track_insert_key(t, time, sk.get_bone_pose_rotation(bi))
				Animation.TYPE_POSITION_3D:
					bow.position_track_insert_key(t, time, sk.get_bone_pose_position(bi))
				Animation.TYPE_SCALE_3D:
					bow.scale_track_insert_key(t, time, sk.get_bone_pose_scale(bi))
		if absf(time - 1.05) < STEP * 0.5:
			var dl := gpose("hand_l").origin.distance_to(gpose("hand_r").origin)
			print("BOW_PEAK hands_gap=%.3f (arm %.3f) chest_dz=%.3f" % [dl, arm, gpose("Head").origin.z - chest0.origin.z])
	var out := AnimationLibrary.new()
	out.add_animation("Bow", bow)
	var err := ResourceSaver.save(out, "res://models/chars/anim_bow.res")
	print("BAKE_BOW_DONE err=%d keys=%d" % [err, times.size()])
	quit()
