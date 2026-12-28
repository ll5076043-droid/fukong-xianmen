class_name PostFx
extends CanvasLayer
## R5b 屏幕后处理：冲击波（屏幕扭曲环）+ 画风滤镜（经典 / 水墨 / 青绿 / 暖金）。
## 经典画风且没有冲击波时整层隐藏，不多花一次全屏采样。层号 1：在 3D 之上、所有界面之下。

const STYLES := ["classic", "ink", "qinglv", "gold"]
const STYLE_NAMES := ["经典", "水墨", "青绿山水", "暖金"]
const MAX_SHOCK := 3

const SHADER := """
shader_type canvas_item;
uniform sampler2D screen_tex : hint_screen_texture, filter_linear, repeat_disable;
uniform int mode = 0;
uniform float aspect = 0.5;
uniform vec4 sh0 = vec4(0.5, 0.5, -1.0, 0.0);
uniform vec4 sh1 = vec4(0.5, 0.5, -1.0, 0.0);
uniform vec4 sh2 = vec4(0.5, 0.5, -1.0, 0.0);
uniform float tm = 0.0;

float h21(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float lum(vec3 c) { return dot(c, vec3(0.299, 0.587, 0.114)); }

vec2 wave(vec2 uv, vec4 s, inout float band) {
	if (s.z <= 0.0) return uv;
	vec2 d = uv - s.xy;
	d.x *= aspect;
	float l = length(d);
	float w = 0.06 + 0.05 * s.z;
	float x = (l - s.z) / w;
	float e = exp(-x * x * 2.5);
	band += e * s.w;
	if (l > 0.0001) {
		vec2 n = d / l;
		n.x /= aspect;
		uv -= n * x * e * 0.035 * s.w;
	}
	return uv;
}

void fragment() {
	float band = 0.0;
	vec2 uv = SCREEN_UV;
	uv = wave(uv, sh0, band);
	uv = wave(uv, sh1, band);
	uv = wave(uv, sh2, band);
	vec2 ab = (uv - SCREEN_UV) * 0.6;
	vec3 col = vec3(texture(screen_tex, uv + ab).r, texture(screen_tex, uv).g, texture(screen_tex, uv - ab).b);
	if (mode == 1) {
		vec2 px = SCREEN_PIXEL_SIZE * 1.5;
		float l0 = lum(col);
		float lx = lum(texture(screen_tex, uv + vec2(px.x, 0.0)).rgb) - lum(texture(screen_tex, uv - vec2(px.x, 0.0)).rgb);
		float ly = lum(texture(screen_tex, uv + vec2(0.0, px.y)).rgb) - lum(texture(screen_tex, uv - vec2(0.0, px.y)).rgb);
		float edge = smoothstep(0.12, 0.4, length(vec2(lx, ly)));
		float grain = h21(floor(SCREEN_UV / SCREEN_PIXEL_SIZE * 0.5)) * 0.035;
		float fib = h21(floor(SCREEN_UV * vec2(90.0, 600.0))) * 0.025;
		vec3 paper = vec3(0.95, 0.92, 0.85) - grain - fib;
		// v118：白天光照调亮后（v115）原阈值让整屏变白纸（手机实测），改为更宽的色阶，留住山石与建筑的墨色
		float tone = smoothstep(0.10, 1.15, l0);
		vec3 ink = mix(vec3(0.16, 0.16, 0.18), paper, tone);
		vec3 tint = mix(vec3(l0), col, 0.35);
		col = mix(ink, ink * (tint / max(l0, 0.05)), 0.3);
		col = mix(col, vec3(0.12, 0.12, 0.14), edge * 0.6);
		vec2 v = SCREEN_UV - 0.5;
		col = mix(col, paper * 0.9, smoothstep(0.4, 0.8, length(v)) * 0.45);
	} else if (mode == 2) {
		float l0 = lum(col);
		vec3 shade = mix(vec3(0.10, 0.26, 0.38), vec3(0.24, 0.55, 0.46), smoothstep(0.1, 0.5, l0));
		vec3 g = mix(shade, vec3(0.96, 0.92, 0.80), smoothstep(0.5, 0.95, l0));
		col = mix(col, g * (0.75 + 0.45 * l0), 0.55);
		col = mix(vec3(lum(col)), col, 1.15);
	} else if (mode == 3) {
		col = col * vec3(1.10, 0.98, 0.80) + vec3(0.03, 0.015, 0.0);
		col = mix(vec3(lum(col)), col, 1.12);
		vec2 v = SCREEN_UV - 0.5;
		col *= 1.0 - smoothstep(0.4, 0.85, length(v)) * 0.35;
	}
	col += vec3(0.75, 0.95, 1.0) * clamp(band, 0.0, 1.0) * 0.18;
	COLOR = vec4(col, 1.0);
}
"""

var rect: ColorRect
var mat: ShaderMaterial
var style := "classic"
var shocks: Array = []        # [{c: Vector2 屏幕 UV, t, dur, k}]
var fired := 0                # 测试用：冲击波次数
var _poll := 0.0


func _ready() -> void:
	layer = 1
	name = "PostFx"
	rect = ColorRect.new()
	rect.name = "PostRect"
	rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	rect.set_anchors_preset(Control.PRESET_FULL_RECT)
	mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	mat.shader = sh
	rect.material = mat
	add_child(rect)
	set_style(AppSettings.get_s("style"))


static func style_index(s: String) -> int:
	return maxi(0, STYLES.find(s))


func set_style(s: String) -> void:
	style = s if s in STYLES else "classic"
	mat.set_shader_parameter("mode", style_index(style))
	_sync_visible()


## 冲击波：screen 为像素坐标；k 为强度（0.5 小 ~ 1.5 大）
func shock(screen: Vector2, k := 1.0, dur := 0.9) -> void:
	var vr := get_viewport().get_visible_rect().size
	if vr.x <= 0.0 or vr.y <= 0.0:
		return
	fired += 1
	if shocks.size() >= MAX_SHOCK:
		shocks.pop_front()
	shocks.append({"c": Vector2(screen.x / vr.x, screen.y / vr.y), "t": 0.0, "dur": dur, "k": k})
	_sync_visible()


func shock_world(cam: Camera3D, p: Vector3, k := 1.0, dur := 0.9) -> void:
	if cam == null or cam.is_position_behind(p):
		return
	shock(cam.unproject_position(p), k, dur)


var _warm_frames := 0


## v56：画一帧（经典模式下也画），让全屏后处理的管线在进场时就编好
func warm() -> void:
	_warm_frames = 2
	rect.visible = true


func _sync_visible() -> void:
	rect.visible = style != "classic" or not shocks.is_empty() or _warm_frames > 0


func _process(delta: float) -> void:
	var _p0 := Prof.t0()
	_process_body(delta)
	Prof.add("后处理", _p0)


func _process_body(delta: float) -> void:
	_poll -= delta
	if _poll <= 0.0:
		_poll = 0.5   # 设置页改了画风：半秒内生效（AppSettings 在内存里，开销可忽略）
		var st := AppSettings.get_s("style")
		if st != style:
			set_style(st)
	if _warm_frames > 0:
		_warm_frames -= 1
		_sync_visible()
	if shocks.is_empty():
		return
	var vr := get_viewport().get_visible_rect().size
	mat.set_shader_parameter("aspect", vr.x / maxf(1.0, vr.y))
	var keep: Array = []
	for s in shocks:
		s["t"] = float(s["t"]) + delta
		if float(s["t"]) < float(s["dur"]):
			keep.append(s)
	shocks = keep
	for i in MAX_SHOCK:
		var v := Vector4(0.5, 0.5, -1.0, 0.0)
		if i < shocks.size():
			var s: Dictionary = shocks[i]
			var f := float(s["t"]) / float(s["dur"])
			var c: Vector2 = s["c"]
			v = Vector4(c.x, c.y, 0.02 + f * 0.6 * float(s["k"]), (1.0 - f) * float(s["k"]))
		mat.set_shader_parameter("sh%d" % i, v)
	_sync_visible()
