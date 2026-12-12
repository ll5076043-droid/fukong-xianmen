class_name DetailMat
extends RefCounted
## v35：共享细节材质（建筑 / 浮岛各一个），画质切换时只改参数，不换材质、不重建网格。
## 低画质不采样贴图（与原来的纯顶点色一样）；中、高画质加 CC0 细节与凹凸。

static var _arch: ShaderMaterial
static var _island: ShaderMaterial
static var _q := "medium"


static func _make(mode: int, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://core/detail.gdshader")
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("base_rough", rough)
	m.set_shader_parameter("det_a", load("res://textures/detail_a.png"))
	m.set_shader_parameter("det_b", load("res://textures/detail_b.png"))
	_apply(m)
	return m


static func arch() -> ShaderMaterial:
	if _arch == null:
		_arch = _make(0, 0.85)
	return _arch


static func island() -> ShaderMaterial:
	if _island == null:
		_island = _make(1, 0.95)
	return _island


static func _apply(m: ShaderMaterial) -> void:
	m.set_shader_parameter("detail_on", 0.0 if _q == "low" else 1.0)
	m.set_shader_parameter("bump", 0.22 if _q == "high" else 0.14)


static func set_quality(q: String) -> void:
	_q = q
	for m in [_arch, _island]:
		if m != null:
			_apply(m)
	ArchGen.set_glow_boost(1.3 if q == "high" else 1.0)


static func enabled() -> bool:
	return _q != "low"
