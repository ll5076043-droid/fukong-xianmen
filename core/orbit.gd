class_name Orbit
extends Camera3D
## R1 镜头：所有操作先改“目标值”，每帧平滑逼近；松手后带惯性滑行。
## 单指拖动：宗门 / 大地图平移（pan_mode）或旋转；双指：捏合缩放 + 扭转旋转 + 中点平移；
## 滚轮缩放。focus_at() 平滑飞到某点；follow 设一个返回位置的 Callable 即跟随。
## external_input = true 时不自己收输入，由场景的交互层调用 handle()。

var target := Vector3.ZERO
var yaw := 20.0
var pitch := -35.0
var dist := 55.0
var min_d := 20.0
var max_d := 95.0
var pan_mode := false
var bound := 100.0
var external_input := false
var auto_pitch := false            # 宗门：拉近时镜头放平，拉远时俯视
var pitch_near := -24.0
var pitch_far := -52.0
var follow: Callable = Callable()
## v89：双指同向上下拖 → 调俯仰（压低成第三人称平视，或抬高成俯视）；右键竖拖同理
var tilt := false
var pitch_min := -80.0
var pitch_max := -8.0
var pitch_curve := 0.5              # auto_pitch 曲线指数：越小越晚才放平
var tilt_off := 0.0                # auto_pitch 时叠加的手动俯仰偏移
var tilts := 0                     # 测试用：俯仰手势次数
## v89：地面高度（x, z）→ y；设了就让注视点贴地、镜头不钻进山里
var ground_of: Callable = Callable()
var smooth := 12.0                 # 越大越跟手
var _touches: Dictionary = {}
var _g_target := Vector3.ZERO
var _g_yaw := 20.0
var _g_pitch := -35.0
var _g_dist := 55.0
var _seen: Array = []
var _vel := Vector3.ZERO           # 平移惯性（世界单位/秒）
var _yaw_vel := 0.0
var _last_drag_ms := 0
var dragging := false
var shake_amp := 0.0               # R5b 震屏：当前振幅（世界单位）
var _shake_t := 0.0
var _shaking := false
var shakes := 0                    # 测试用：震屏次数


func _ready() -> void:
	current = true
	far = 900.0   # v76：八州大岛在 215–300 米外，远圈小岛到 380 米
	fov = 50.0
	var vr := get_viewport().get_visible_rect().size
	if vr.x > vr.y:
		# 横屏：竖直视角下画面更矮，拉近镜头保持主体大小
		dist = clampf(dist * 0.75, min_d, max_d)
	snap_goals()
	apply()


## 把目标值对齐到当前值（外部直接改了 yaw/dist 等时调用；_process 也会自动发现）
func snap_goals() -> void:
	_g_target = target
	_g_yaw = yaw
	_g_pitch = pitch
	_g_dist = dist
	_seen = [target, yaw, pitch, dist]


func apply() -> void:
	# 外部直接改了当前值再 apply：目标值跟着对齐，免得被拉回去
	if _seen.size() == 4 and (target != _seen[0] or yaw != _seen[1] or pitch != _seen[2] or dist != _seen[3]):
		snap_goals()
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0))
	look_at_from_position(target + b * Vector3(0, 0, dist), target, Vector3.UP)
	_seen = [target, yaw, pitch, dist]


func goal_dist() -> float:
	return _g_dist


func goal_target() -> Vector3:
	return _g_target


func goal_yaw() -> float:
	return _g_yaw


func set_goal(t: Variant = null, d: float = -1.0, y: float = INF) -> void:
	if t != null:
		_g_target = _clamp_t(t)
	if d > 0.0:
		_g_dist = clampf(d, min_d, max_d)
		_auto_pitch()
	if y != INF:
		_g_yaw = y


func focus_at(p: Vector3, d := -1.0) -> void:
	_vel = Vector3.ZERO
	follow = Callable()
	set_goal(p, d)


func _clamp_t(t: Vector3) -> Vector3:
	return Vector3(clampf(t.x, -bound, bound), t.y, clampf(t.z, -bound, bound))


func _auto_pitch() -> void:
	if auto_pitch:
		var k := clampf((_g_dist - min_d) / maxf(1.0, max_d - min_d), 0.0, 1.0)
		_g_pitch = clampf(lerpf(pitch_near, pitch_far, pow(k, pitch_curve)) + tilt_off, pitch_min, pitch_max)


## 俯仰：deg > 0 抬平（看向地平线），< 0 压成俯视
func tilt_by(deg: float) -> void:
	tilts += 1
	if auto_pitch:
		var k := clampf((_g_dist - min_d) / maxf(1.0, max_d - min_d), 0.0, 1.0)
		var base := lerpf(pitch_near, pitch_far, pow(k, pitch_curve))
		tilt_off = clampf(tilt_off + deg, pitch_min - base, pitch_max - base)
		_auto_pitch()
	else:
		_g_pitch = clampf(_g_pitch + deg, pitch_min, pitch_max)


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("镜头", _p0)


func _process_body(delta: float) -> void:
	# 外部（测试、旧代码）直接改了当前值：当作新的目标
	if _seen.size() == 4 and (target != _seen[0] or yaw != _seen[1] or pitch != _seen[2] or dist != _seen[3]):
		snap_goals()
	if follow.is_valid():
		var fp: Variant = follow.call()
		if fp is Vector3 and fp != Vector3.INF:
			_g_target = _clamp_t(fp + Vector3.UP * 1.2)
	if not dragging:
		if _vel.length() > 0.05:
			_g_target = _clamp_t(_g_target + _vel * delta)
			_vel *= exp(-4.5 * delta)
		else:
			_vel = Vector3.ZERO
		if absf(_yaw_vel) > 0.5:
			_g_yaw += _yaw_vel * delta
			_yaw_vel *= exp(-4.5 * delta)
		else:
			_yaw_vel = 0.0
	if ground_of.is_valid():
		var gy: float = ground_of.call(_g_target.x, _g_target.z)
		if is_finite(gy):
			_g_target.y = lerpf(_g_target.y, gy + 1.0, 1.0 - exp(-6.0 * delta))
		var cy: float = ground_of.call(global_position.x, global_position.z)
		if is_finite(cy) and global_position.y < cy + 3.0:
			if auto_pitch:
				tilt_off -= 30.0 * delta
				_auto_pitch()
			else:
				_g_pitch = maxf(pitch_min, _g_pitch - 30.0 * delta)
	var k := 1.0 - exp(-smooth * delta)
	var moved := target.distance_to(_g_target) > 0.002 or absf(yaw - _g_yaw) > 0.01 or absf(pitch - _g_pitch) > 0.01 or absf(dist - _g_dist) > 0.005
	if moved:
		target = target.lerp(_g_target, k)
		yaw = lerpf(yaw, _g_yaw, k)
		pitch = lerpf(pitch, _g_pitch, k)
		dist = lerpf(dist, _g_dist, k)
		_seen = [target, yaw, pitch, dist]
		apply()
	_update_shake(delta, moved)


## R5b 震屏：amp 约 0.2（轻）~ 1.0（重），随镜头距离放大；设置里可关
func shake(amp: float, secs := 0.45) -> void:
	if not AppSettings.get_b("shake"):
		return
	shakes += 1
	shake_amp = maxf(shake_amp, amp * clampf(dist / 40.0, 0.4, 2.5))
	_shake_t = maxf(_shake_t, secs)


func _update_shake(delta: float, moved: bool) -> void:
	if _shake_t <= 0.0:
		if _shaking:
			_shaking = false
			shake_amp = 0.0
			if not moved:
				apply()
		return
	_shake_t -= delta
	shake_amp *= exp(-5.0 * delta)
	if not moved:
		apply()
	_shaking = true
	var tt := Time.get_ticks_msec() * 0.001
	var off := Vector3(sin(tt * 53.0) + sin(tt * 31.0) * 0.5, cos(tt * 47.0) * 0.8, sin(tt * 41.0 + 1.3)) * shake_amp * 0.6
	global_position += global_basis * off


func _pan_vec(rel: Vector2) -> Vector3:
	return Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(-rel.x, 0, -rel.y) * _g_dist * 0.0025


func _drag(rel: Vector2) -> void:
	if pan_mode:
		var mv := _pan_vec(rel)
		_g_target = _clamp_t(_g_target + mv)
		var now := Time.get_ticks_msec()
		var dt := clampf((now - _last_drag_ms) / 1000.0, 0.008, 0.1)
		_last_drag_ms = now
		_vel = _vel.lerp(mv / dt, 0.5)
	else:
		_g_yaw -= rel.x * 0.3
		_g_pitch = clampf(_g_pitch - rel.y * 0.2, -75.0, -15.0)


func zoom_by(f: float) -> void:
	_g_dist = clampf(_g_dist * f, min_d, max_d)
	_auto_pitch()


func release() -> void:
	dragging = false
	if Time.get_ticks_msec() - _last_drag_ms > 90:
		_vel = Vector3.ZERO
	_vel = _vel.limit_length(_g_dist * 2.5)


func stop() -> void:
	_vel = Vector3.ZERO
	_yaw_vel = 0.0


func _unhandled_input(ev: InputEvent) -> void:
	if external_input:
		return
	handle(ev)


## 处理一条输入；返回是否用掉了
func handle(ev: InputEvent) -> bool:
	# v116：开启「触摸模拟鼠标」后，同一下触摸会再来一条模拟鼠标事件（device = -1）；场景输入只认真实触摸，避免点两次
	if ev is InputEventMouse and ev.device == InputEvent.DEVICE_ID_EMULATION:
		return false
	if ev is InputEventScreenTouch:
		var t: InputEventScreenTouch = ev
		if t.pressed:
			_touches[t.index] = t.position
			stop()
			dragging = true
			_last_drag_ms = Time.get_ticks_msec()
		else:
			_touches.erase(t.index)
			if _touches.is_empty():
				release()
		return true
	elif ev is InputEventScreenDrag:
		var d: InputEventScreenDrag = ev
		if follow.is_valid() and d.relative.length() > 2.0:
			follow = Callable()
		if _touches.size() >= 2 and _touches.has(d.index):
			var other := Vector2.ZERO
			for k in _touches:
				if k != d.index:
					other = _touches[k]
			var p0: Vector2 = _touches[d.index]
			var before := p0.distance_to(other)
			var after := d.position.distance_to(other)
			# 双指同向竖拖：两指距离几乎不变、主要是上下移动 → 俯仰
			if tilt and absf(d.relative.y) > 2.0 * absf(d.relative.x) and absf(after - before) < 0.5 * absf(d.relative.y):
				tilt_by(-d.relative.y * 0.12)
				_touches[d.index] = d.position
				_vel = Vector3.ZERO
				return true
			zoom_by(before / maxf(after, 1.0))
			# 扭转：两指连线的角度变化 → 旋转
			var a0 := (p0 - other).angle()
			var a1 := (d.position - other).angle()
			var da := wrapf(a1 - a0, -PI, PI)
			if absf(da) < 0.5:
				_g_yaw += rad_to_deg(da)
			# 中点平移（一半，因为另一指的事件会再算一半）
			if pan_mode:
				_g_target = _clamp_t(_g_target + _pan_vec(d.relative * 0.5))
			_vel = Vector3.ZERO
		else:
			_drag(d.relative)
		_touches[d.index] = d.position
		return true
	elif ev is InputEventMouseMotion:
		var m: InputEventMouseMotion = ev
		if m.button_mask & MOUSE_BUTTON_MASK_LEFT:
			if follow.is_valid():
				follow = Callable()
			_drag(m.relative)
			return true
		if m.button_mask & MOUSE_BUTTON_MASK_RIGHT:
			_g_yaw -= m.relative.x * 0.3
			if tilt:
				tilt_by(-m.relative.y * 0.2)
			return true
	elif ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		if mb.button_index == MOUSE_BUTTON_LEFT:
			dragging = mb.pressed
			if mb.pressed:
				stop()
				_last_drag_ms = Time.get_ticks_msec()
			else:
				release()
			return true
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			zoom_by(0.9)
			return true
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			zoom_by(1.1)
			return true
	elif ev is InputEventMagnifyGesture:
		zoom_by(1.0 / maxf(0.2, (ev as InputEventMagnifyGesture).factor))
		return true
	return false
