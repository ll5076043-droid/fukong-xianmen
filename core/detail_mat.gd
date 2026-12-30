class_name DetailMat
extends RefCounted
## v35：共享细节材质（建筑 / 浮岛各一个），画质切换时只改参数，不换材质、不重建网格。
## 低画质不采样贴图（与原来的纯顶点色一样）；中、高画质加 CC0 细节与凹凸。

static var _arch: ShaderMaterial
static var _island: ShaderMaterial
static var _q := "medium"
static var snow := 0.0
static var wet := 0.0
static var night := 0.0


static func _make(mode: int, rough: float) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = load("res://core/detail.gdshader")
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("base_rough", rough)
	m.set_shader_parameter("det_a", load("res://textures/detail_a.png"))
	m.set_shader_parameter("det_b", load("res://textures/detail_b.png"))
	_apply(m)
	return m


## R2：建筑改用 PBR 材质（core/arch.gdshader，筒瓦 / 木 / 石 / 粉墙的真实贴图与法线）
static func arch() -> ShaderMaterial:
	if _arch == null:
		var m := ShaderMaterial.new()
		m.shader = load("res://core/arch.gdshader")
		m.set_shader_parameter("mode", 0)
		m.set_shader_parameter("base_rough", 0.85)
		m.set_shader_parameter("roof_ao", load("res://art/archtex/roof_ao.jpg"))
		m.set_shader_parameter("roof_n", load("res://art/archtex/roof_nor.jpg"))
		for k in ["wood", "stone", "plaster"]:
			m.set_shader_parameter(k + "_a", load("res://art/archtex/%s_diff.jpg" % k))
			m.set_shader_parameter(k + "_n", load("res://art/archtex/%s_nor.jpg" % k))
		_apply(m)
		_arch = m
	return _arch


## R2：浮岛改用 PBR 地形材质（core/terrain.gdshader），参数名与旧材质一致（detail_on / bump / snow / wet）
static func island() -> ShaderMaterial:
	if _island == null:
		var m := ShaderMaterial.new()
		m.shader = load("res://core/terrain.gdshader")
		for k in [["grass", "Grass004"], ["ground", "Ground037"], ["rock", "Rock051"], ["dirt", "PavingStones070"]]:
			m.set_shader_parameter(k[0] + "_a", load("res://art/terrain/%s_diff.jpg" % k[1]))
			m.set_shader_parameter(k[0] + "_n", load("res://art/terrain/%s_nor.jpg" % k[1]))
		_apply(m)
		_island = m
	return _island


## R2：土路遮罩（世界 XZ 灰度图），由宗门场景按建筑位置生成
static func set_path_mask(tex: Texture2D, rect: Vector4) -> void:
	var m := island()
	m.set_shader_parameter("path_mask", tex)
	m.set_shader_parameter("path_rect", rect)


static func _apply(m: ShaderMaterial) -> void:
	m.set_shader_parameter("detail_on", 0.0 if _q == "low" else 1.0)
	m.set_shader_parameter("bump", 0.22 if _q == "high" else 0.14)
	m.set_shader_parameter("snow", snow)
	m.set_shader_parameter("wet", wet)


static func set_quality(q: String) -> void:
	_q = q
	for m in [_arch, _island]:
		if m != null:
			_apply(m)
	_glow()


## v37：夜里灯笼、炉火更亮一些
static func _glow() -> void:
	ArchGen.set_glow_boost((1.3 if _q == "high" else 1.0) * (1.0 + 0.35 * night))
	ArchGen.set_night(night)


## v37 天气覆盖：积雪 / 雨湿（0..1，由 SkyLook 逐渐推进），夜色（0..1）
static func set_weather(snow_amt: float, wet_amt: float, night_amt: float) -> void:
	snow = clampf(snow_amt, 0.0, 1.0)
	wet = clampf(wet_amt, 0.0, 1.0)
	night = clampf(night_amt, 0.0, 1.0)
	for m in [_arch, _island]:
		if m != null:
			m.set_shader_parameter("snow", snow)
			m.set_shader_parameter("wet", wet)
	_glow()


## 向目标值匀速推进：up / down 为每秒变化量（纯函数）
static func approach(cur: float, target: float, dt: float, up: float, down: float) -> float:
	if target > cur:
		return minf(target, cur + up * dt)
	return maxf(target, cur - down * dt)


static func enabled() -> bool:
	return _q != "low"
