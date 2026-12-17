class_name ClothSway
extends RefCounted
## R14 发丝衣摆：模型没有布料骨骼，用每个角色一个弹簧阻尼量驱动袍摆和发尾的顶点位移。
## 输入是角色根节点每帧的位移与转向（模型局部坐标）：起步、刹停、转身时下摆与发尾滞后再回弹，
## 行走或御剑时按速度向后飘。只在近景调用；结果写入 Robe / Hair 的实例参数 sway（xz，单位为模型米）。
const K := 46.0          # 弹簧刚度
const C := 8.5           # 阻尼（略欠阻尼，回弹一次）
const ACC_GAIN := 0.022  # 加速度 -> 滞后
const VEL_DRAG := 0.05   # 速度 -> 向后飘
const TURN_GAIN := 0.05  # 转向角速度 -> 外甩
const MAX_OFF := 0.22
const META := "cloth"


static func step(ch: Node3D, dt: float) -> Vector2:
	if dt <= 0.0:
		return Vector2.ZERO
	var xf := ch.global_transform
	var basis := xf.basis.orthonormalized()
	var yaw := atan2(basis.z.x, basis.z.z)
	var st: Dictionary = ch.get_meta(META, {})
	if st.is_empty():
		st = {"p": xf.origin, "v": Vector3.ZERO, "yaw": yaw, "o": Vector2.ZERO, "ov": Vector2.ZERO}
	var p: Vector3 = xf.origin
	var v := (p - (st["p"] as Vector3)) / dt
	if v.length() > 40.0:   # 传送 / 首帧
		v = Vector3.ZERO
		st["v"] = v
	var a := (v - (st["v"] as Vector3)) / dt
	var inv := basis.inverse()
	var scale := maxf(0.01, xf.basis.get_scale().x)
	var vl := inv * v / scale
	var al := inv * a / scale
	var yr := angle_difference(float(st["yaw"]), yaw) / dt
	# 目标：速度拖尾 + 转向外甩；加速度作为外力推动弹簧
	var target := Vector2(-vl.x, -vl.z) * VEL_DRAG + Vector2(yr * TURN_GAIN * 0.5, 0.0)
	var o: Vector2 = st["o"]
	var ov: Vector2 = st["ov"]
	var force := (target - o) * K - ov * C - Vector2(al.x, al.z) * ACC_GAIN * K
	# 半隐式欧拉，分步保证 1/30 秒也稳定
	var n := maxi(1, ceili(dt / 0.0084))
	var h := dt / float(n)
	for i in n:
		force = (target - o) * K - ov * C - Vector2(al.x, al.z) * ACC_GAIN * K
		ov += force * h
		o += ov * h
	o = o.limit_length(MAX_OFF)
	st["p"] = p
	st["v"] = v
	st["yaw"] = yaw
	st["o"] = o
	st["ov"] = ov
	ch.set_meta(META, st)
	apply(ch, o)
	return o


static func apply(ch: Node3D, o: Vector2) -> void:
	var sw := Vector3(o.x, 0.0, o.y)
	for name in ["Robe", "Hair"]:
		var gi := ch.get_node_or_null("Armature/Skeleton3D/" + str(name)) as GeometryInstance3D
		if gi != null:
			gi.set_instance_shader_parameter("sway", sw)


## 远景回来时重置，避免把一段远距离位移当成猛加速
static func reset(ch: Node3D) -> void:
	ch.remove_meta(META)
	apply(ch, Vector2.ZERO)


## 袍后的脚：一只脚的脚掌落在另一只后面 BALL_GAP 以上（迈步后脚、蹬地抬脚），就把那只鞋整只隐去
## 或后脚抬离地面 LIFT_Y 且仍在后面 LIFT_GAP 以上（收腿时鞋底翘起），也隐去。
## （鞋材质按脚踝-脚掌中点半径 0.3 丢片元）。站立、下蹲、跪姿两脚前后相近，不隐。
const BALL_GAP := 0.3
const LIFT_GAP := 0.1    # 后脚抬起往前收腿时，鞋底翘起会顶出袍后
const LIFT_Y := 0.15
static func feet(ch: Node3D, enabled := true) -> int:
	var shoes := ch.get_node_or_null("Armature/Skeleton3D/Shoes") as GeometryInstance3D
	if shoes == null:
		return 0
	var sk := ch.get_node("Armature/Skeleton3D") as Skeleton3D
	var ids: Array = ch.get_meta("foot_ids", [])
	if ids.is_empty():
		ids = [sk.find_bone("foot_l"), sk.find_bone("ball_l"), sk.find_bone("foot_r"), sk.find_bone("ball_r")]
		ch.set_meta("foot_ids", ids)
	if int(ids[0]) < 0 or int(ids[3]) < 0:
		return 0
	var f: Array[Vector3] = [sk.get_bone_global_pose(int(ids[0])).origin, sk.get_bone_global_pose(int(ids[2])).origin]
	var b: Array[Vector3] = [sk.get_bone_global_pose(int(ids[1])).origin, sk.get_bone_global_pose(int(ids[3])).origin]
	var hidden := 0
	var keys := ["hide_a", "hide_b"]
	for s in 2:
		var gap := b[s].z - b[1 - s].z
		var behind := enabled and (gap < -BALL_GAP or (gap < -LIFT_GAP and f[s].y > LIFT_Y))
		if behind:
			hidden += 1
		var mid := (f[s] + b[s]) * 0.5
		shoes.set_instance_shader_parameter(keys[s], Vector4(mid.x, mid.y, mid.z, 1.0 if behind else 0.0))
	return hidden
