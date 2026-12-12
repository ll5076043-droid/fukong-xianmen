class_name SkyLook
extends Node3D
## v25 天空与环境：渐变天空 + 云海 + 8 段昼夜 + 天气压暗 + ACES + 软阴影 + 三档画质 + 帧率自动降档。
## 昼夜跟宗门时辰走（S.t，0.30 = 宗门开局午后；小时 = (6 + t*24) % 24），参考页的 8 个关键帧按一天中的比例插值。
## 只做表现，不改任何游戏数值、存档或随机数。

const SKY_SHADER := """
shader_type sky;
render_mode use_debanding;
uniform vec3 top_color : source_color = vec3(0.35, 0.64, 0.88);
uniform vec3 hor_color : source_color = vec3(0.81, 0.90, 0.96);
uniform vec3 sun_color : source_color = vec3(1.0, 0.95, 0.85);
uniform vec3 sun_dir = vec3(0.3, 0.6, 0.45);
uniform float night = 0.0;
float h21(vec2 p) { return fract(sin(dot(p, vec2(12.9898, 78.233))) * 43758.5453); }
void sky() {
	float y = EYEDIR.y;
	vec3 c = mix(hor_color, top_color, smoothstep(0.0, 0.55, max(y, 0.0)));
	if (y < 0.0) { c = hor_color * mix(1.0, 0.82, clamp(-y * 3.0, 0.0, 1.0)); }
	float d = max(dot(EYEDIR, normalize(sun_dir)), 0.0);
	c += sun_color * (pow(d, 700.0) * 3.0 + pow(d, 10.0) * 0.22) * (1.0 - night * 0.75);
	if (night > 0.02 && y > 0.05) {
		vec2 g = floor(EYEDIR.xz / (y + 0.25) * 140.0);
		c += vec3(step(0.9965, h21(g))) * night * 0.9;
	}
	COLOR = c;
}
"""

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
	vec2 p = wp.xz * 0.018 + vec2(t * 0.006, t * 0.003);
	float n = fbm(p) * 0.7 + fbm(p * 2.3 + vec2(5.2, 1.3) - t * 0.004) * 0.3;
	float v = smoothstep(0.28, 0.78, n);
	vec3 c = mix(col_b, col_a, v);
	// v37：日光 / 月光在云顶上的一片亮光，远处融进地平线
	vec3 vd = normalize(CAMERA_POSITION_WORLD - wp);
	vec3 hv = normalize(vd + normalize(light_dir));
	float sp = pow(max(hv.y, 0.0), 90.0) * v;
	c += light_col * sp * glint;
	float dist = length(wp.xz - CAMERA_POSITION_WORLD.xz);
	c = mix(c, hor, smoothstep(260.0, 640.0, dist) * 0.85);
	ALBEDO = c;
}
"""

## 参考页的 8 段：t=一天中的比例（0 = 子夜）
const KEYS := [
	{"t": 0.00, "top": "070b22", "hor": "1a2350", "sun": "9fb4ff", "sea": ["3a4a78", "1d2648"], "amb": 0.45},
	{"t": 0.21, "top": "1a2450", "hor": "5a5a8a", "sun": "ffb38a", "sea": ["8a8ab0", "4a5080"], "amb": 0.55},
	{"t": 0.27, "top": "5a86c0", "hor": "ffc89a", "sun": "ffcf9a", "sea": ["ffe6d0", "c8b0c0"], "amb": 0.90},
	{"t": 0.36, "top": "5aa2e0", "hor": "cfe6f5", "sun": "fff2d8", "sea": ["ffffff", "b4c8e0"], "amb": 1.15},
	{"t": 0.64, "top": "5aa2e0", "hor": "d5e9f5", "sun": "fff2d8", "sea": ["ffffff", "b4c8e0"], "amb": 1.15},
	{"t": 0.73, "top": "4a6aa8", "hor": "ffab80", "sun": "ffb070", "sea": ["ffd8c0", "c89ab0"], "amb": 0.85},
	{"t": 0.79, "top": "1c2050", "hor": "7a5a8a", "sun": "ff9a7a", "sea": ["8a7aa8", "4a4878"], "amb": 0.55},
	{"t": 1.00, "top": "070b22", "hor": "1a2350", "sun": "9fb4ff", "sea": ["3a4a78", "1d2648"], "amb": 0.45}]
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
	if "--script" in args or "--no-auto-quality" in args or Engine.get_write_movie_path() != "" or DisplayServer.get_name() == "headless":
		auto_quality = false
	# 截图工具用：固定时辰（设备上不会设这个环境变量）
	var fx := OS.get_environment("FUKONG_DAYFRAC")
	if fx != "":
		fixed_day_frac = float(fx)
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	var sky := Sky.new()
	_sky_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SKY_SHADER
	_sky_mat.shader = sh
	sky.sky_material = _sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.tonemap_exposure = 0.92
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = 170.0 if profile == "sect" else 420.0
	env.fog_depth_end = 700.0 if profile == "sect" else 1300.0
	env.fog_density = 1.0
	env.fog_sky_affect = 0.0
	env.glow_intensity = 0.45
	env.glow_bloom = 0.08
	env.glow_hdr_threshold = 0.92
	if profile == "map":
		env.adjustment_enabled = true
		env.adjustment_saturation = 1.15
		env.adjustment_contrast = 1.05
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.name = "Sun"
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = shadow_dist
	sun.shadow_bias = 0.04
	sun.shadow_normal_bias = 1.2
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
	var h := fmod(6.0 + float(rt.state.get("t", 0.3)) * 24.0, 24.0)
	return h / 24.0


func weather() -> String:
	var rt: Variant = get_parent().get("runtime") if get_parent() != null else null
	if rt == null or rt.state == null:
		return "clear"
	return str(rt.state.get("wx", "clear"))


## 关键帧插值；返回本帧用到的全部颜色与强度（纯函数，便于测试）
static func sample(f: float, wx := "clear") -> Dictionary:
	f = fposmod(f, 1.0)
	var i := 0
	while i < KEYS.size() - 2 and f > float(KEYS[i + 1]["t"]):
		i += 1
	var a: Dictionary = KEYS[i]
	var b: Dictionary = KEYS[i + 1]
	var k := (f - float(a["t"])) / maxf(0.0001, float(b["t"]) - float(a["t"]))
	k = k * k * (3.0 - 2.0 * k)
	var c := func(x: String, y: String) -> Color: return Color(x).lerp(Color(y), k)
	var p := (f - 0.25) * TAU
	var m := sin(p)
	var day := smoothstep(-0.08, 0.2, m)
	var out := {"top": c.call(a["top"], b["top"]), "hor": c.call(a["hor"], b["hor"]), "sun": c.call(a["sun"], b["sun"]),
		"sea_a": c.call(a["sea"][0], b["sea"][0]), "sea_b": c.call(a["sea"][1], b["sea"][1]),
		"amb": lerpf(float(a["amb"]), float(b["amb"]), k), "night": 1.0 - day, "is_night": m < 0.02,
		"sun_dir": Vector3(cos(p), maxf(m, -0.3), 0.45).normalized()}
	out["sun_energy"] = 0.35 if out["is_night"] else 0.25 + day * (0.95 if true else 0.0)
	var dim: float = WX_DIM.get(wx, 0.0)
	if dim > 0.0:
		var grey := Color(0.55, 0.58, 0.63)
		for key in ["top", "hor", "sea_a", "sea_b"]:
			out[key] = (out[key] as Color).lerp(grey * (out[key] as Color).get_luminance() * 1.6, dim)
		out["sun_energy"] *= 1.0 - dim * 0.6
		out["amb"] *= 1.0 - dim * 0.25
	return out


func update_daynight(f: float) -> void:
	var s := sample(f, weather())
	_sky_mat.set_shader_parameter("top_color", s["top"])
	_sky_mat.set_shader_parameter("hor_color", s["hor"])
	_sky_mat.set_shader_parameter("sun_color", s["sun"])
	_sky_mat.set_shader_parameter("sun_dir", s["sun_dir"])
	_sky_mat.set_shader_parameter("night", s["night"])
	_sea_mat.set_shader_parameter("col_a", s["sea_a"])
	_sea_mat.set_shader_parameter("col_b", s["sea_b"])
	env.ambient_light_color = (s["hor"] as Color).lerp(Color.WHITE, 0.4)
	env.ambient_light_energy = s["amb"] * (0.42 if profile == "sect" else 0.30)
	sun.light_energy = s["sun_energy"] * (1.0 if profile == "sect" else 1.15)
	env.fog_light_color = s["hor"]
	_sea_mat.set_shader_parameter("hor", s["hor"])
	sun.light_color = Color(0.62, 0.71, 1.0) if s["is_night"] else s["sun"]
	# 夜里用月光方向（偏高），保证阴影不贴地
	var d: Vector3 = s["sun_dir"]
	if s["is_night"]:
		d = Vector3(-d.x * 0.6, maxf(-d.y, 0.7), 0.5).normalized()
	else:
		d = Vector3(d.x, maxf(d.y, 0.6), d.z).normalized()
	_sea_mat.set_shader_parameter("light_dir", d)
	_sea_mat.set_shader_parameter("light_col", Color(0.75, 0.82, 1.0) if s["is_night"] else s["sun"])
	_sea_mat.set_shader_parameter("glint", (0.35 if s["is_night"] else 0.55) * (1.0 - float(WX_DIM.get(weather(), 0.0))))
	night_amt = float(s["night"])
	sun.look_at_from_position(d * 150.0, Vector3.ZERO, Vector3.UP if absf(d.y) < 0.99 else Vector3.FORWARD)


## 三档画质：low 关阴影、3D 渲染 0.75 倍、云海 2 层噪声；medium 软阴影 + 2×MSAA；high 4×MSAA + 柔和阴影 + 泛光
func apply_quality(q: String) -> void:
	if not (q in QUALITY_NAMES):
		q = "medium"
	_quality = q
	var vp := get_viewport()
	sun.shadow_enabled = q != "low"
	sun.shadow_blur = 1.0 if q == "medium" else 1.6
	env.glow_enabled = q == "high"
	DetailMat.set_quality(q)
	_sea_mat.set_shader_parameter("octaves", 1 if q == "low" else (2 if q == "medium" else 3))
	RenderingServer.directional_soft_shadow_filter_set_quality(
		RenderingServer.SHADOW_QUALITY_HARD if q == "low" else (RenderingServer.SHADOW_QUALITY_SOFT_LOW if q == "medium" else RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM))
	if vp != null:
		vp.msaa_3d = Viewport.MSAA_DISABLED if q == "low" else (Viewport.MSAA_2X if q == "medium" else Viewport.MSAA_4X)
		# v31：手机屏原生分辨率很高，3D 不必按原生渲染；UI 仍是原生清晰度
		vp.scaling_3d_scale = 0.6 if q == "low" else (0.8 if q == "medium" else 1.0)
		vp.scaling_3d_mode = Viewport.SCALING_3D_MODE_BILINEAR if q != "medium" else Viewport.SCALING_3D_MODE_FSR
	Engine.max_fps = AppSettings.fps_cap()


func current_quality() -> String:
	return _quality


## 帧率自动降档的判定（纯函数）：平均帧率低于 28 且不是最低档就降一档
static func downgrade_target(cur: String, avg_fps: float) -> String:
	if avg_fps >= 28.0:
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


func _process(delta: float) -> void:
	_clock += delta
	_sea_mat.set_shader_parameter("t", _clock)
	_wx_acc += delta
	if _wx_acc >= 0.25:
		weather_tick(_wx_acc)
		_wx_acc = 0.0
	_t_acc += delta
	if _t_acc >= 1.0:
		_t_acc = 0.0
		update_daynight(day_frac())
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
		var nq := downgrade_target(_quality, avg)
		if nq != "":
			AppSettings.setv("quality", nq)
			apply_quality(nq)
			show_toast("帧率偏低，已自动切换为「%s」画质" % QUALITY_NAMES[nq])
			_warm = 6.0


func show_toast(text: String) -> void:
	_toast.text = text
	_toast.visible = true
	_toast_t = 3.0
