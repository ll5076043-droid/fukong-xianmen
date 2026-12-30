class_name SkyLook
extends Node3D
## v25 天空与环境：渐变天空 + 云海 + 8 段昼夜 + 天气压暗 + ACES + 软阴影 + 三档画质 + 帧率自动降档。
## 昼夜跟宗门时辰走（S.t，0.30 = 宗门开局午后；小时 = (6 + t*24) % 24），参考页的 8 个关键帧按一天中的比例插值。
## 只做表现，不改任何游戏数值、存档或随机数。

## R0（v41）：天空换成 Poly Haven 实拍 HDR（CC0，qwantani 一整天同一地点 + kloofendal 阴天），
## 两张按时辰交叉淡入，阴雨再混入阴天图；环境光与反射都取自天空。
const SKY_FUNCS := """
uniform sampler2D tex_a : filter_linear, repeat_enable;
uniform sampler2D tex_b : filter_linear, repeat_enable;
uniform sampler2D tex_c : filter_linear, repeat_enable;
uniform float k = 0.0;
uniform float wx = 0.0;
uniform float exp_a = 1.0;
uniform float exp_b = 1.0;
uniform float exp_c = 1.0;
uniform float rot_a = 0.0;
uniform float rot_b = 0.0;
uniform float hdr_cap = 48.0;
vec3 pano(sampler2D t, vec3 d, float rot) {
	float th = atan(d.x, -d.z) - rot;
	vec2 uv = vec2(fract(0.5 + th / 6.2831853), acos(clamp(d.y, -1.0, 1.0)) / 3.1415927);
	return textureLod(t, uv, 0.0).rgb;
}
uniform float aur_k = 0.0;
uniform float aur_t = 0.0;
float aur_h(vec2 p) { return fract(sin(dot(p, vec2(41.3, 289.1))) * 43758.5); }
float aur_n(vec2 p) {
	vec2 i = floor(p);
	vec2 f = fract(p);
	f = f * f * (3.0 - 2.0 * f);
	return mix(mix(aur_h(i), aur_h(i + vec2(1.0, 0.0)), f.x), mix(aur_h(i + vec2(0.0, 1.0)), aur_h(i + vec2(1.0, 1.0)), f.x), f.y);
}
// R5 灵潮极光：天边流动光帘（青绿到淡紫），aur_k 为强度
vec3 aurora(vec3 d) {
	float a = atan(d.z, d.x);
	float y = d.y;
	float c = aur_n(vec2(a * 6.0 + aur_t * 0.05, aur_t * 0.1)) * 0.6 + aur_n(vec2(a * 17.0 - aur_t * 0.08, aur_t * 0.2)) * 0.4;
	float band = smoothstep(-0.5, -0.22, y) * (1.0 - smoothstep(0.25, 0.65, y));
	float rays = 0.55 + 0.45 * aur_n(vec2(a * 40.0, y * 3.0 - aur_t * 0.4));
	float m = pow(c, 2.2) * band * rays;
	vec3 col = mix(vec3(0.35, 1.0, 0.75), vec3(0.65, 0.5, 1.0), smoothstep(0.02, 0.5, y + 0.15 * c));
	return col * m * aur_k * 2.2;
}
// 宗门天际的雾色与山脚、云海一致，避免 HDR 下半球黑边。保留原始反射。
uniform bool jade_sky = false;
uniform vec3 horizon : source_color;
uniform vec3 zenith : source_color;
vec3 sky_at(vec3 d, bool background) {
	vec3 c = mix(pano(tex_a, d, rot_a) * exp_a, pano(tex_b, d, rot_b) * exp_b, k);
	if (wx > 0.001) { c = mix(c, pano(tex_c, d, rot_b) * exp_c, wx); }
	if (jade_sky && background) {
		vec3 air = mix(horizon, zenith, smoothstep(0.0, 0.38, d.y));
		c = mix(air, max(c, air * 0.65), smoothstep(0.0, 0.34, d.y));
	}
	if (aur_k > 0.001) { c += aurora(d); }
	return min(c, vec3(hdr_cap));
}
"""
const SKY_SHADER := "shader_type sky;\nrender_mode use_debanding;\n" + SKY_FUNCS + "void sky() { COLOR = sky_at(EYEDIR, !AT_CUBEMAP_PASS); }\n"
## 截图用（软件 Vulkan 跑不了天空的计算着色器）：一个大球面画同样的天空
const DOME_SHADER := "shader_type spatial;\nrender_mode unshaded, cull_front, depth_draw_never, fog_disabled;\n" + SKY_FUNCS + "varying vec3 dir;\nvoid vertex() { dir = normalize(VERTEX); }\nvoid fragment() { ALBEDO = sky_at(normalize(dir), true); }\n"

## HDR 关键帧：f=一天中的比例；el/th=太阳（月亮）仰角与水平方位（度，th 按 atan(x,-z)）；ex=曝光倍数；src_th=图里太阳所在方位
const HDRI := {
	"night": {"file": "qwantani_night_puresky_2k.hdr", "ex": 0.05, "src_th": 101.6},
	"dawn": {"file": "qwantani_dawn_puresky_2k.hdr", "ex": 0.55, "src_th": 34.8},
	"noon": {"file": "qwantani_noon_puresky_2k.hdr", "ex": 0.85, "src_th": 36.2},
	"late": {"file": "qwantani_late_afternoon_puresky_2k.hdr", "ex": 0.9, "src_th": 36.2},
	"sunset": {"file": "qwantani_sunset_puresky_2k.hdr", "ex": 0.42, "src_th": 36.2},
	"overcast": {"file": "kloofendal_overcast_puresky_2k.hdr", "ex": 0.75, "src_th": 35.5}}
const SKY_KEYS := [
	{"f": 0.00, "id": "night", "el": 55.0, "th": 150.0},
	{"f": 0.17, "id": "night", "el": 55.0, "th": 150.0},
	{"f": 0.265, "id": "dawn", "el": 9.5, "th": 100.0},
	{"f": 0.36, "id": "noon", "el": 49.6, "th": 130.0},
	{"f": 0.60, "id": "noon", "el": 49.6, "th": 150.0},
	{"f": 0.70, "id": "late", "el": 19.3, "th": 175.0},
	{"f": 0.765, "id": "sunset", "el": 6.0, "th": 195.0},
	{"f": 0.86, "id": "night", "el": 55.0, "th": 150.0},
	{"f": 1.00, "id": "night", "el": 55.0, "th": 150.0}]
## v115：太阳自己的轨迹（只管白天，和天空图里画的太阳对齐）；落到地平线下 1° 时交给月亮，交接时两边亮度都是 0，影子不再甩
const SUN_PATH := [
	[0.17, -12.0, 90.0], [0.235, -1.0, 96.0], [0.265, 9.5, 100.0], [0.36, 49.6, 130.0], [0.60, 49.6, 150.0],
	[0.70, 19.3, 175.0], [0.765, 6.0, 195.0], [0.80, -1.0, 200.0], [0.86, -12.0, 205.0]]
## 月亮固定在夜空图里画的位置
const MOON_EL := 55.0
const MOON_TH := 150.0
const MOON_E := 0.45
const WX_OVERCAST := {"clear": 0.0, "mist": 0.45, "rain": 0.85, "snow": 0.6, "storm": 1.0}
static var _hdr_cache: Dictionary = {}


static func hdri_tex(id: String) -> Texture2D:
	if not _hdr_cache.has(id):
		_hdr_cache[id] = load("res://art/hdri/" + str(HDRI[id]["file"]))
	return _hdr_cache[id]


## 太阳方向（单位向量，指向太阳）：th 按 atan(x,-z)
static func dir_of(el_deg: float, th_deg: float) -> Vector3:
	var el := deg_to_rad(el_deg)
	var th := deg_to_rad(th_deg)
	return Vector3(sin(th) * cos(el), sin(el), -cos(th) * cos(el))


## 时辰 → 两张 HDR、混合比例、太阳仰角方位（纯函数，便于测试）
static func sky_sample(f: float) -> Dictionary:
	f = fposmod(f, 1.0)
	var i := 0
	while i < SKY_KEYS.size() - 2 and f > float(SKY_KEYS[i + 1]["f"]):
		i += 1
	var a: Dictionary = SKY_KEYS[i]
	var b: Dictionary = SKY_KEYS[i + 1]
	var k := clampf((f - float(a["f"])) / maxf(0.0001, float(b["f"]) - float(a["f"])), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return {"a": a["id"], "b": b["id"], "k": k, "th_a": float(a["th"]), "th_b": float(b["th"]),
		"el": lerpf(float(a["el"]), float(b["el"]), k), "th": lerpf(float(a["th"]), float(b["th"]), k)}


## 宗门远山：两条封闭山脊合在一个不透明网格中。横向随镜头平移，
## 高度仍在世界空间，拉高时山脚自然隐入云海。UV.x 为远近层，UV.y 为山脊明暗。
const RIDGE_STEPS := 512
const RIDGE_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, fog_disabled;
uniform vec3 mist : source_color;
uniform vec3 jade : source_color;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
varying float altitude;
void vertex() {
	altitude = VERTEX.y;
}
void fragment() {
	float veil = texture(noise_tex, vec2(UV2.x, altitude * 0.012)).r;
	float ink = smoothstep(1.0, 55.0, altitude + (veil - 0.5) * 19.0);
	ink *= mix(0.85, 0.42, UV.x) * (0.78 + UV.y * 0.22);
	ALBEDO = mix(mist, jade, ink);
}
"""
static var _ridges: ArrayMesh
var mountains: MeshInstance3D
var _ridge_mat: ShaderMaterial


static func ridge_mesh() -> ArrayMesh:
	if _ridges != null:
		return _ridges
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for layer in 2:
		var radius := 235.0 if layer == 0 else 390.0
		var start := layer * (RIDGE_STEPS + 1) * 2
		for i in RIDGE_STEPS + 1:
			var u := float(i) / RIDGE_STEPS
			var a := float(i % RIDGE_STEPS) * TAU / RIDGE_STEPS
			var dir := Vector3(cos(a), 0.0, sin(a))
			var s := 123.0 + layer * 17.0
			var mass := IslandGen.vnoise(dir.x * 6.0, dir.z * 6.0, s)
			var spire := IslandGen.vnoise(dir.x * 21.0, dir.z * 21.0, s + 1.0)
			var grain := IslandGen.h2(i % RIDGE_STEPS, layer, s)
			var height := 16.0 + 36.0 * mass + 31.0 * spire * spire + grain * 4.0
			if layer == 1:
				height *= 1.95
			for y in [-1.0, height]:
				st.set_uv(Vector2(layer, spire))
				st.set_uv2(Vector2(u * 8.0, 0.0))
				st.add_vertex(dir * radius + Vector3.UP * y)
			if i > 0:
				var j := start + (i - 1) * 2
				for index in [j, j + 1, j + 2, j + 2, j + 1, j + 3]:
					st.add_index(index)
	_ridges = st.commit()
	return _ridges


func _build_mountains() -> void:
	mountains = MeshInstance3D.new()
	mountains.name = "JadeRidges"
	mountains.mesh = ridge_mesh()
	mountains.position.y = sea_y
	mountains.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_ridge_mat = ShaderMaterial.new()
	_ridge_mat.shader = Shader.new()
	_ridge_mat.shader.code = RIDGE_SHADER
	_ridge_mat.set_shader_parameter("noise_tex", sea_noise())
	mountains.material_override = _ridge_mat
	add_child(mountains)


const SEA_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_opaque;
uniform vec3 col_a : source_color = vec3(1.0);
uniform vec3 col_b : source_color = vec3(0.71, 0.78, 0.88);
uniform vec3 hor : source_color = vec3(0.81, 0.90, 0.96);
uniform vec3 light_dir = vec3(0.3, 0.6, 0.45);
uniform vec3 light_col : source_color = vec3(1.0, 0.95, 0.85);
uniform float glint = 0.5;
uniform float t = 0.0;
uniform int octaves = 3;
uniform bool jade_sea = false;
uniform float aur_k = 0.0;
uniform float aur_t = 0.0;
uniform float gaps = 0.0;   // v77：云海开出云隙，透出下面的九州大地（0 = 不透）
varying vec3 wp;
uniform sampler2D noise_tex : filter_linear_mipmap, repeat_enable;
// v31：值噪声改为查一张可平铺的噪声贴图（原来每像素 2×octaves 次 sin 哈希，全屏云海是最大的像素开销）
float vnoise(vec2 p) { return texture(noise_tex, p * 0.125).r; }
float fbm(vec2 p) {
	float v = 0.0; float a = 0.5;
	for (int k = 0; k < 4; k++) { if (k >= octaves) break; v += vnoise(p) * a; p *= 2.07; a *= 0.5; }
	return v / (1.0 - pow(0.5, float(octaves))) * 0.94;
}
void vertex() { wp = (MODEL_MATRIX * vec4(VERTEX, 1.0)).xyz; }
void fragment() {
	// 两层以不同尺度和速度漂移，均衡档仍只取四次噪声。
	vec2 p = wp.xz * (jade_sea ? vec2(0.044, 0.068) : vec2(0.018)) + vec2(t * 0.006, t * 0.003);
	float broad = fbm(p);
	float fine = fbm(p * 2.3 + vec2(5.2, 1.3) - t * 0.004);
	float n = broad * 0.7 + fine * 0.3;
	float v = jade_sea ? smoothstep(0.30, 0.62, n) : smoothstep(0.28, 0.78, n);
	vec3 c = mix(col_b, col_a, v);
	// v37：日光 / 月光在云顶上的一片亮光，远处融进地平线
	vec3 vd = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 hv = normalize(vd + normalize(light_dir));
	float sp = pow(max(hv.y, 0.0), 90.0) * v;
	c += light_col * sp * glint;
	float dist = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	float haze = jade_sea ? smoothstep(105.0, 235.0, dist) : smoothstep(260.0, 640.0, dist) * 0.85;
	c = mix(c, hor, haze);
	// R5 灵潮：云海上映出流动的极光带
	if (aur_k > 0.001) {
		float rib = vnoise(vec2(wp.x * 0.07 + aur_t * 0.25, wp.z * 0.014 - aur_t * 0.08));
		float rib2 = vnoise(vec2(wp.x * 0.2 - aur_t * 0.4, wp.z * 0.03));
		float m = pow(smoothstep(0.35, 0.85, rib), 1.5) * (0.5 + 0.5 * rib2) * (0.35 + 0.65 * v);
		vec3 ac = mix(vec3(0.3, 1.0, 0.72), vec3(0.62, 0.5, 1.0), smoothstep(0.3, 0.8, rib2));
		c += ac * m * aur_k * 3.0;
	}
	ALBEDO = c;
	if (gaps > 0.001) {
		float hole = 1.0 - smoothstep(0.30, 0.52, n);
		ALPHA = 1.0 - gaps * hole * (1.0 - haze);
	}
}
"""

## 参考页的 8 段：t=一天中的比例（0 = 子夜）
const KEYS := [
	{"t": 0.00, "top": "070b22", "hor": "1a2350", "sun": "9fb4ff", "sea": ["3a4a78", "1d2648"], "amb": 0.45, "n": 1.0},
	{"t": 0.17, "top": "070b22", "hor": "1a2350", "sun": "9fb4ff", "sea": ["3a4a78", "1d2648"], "amb": 0.45, "n": 1.0},
	{"t": 0.22, "top": "1a2450", "hor": "5a5a8a", "sun": "ffb38a", "sea": ["8a8ab0", "4a5080"], "amb": 0.55, "n": 0.75},
	{"t": 0.27, "top": "5a86c0", "hor": "ffc89a", "sun": "ffcf9a", "sea": ["ffe6d0", "c8b0c0"], "amb": 0.90, "n": 0.15},
	{"t": 0.36, "top": "5aa2e0", "hor": "cfe6f5", "sun": "fff2d8", "sea": ["ffffff", "b4c8e0"], "amb": 1.0, "n": 0.0},
	{"t": 0.62, "top": "5aa2e0", "hor": "d5e9f5", "sun": "fff2d8", "sea": ["ffffff", "b4c8e0"], "amb": 1.0, "n": 0.0},
	{"t": 0.71, "top": "4a6aa8", "hor": "ffab80", "sun": "ffb070", "sea": ["ffd8c0", "c89ab0"], "amb": 0.85, "n": 0.05},
	{"t": 0.78, "top": "1c2050", "hor": "7a5a8a", "sun": "ff9a7a", "sea": ["8a7aa8", "4a4878"], "amb": 0.55, "n": 0.6},
	{"t": 0.86, "top": "070b22", "hor": "1a2350", "sun": "9fb4ff", "sea": ["3a4a78", "1d2648"], "amb": 0.45, "n": 1.0},
	{"t": 1.00, "top": "070b22", "hor": "1a2350", "sun": "9fb4ff", "sea": ["3a4a78", "1d2648"], "amb": 0.45, "n": 1.0}]
## v115：按时辰调色（饱和度、对比度）：晨暖、午清、暮金、夜青。重制 M3：正午环境光 1.15→1.0，日照面与阴影面拉开
const GRADE := [[0.0, 0.86, 1.03], [0.22, 0.95, 1.04], [0.29, 1.12, 1.06], [0.40, 1.06, 1.05], [0.62, 1.06, 1.05], [0.73, 1.15, 1.07], [0.80, 1.0, 1.05], [0.88, 0.86, 1.03], [1.0, 0.86, 1.03]]
const WX_DIM := {"clear": 0.0, "mist": 0.25, "rain": 0.4, "snow": 0.15, "storm": 0.6}
const QUALITY_NAMES := {"low": "流畅", "medium": "均衡", "high": "精致"}

var profile := "sect"           # sect / map
var sea_y := -26.0
var _wx_acc := 0.0
var sea_size := 1400.0
var shadow_dist := 90.0
var env: Environment
var sun: DirectionalLight3D
var sea: MeshInstance3D
var _sky_mat: ShaderMaterial
var use_dome := false
var _dome: MeshInstance3D
var _sky_ids := ["", ""]
var _last_k := -1.0
var _last_wx := -1.0
## v73：天气对天色的影响（阴天程度、压暗）平滑过渡，换天气时约 WX_FADE 秒渐变，不再一帧跳变
const WX_FADE := 35.0
var wx_over_s := -1.0
var wx_dim_s := -1.0
var _sea_mat: ShaderMaterial
var _quality := ""
var _t_acc := 0.0
var _clock := 0.0
var fixed_day_frac := -1.0      # 测试/截图用：>=0 时固定时辰
var auto_quality := true
var _fps_n := 0
var _fps_sum := 0.0
var _warm := 4.0
var _toast: Label
var _toast_t := 0.0
## v115：低太阳（晨昏）的程度 0..1，给假光柱用
var golden := 0.0
var shafts: SunShafts


static func create(parent: Node, prof: String, sea_height: float, shadow_distance: float) -> SkyLook:
	var s := SkyLook.new()
	s.name = "SkyLook"
	s.profile = prof
	s.sea_y = sea_height
	s.shadow_dist = shadow_distance
	parent.add_child(s)
	return s


func _ready() -> void:
	var args := OS.get_cmdline_args() + OS.get_cmdline_user_args()
	# 测试脚本、录屏、无头运行都不做自动降档（软件渲染帧率不代表真机）
	if "--script" in args or "-s" in args or "--no-auto-quality" in args or Engine.get_write_movie_path() != "" or DisplayServer.get_name() == "headless":
		auto_quality = false
	# 截图工具用：固定时辰（设备上不会设这个环境变量）
	var fx := OS.get_environment("FUKONG_DAYFRAC")
	if fx != "":
		fixed_day_frac = float(fx)
	env = Environment.new()
	_sky_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	_sky_mat.shader = sh
	_sky_mat.set_shader_parameter("tex_c", hdri_tex("overcast"))
	_sky_mat.set_shader_parameter("exp_c", float(HDRI["overcast"]["ex"]))
	use_dome = OS.get_environment("FUKONG_SKY_DOME") == "1"
	if use_dome:
		# 软件 Vulkan 截图：天空画在球面上，环境光用颜色近似
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0.5, 0.6, 0.75)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
		_dome = MeshInstance3D.new()
		_dome.name = "SkyDome"
		var sm := SphereMesh.new()
		sm.radius = 1800.0
		sm.height = 3600.0
		sm.radial_segments = 64
		sm.rings = 32
		_dome.mesh = sm
		var dm := ShaderMaterial.new()
		var dsh := Shader.new()
		dsh.code = DOME_SHADER
		dm.shader = dsh
		dm.render_priority = -100
		_dome.material_override = dm
		_dome.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_dome.extra_cull_margin = 4000.0
		add_child(_dome)
		_sky_mat = dm
		_sky_mat.set_shader_parameter("tex_c", hdri_tex("overcast"))
		_sky_mat.set_shader_parameter("exp_c", float(HDRI["overcast"]["ex"]))
	else:
		env.background_mode = Environment.BG_SKY
		var sky := Sky.new()
		sky.sky_material = _sky_mat
		sky.radiance_size = Sky.RADIANCE_SIZE_128
		sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
		env.sky = sky
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
		env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.tonemap_mode = Environment.TONE_MAPPER_AGX
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 170.0 if profile == "sect" else 420.0
	env.fog_depth_end = 900.0 if profile == "sect" else 1500.0
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	env.fog_aerial_perspective = 0.6
	env.glow_enabled = true
	env.glow_intensity = 0.55
	env.glow_bloom = 0.04
	env.glow_hdr_threshold = 1.1
	env.glow_blend_mode = Environment.GLOW_BLEND_MODE_SOFTLIGHT
	env.adjustment_enabled = true
	env.adjustment_saturation = 1.12 if profile == "map" else 1.06
	env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_blend_splits = true
	sun.directional_shadow_max_distance = shadow_dist
	sun.shadow_bias = 0.03
	sun.shadow_normal_bias = 1.0
	add_child(sun)
	sea = MeshInstance3D.new()
	sea.name = "CloudSea"
	var pm := PlaneMesh.new()
	pm.size = Vector2(sea_size, sea_size)
	sea.mesh = pm
	_sea_mat = ShaderMaterial.new()
	var ss := Shader.new()
	ss.code = SEA_SHADER
	_sea_mat.shader = ss
	_sea_mat.set_shader_parameter("noise_tex", sea_noise())
	sea.material_override = _sea_mat
	sea.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	sea.position = Vector3(0, sea_y, 0)
	add_child(sea)
	if profile == "sect":
		_sky_mat.set_shader_parameter("jade_sky", true)
		_build_mountains()
		shafts = SunShafts.new()
		shafts.name = "SunShafts"
		add_child(shafts)
	var layer := CanvasLayer.new()
	layer.layer = 50
	add_child(layer)
	_toast = Label.new()
	_toast.visible = false
	_toast.add_theme_color_override("font_color", Color(1, 0.96, 0.85))
	_toast.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.8))
	_toast.add_theme_constant_override("outline_size", 6)
	_toast.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP, Control.PRESET_MODE_MINSIZE, 96)
	layer.add_child(_toast)
	apply_quality(AppSettings.get_s("quality"))
	update_daynight(day_frac())
	var wx0 := weather()
	snow_amt = 1.0 if wx0 == "snow" else 0.0
	wet_amt = 1.0 if wx0 == "rain" or wx0 == "storm" else 0.0
	DetailMat.set_weather(snow_amt, wet_amt, night_amt)


static var _noise: NoiseTexture2D


## 云海噪声贴图：256×256 可平铺值噪声，一张贴图 8×8 个格子（对应原着色器 vnoise 的频率），全局共用一份
static func sea_noise() -> NoiseTexture2D:
	if _noise == null:
		var fn := FastNoiseLite.new()
		fn.noise_type = FastNoiseLite.TYPE_VALUE_CUBIC
		fn.frequency = 8.0 / 256.0
		fn.fractal_type = FastNoiseLite.FRACTAL_NONE
		fn.seed = 7
		_noise = NoiseTexture2D.new()
		_noise.width = 256
		_noise.height = 256
		_noise.seamless = true
		_noise.generate_mipmaps = true
		_noise.noise = fn
	return _noise


## 一天中的比例（0 = 子夜）
func day_frac() -> float:
	if fixed_day_frac >= 0.0:
		return fixed_day_frac
	var rt: Variant = get_parent().get("runtime") if get_parent() != null else null
	if rt == null or rt.state == null:
		return 0.45
	# v75：一天 6 分钟（DayClock 把 4 个 90 秒模拟日折成 1 个可见日）
	var h := fmod(6.0 + DayClock.sect_frac(rt.state) * 24.0, 24.0)
	return h / 24.0


func weather() -> String:
	var rt: Variant = get_parent().get("runtime") if get_parent() != null else null
	if rt == null or rt.state == null:
		return "clear"
	return str(rt.state.get("wx", "clear"))


## 关键帧插值；返回本帧用到的全部颜色与强度（纯函数，便于测试）
static func sample(f: float, wx := "clear", dim_override := -1.0) -> Dictionary:
	f = fposmod(f, 1.0)
	var i := 0
	while i < KEYS.size() - 2 and f > float(KEYS[i + 1]["t"]):
		i += 1
	var a: Dictionary = KEYS[i]
	var b: Dictionary = KEYS[i + 1]
	var k := (f - float(a["t"])) / maxf(0.0001, float(b["t"]) - float(a["t"]))
	k = k * k * (3.0 - 2.0 * k)
	var c := func(x: String, y: String) -> Color: return Color(x).lerp(Color(y), k)
	# v115：夜色、灯光、天空图共用同一条时间轴（原来三套时钟，黄昏只有约 16 秒且灯光先于天空变夜）
	var night := lerpf(float(a["n"]), float(b["n"]), k)
	var sp := sun_path(f)
	var out := {"top": c.call(a["top"], b["top"]), "hor": c.call(a["hor"], b["hor"]), "sun": c.call(a["sun"], b["sun"]),
		"sea_a": c.call(a["sea"][0], b["sea"][0]), "sea_b": c.call(a["sea"][1], b["sea"][1]),
		"amb": lerpf(float(a["amb"]), float(b["amb"]), k), "night": night, "is_night": night >= 0.5,
		"sun_el": float(sp["el"]), "sun_th": float(sp["th"])}
	out["sun_w"] = smoothstep(-1.0, 5.0, float(sp["el"]))
	out["moon_w"] = 1.0 - smoothstep(-7.0, -1.0, float(sp["el"]))
	out["sun_energy"] = clampf(0.25 + sin(deg_to_rad(maxf(float(sp["el"]), 0.0))) * 3.0, 0.0, 2.65) * float(out["sun_w"]) + MOON_E * float(out["moon_w"])
	out["sun_dir"] = dir_of(maxf(float(sp["el"]), 2.0), float(sp["th"])) if float(sp["el"]) > -1.0 else dir_of(MOON_EL, MOON_TH)
	var g := _grade(f)
	out["sat"] = g.x
	out["con"] = g.y
	var dim: float = WX_DIM.get(wx, 0.0) if dim_override < 0.0 else dim_override
	if dim > 0.0:
		var grey := Color(0.55, 0.58, 0.63)
		for key in ["top", "hor", "sea_a", "sea_b"]:
			out[key] = (out[key] as Color).lerp(grey * (out[key] as Color).get_luminance() * 1.6, dim)
		out["sun_energy"] *= 1.0 - dim * 0.6
		out["amb"] *= 1.0 - dim * 0.25
	return out


## v115：太阳仰角与方位（白天的轨迹）
static func sun_path(f: float) -> Dictionary:
	f = fposmod(f, 1.0)
	if f <= float(SUN_PATH[0][0]) or f >= float(SUN_PATH[SUN_PATH.size() - 1][0]):
		return {"el": -12.0, "th": 150.0}
	var i := 0
	while i < SUN_PATH.size() - 2 and f > float(SUN_PATH[i + 1][0]):
		i += 1
	var a: Array = SUN_PATH[i]
	var b: Array = SUN_PATH[i + 1]
	var k := clampf((f - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0])), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return {"el": lerpf(float(a[1]), float(b[1]), k), "th": lerpf(float(a[2]), float(b[2]), k)}


static func _grade(f: float) -> Vector2:
	f = fposmod(f, 1.0)
	var i := 0
	while i < GRADE.size() - 2 and f > float(GRADE[i + 1][0]):
		i += 1
	var a: Array = GRADE[i]
	var b: Array = GRADE[i + 1]
	var k := clampf((f - float(a[0])) / maxf(0.0001, float(b[0]) - float(a[0])), 0.0, 1.0)
	k = k * k * (3.0 - 2.0 * k)
	return Vector2(lerpf(float(a[1]), float(b[1]), k), lerpf(float(a[2]), float(b[2]), k))


func update_daynight(f: float) -> void:
	if wx_dim_s < 0.0:
		wx_fade(999.0)
	var s := sample(f, weather(), wx_dim_s)
	var k := sky_sample(f)
	var wx := wx_over_s
	# 天空：只在换图时换贴图；曝光/混合每帧平滑
	if _sky_ids[0] != k["a"]:
		_sky_ids[0] = k["a"]
		_sky_mat.set_shader_parameter("tex_a", hdri_tex(k["a"]))
		_sky_mat.set_shader_parameter("exp_a", float(HDRI[k["a"]]["ex"]))
	if _sky_ids[1] != k["b"]:
		_sky_ids[1] = k["b"]
		_sky_mat.set_shader_parameter("tex_b", hdri_tex(k["b"]))
		_sky_mat.set_shader_parameter("exp_b", float(HDRI[k["b"]]["ex"]))
	# 每张图转到自己的太阳方位上
	_sky_mat.set_shader_parameter("rot_a", deg_to_rad(float(k["th_a"]) - float(HDRI[k["a"]]["src_th"])))
	_sky_mat.set_shader_parameter("rot_b", deg_to_rad(float(k["th_b"]) - float(HDRI[k["b"]]["src_th"])))
	# 天空参数变化够大才推（每次推都会让天空环境光重新计算）
	if absf(float(k["k"]) - _last_k) > 0.004 or absf(wx - _last_wx) > 0.004 or k["k"] == 0.0 or k["k"] == 1.0:
		_last_k = float(k["k"])
		_last_wx = wx
		_sky_mat.set_shader_parameter("k", k["k"])
		_sky_mat.set_shader_parameter("wx", wx)
		if profile == "sect":
			_sky_mat.set_shader_parameter("horizon", s["hor"])
			_sky_mat.set_shader_parameter("zenith", s["top"])
	_sea_mat.set_shader_parameter("col_a", s["sea_a"])
	var night := float(s["night"])
	var shade: Color = s["sea_b"]
	if mountains != null:
		var horizon: Color = s["hor"]
		var ink := Color("236963").lerp(Color("101d39"), night)
		ink = ink.lerp(horizon, 0.12 + wx * 0.4)
		shade = shade.lerp(ink, 0.32)
		_ridge_mat.set_shader_parameter("mist", horizon)
		_ridge_mat.set_shader_parameter("jade", ink)
	_sea_mat.set_shader_parameter("col_b", shade)
	if use_dome:
		env.ambient_light_color = (s["hor"] as Color).lerp(Color.WHITE, 0.4)
		env.ambient_light_energy = s["amb"] * 0.32
	else:
		# 宗门下方是云海。补上 HDR 下半球缺少的漫反射，保留天空反射。
		if profile == "sect":
			env.ambient_light_color = (s["hor"] as Color).lerp(Color("ccdfed"), 0.28)
			env.ambient_light_sky_contribution = 0.77
		# v75：晴天白昼环境光压低一点、偏天青，阳光更暖更强 → 明暗对比和立体感（阴雨、夜里不变）
		var clear_day := (1.0 - night) * (1.0 - wx)
		# v115：夜里环境光不再是白天的 2.6 倍（一入夜就发平发灰）；改由月光 + 稍提曝光保证看得清
		# v116：雨夜镜头拉近时地面发白、像阴天白昼（云机实测，宗主 2026-12-28 定改）：雨夜环境光再压约 24%（雷暴约 36%）、曝光不再提
		env.ambient_light_energy = lerpf(1.0, 1.65, night) * (1.0 - wx * 0.28) * (1.0 - 0.16 * clear_day) * (1.0 - 0.6 * wx * night)
		if profile == "sect":
			env.ambient_light_color = (env.ambient_light_color as Color).lerp(Color("bcd6ee"), 0.25 * clear_day)
			# 重制 M3：夜里环境光偏冷月色（草地不再像白天的绿），暖意只留给窗光和灯
			env.ambient_light_color = (env.ambient_light_color as Color).lerp(Color("8ea4d6"), 0.35 * night)
	# 阳光：白天 3 左右（HDR），傍晚变暖，夜里月光冷而弱；阴雨压暗
	# v115：太阳按自己的轨迹落下、亮度降到 0，再由月亮接手（同一盏灯，交接瞬间亮度为 0，影子方向的跳变看不见）
	var el := float(s["sun_el"])
	var sun_w := float(s["sun_w"])
	var moon_w := float(s["moon_w"])
	var day_e := clampf(0.25 + sin(deg_to_rad(maxf(el, 0.0))) * 3.0, 0.0, 2.3 + 0.35 * (1.0 - wx))
	var sun_e := (day_e * sun_w + MOON_E * moon_w) * (1.0 - wx * 0.7)
	sun.light_energy = sun_e * (1.0 if profile == "sect" else 1.1)
	var warm := clampf((25.0 - el) / 20.0, 0.0, 1.0)
	sun.light_color = Color(0.62, 0.71, 1.0) if el <= -1.0 else Color(1.0, 0.94, 0.84).lerp(Color(1.0, 0.72, 0.48), warm)
	# v75：影子不再死黑，留一点透光（模拟天光反弹）；阴天影子更淡
	sun.shadow_opacity = lerpf(0.92, 0.65, wx)
	env.fog_light_color = s["hor"]
	# v74：阴雨天雾气压近，远处岛屿和山影隐进雨幕；雾色偏冷灰
	if profile == "sect":
		# 雷暴整体再压暗一点（曝光），阴雨更沉
		env.tonemap_exposure = (1.0 - 0.16 * wx * wx) * lerpf(1.0, 1.12 - 0.3 * wx, night)
		env.fog_depth_begin = lerpf(170.0, 38.0, wx)
		env.fog_depth_end = lerpf(900.0, 300.0, wx)
		env.fog_light_color = (s["hor"] as Color).lerp(Color(0.62, 0.66, 0.7).lerp(Color(0.16, 0.18, 0.24), night), wx * 0.55)
	_sea_mat.set_shader_parameter("hor", s["hor"])
	# 海面高光：日光、月光按夜色平滑混合（原来入夜那一帧直接切）
	var sd := dir_of(maxf(el, 12.0), float(s["sun_th"]))
	var md := dir_of(MOON_EL, MOON_TH)
	_sea_mat.set_shader_parameter("light_dir", sd.lerp(md, night).normalized())
	_sea_mat.set_shader_parameter("light_col", (s["sun"] as Color).lerp(Color(0.75, 0.82, 1.0), night))
	_sea_mat.set_shader_parameter("glint", lerpf(0.55, 0.35, night) * (1.0 - wx))
	env.adjustment_saturation = float(s["sat"]) * (1.06 if profile == "map" else 1.0) * (1.0 - 0.12 * wx)
	env.adjustment_contrast = float(s["con"])
	night_amt = night
	golden = clampf(1.0 - absf(el - 9.0) / 10.0, 0.0, 1.0) * sun_w * (1.0 - wx)
	var d: Vector3 = s["sun_dir"]
	sun.look_at_from_position(d * 150.0, Vector3.ZERO, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)
	if shafts != null:
		shafts.update(d, s["sun"], golden)


## 三档画质：low 关阴影、3D 渲染 0.75 倍、云海 2 层噪声；medium 软阴影 + 2×MSAA；high 4×MSAA + 柔和阴影 + 泛光
func apply_quality(q: String) -> void:
	if not (q in QUALITY_NAMES):
		q = "medium"
	_quality = q
	if mountains != null:
		mountains.visible = q != "low"
		_sea_mat.set_shader_parameter("jade_sea", mountains.visible)
	var vp := get_viewport()
	sun.shadow_enabled = q != "low"
	sun.shadow_blur = 1.4 if q == "medium" else 2.0   # v75：影子边缘更柔（同一滤波档，只是模糊半径）
	env.glow_enabled = q != "low"
	if shafts != null:
		shafts.visible = q != "low"
	DetailMat.set_quality(q)
	_sea_mat.set_shader_parameter("octaves", 1 if q == "low" else (2 if q == "medium" else 3))
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_HARD if q == "low" else (RenderingServer.SHADOW_QUALITY_SOFT_LOW if q == "medium" else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM))
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_DISABLED if q == "low" else (Viewport.MSAA_2X if q == "medium" else Viewport.MSAA_4X)
		# v31：手机屏原生分辨率很高，3D 不必按原生渲染；UI 仍是原生清晰度
		vp.scaling_3d_scale = scale_for(q)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR
	Engine.max_fps = AppSettings.engine_fps()


## v57：恢复 v55 的分辨率（流畅 0.75，均衡/精致 原生）；v56 降到 0.6/0.8 实机反馈更差
static func scale_for(q: String) -> float:
	return 0.75 if q == "low" else 1.0


func current_quality() -> String:
	return _quality


## 帧率自动降档的判定（纯函数）：平均帧率低于 28 且不是最低档就降一档
## v56：门槛跟帧率上限走（上限 60 时低于 48、上限 30 时低于 24 才降档），原来固定 24，60 帧上限下掉到 30 也不降
static func downgrade_target(cur: String, avg_fps: float, _cap := 30) -> String:
	if avg_fps >= 24.0:   # v57：恢复 v55 的固定门槛（v56 跟上限走会在 60 帧上限下频繁降档）
		return ""
	if cur == "high":
		return "medium"
	if cur == "medium":
		return "low"
	return ""


var snow_amt := 0.0
var wet_amt := 0.0
var night_amt := 0.0
const SNOW_UP := 1.0 / 40.0
const SNOW_DOWN := 1.0 / 60.0
const WET_UP := 1.0 / 12.0
const WET_DOWN := 1.0 / 45.0


## v37：积雪 / 雨湿随天气慢慢积起、慢慢褪去（只是画面）
func weather_tick(dt: float) -> void:
	var wx := weather()
	snow_amt = DetailMat.approach(snow_amt, 1.0 if wx == "snow" else 0.0, dt, SNOW_UP, SNOW_DOWN)
	wet_amt = DetailMat.approach(wet_amt, 1.0 if wx == "rain" or wx == "storm" else 0.0, dt, WET_UP, WET_DOWN)
	DetailMat.set_weather(snow_amt, wet_amt, night_amt)


func wx_fade(dt: float) -> void:
	var w := weather()
	var to_over := float(WX_OVERCAST.get(w, 0.0))
	var to_dim := float(WX_DIM.get(w, 0.0))
	if wx_over_s < 0.0 or dt >= WX_FADE:
		wx_over_s = to_over
		wx_dim_s = to_dim
		return
	wx_over_s = move_toward(wx_over_s, to_over, dt / WX_FADE)
	wx_dim_s = move_toward(wx_dim_s, to_dim, dt / WX_FADE * 0.6)


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("天空", _p0)


func _process_body(delta: float) -> void:
	if _dome != null or (mountains != null and mountains.visible):
		var cam := get_viewport().get_camera_3d()
		if cam != null:
			if _dome != null:
				_dome.global_position = cam.global_position
			if mountains != null:
				var eye := to_local(cam.global_position)
				mountains.position = Vector3(eye.x, sea_y, eye.z)
	_clock += delta
	_sea_mat.set_shader_parameter("t", _clock)
	_wx_acc += delta
	if _wx_acc >= 0.25:
		weather_tick(_wx_acc)
		_wx_acc = 0.0
	# R0：光照每帧平滑更新（原来每秒跳一次，阴影一顿一顿）
	wx_fade(delta)
	update_daynight(day_frac())
	_t_acc += delta
	if _t_acc >= 1.0:
		_t_acc = 0.0
		var q := AppSettings.get_s("quality")
		if q != _quality:
			apply_quality(q)
	if _toast_t > 0.0:
		_toast_t -= delta
		if _toast_t <= 0.0:
			_toast.visible = false
	if not auto_quality:
		return
	if _warm > 0.0:
		_warm -= delta
		return
	_fps_sum += delta
	_fps_n += 1
	if _fps_sum >= 6.0:
		var avg := float(_fps_n) / _fps_sum
		_fps_sum = 0.0
		_fps_n = 0
		var nq := downgrade_target(_quality, avg, AppSettings.fps_cap())
		if nq != "":
			AppSettings.setv("quality", nq)
			apply_quality(nq)
			show_toast("帧率偏低，已自动切换为「%s」画质" % QUALITY_NAMES[nq])
			_warm = 6.0


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_t = 3.0


## R5：灵潮极光强度（0 关）；t 为动画时间
## v77：云海云隙（宗门下方有九州大地时打开）
func set_gaps(k: float) -> void:
	if _sea_mat != null:
		_sea_mat.set_shader_parameter("gaps", k)


func set_aurora(k: float, t: float) -> void:
	if _sea_mat != null:
		_sea_mat.set_shader_parameter("aur_k", k)
		_sea_mat.set_shader_parameter("aur_t", t)
	if _sky_mat != null:
		_sky_mat.set_shader_parameter("aur_k", k)
		_sky_mat.set_shader_parameter("aur_t", t)
