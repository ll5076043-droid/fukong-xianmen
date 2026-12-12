class_name Orbit
extends Camera3D
## 单指拖动：宗门里旋转、大地图里平移；双指捏合 / 滚轮缩放。

var target := Vector3.ZERO
var yaw := 20.0
var pitch := -35.0
var dist := 55.0
var min_d := 20.0
var max_d := 95.0
var pan_mode := false
var bound := 100.0
var _touches: Dictionary = {}


func _ready() -> void:
	current = true
	far = 600.0
	fov = 50.0
	var vr := get_viewport().get_visible_rect().size
	if vr.x > vr.y:
		# 横屏：竖直视角下画面更矮，拉近镜头保持主体大小
		dist = clampf(dist * 0.75, min_d, max_d)
	apply()


func apply() -> void:
	var b := Basis.from_euler(Vector3(deg_to_rad(pitch), deg_to_rad(yaw), 0.0))
	look_at_from_position(target + b * Vector3(0, 0, dist), target, Vector3.UP)


func _drag(rel: Vector2) -> void:
	if pan_mode:
		var mv := Basis(Vector3.UP, deg_to_rad(yaw)) * Vector3(-rel.x, 0, -rel.y) * dist * 0.0025
		target = Vector3(clampf(target.x + mv.x, -bound, bound), target.y, clampf(target.z + mv.z, -bound, bound))
	else:
		yaw -= rel.x * 0.3
		pitch = clampf(pitch - rel.y * 0.2, -75.0, -15.0)


func _unhandled_input(ev: InputEvent) -> void:
	if ev is InputEventScreenTouch:
		var t: InputEventScreenTouch = ev
		if t.pressed:
			_touches[t.index] = t.position
		else:
			_touches.erase(t.index)
	elif ev is InputEventScreenDrag:
		var d: InputEventScreenDrag = ev
		if _touches.size() >= 2 and _touches.has(d.index):
			var other := Vector2.ZERO
			for k in _touches:
				if k != d.index:
					other = _touches[k]
			var p0: Vector2 = _touches[d.index]
			var before := p0.distance_to(other)
			var after := d.position.distance_to(other)
			dist = clampf(dist * before / maxf(after, 1.0), min_d, max_d)
		else:
			_drag(d.relative)
		_touches[d.index] = d.position
		apply()
	elif ev is InputEventMouseMotion:
		var m: InputEventMouseMotion = ev
		if m.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_drag(m.relative)
			apply()
	elif ev is InputEventMouseButton:
		var mb: InputEventMouseButton = ev
		if mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_UP:
			dist = maxf(min_d, dist * 0.9)
			apply()
		elif mb.pressed and mb.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			dist = minf(max_d, dist * 1.1)
			apply()
