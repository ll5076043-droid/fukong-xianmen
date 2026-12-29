class_name CloudWipe
extends CanvasLayer
## v120 宗门 <-> 九州 云海转场：三条云带左右交错涌入盖住画面，换场景，再继续飘走散开。
## 云带图 art/ui/fx/cloudwipe.png 为黑底白云，着色器按亮度取透明度。无界面（无头测试）时不做，直接换。

const IN_T := 0.42
const OUT_T := 0.65
const SHADER := """
shader_type canvas_item;
void fragment() {
	vec4 t = texture(TEXTURE, UV);
	float l = max(t.r, max(t.g, t.b));
	float a = smoothstep(0.05, 0.45, l);
	COLOR = vec4(mix(t.rgb, vec3(0.97, 0.96, 0.93), 0.35), a * COLOR.a);
}
"""

var strips: Array = []
var fog: ColorRect
var _mat: ShaderMaterial


static func available() -> bool:
	return DisplayServer.get_name() != "headless"


## 盖住画面后调用 then（在里面换场景），再散开
static func run(parent: Node, then: Callable) -> void:
	if not available():
		then.call()
		return
	for c in parent.get_children():
		if c is CloudWipe:
			then.call()
			return
	var w := CloudWipe.new()
	w.name = "CloudWipe"
	parent.add_child(w)
	w._play(then)


func _play(then: Callable) -> void:
	layer = 45
	var vp := get_viewport().get_visible_rect().size
	fog = ColorRect.new()
	fog.color = Color(0.95, 0.94, 0.9, 0.0)
	fog.set_anchors_preset(Control.PRESET_FULL_RECT)
	fog.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(fog)
	_mat = ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = SHADER
	_mat.shader = sh
	var tex := UiTheme.tex("res://art/ui/fx/cloudwipe.png")
	var h := vp.y * 0.55
	var w := maxf(h * 1280.0 / 716.0, vp.x * 1.6)
	var ys := [-0.12, 0.24, 0.6]
	for i in ys.size():
		var tr := TextureRect.new()
		tr.texture = tex
		tr.material = _mat
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_SCALE
		tr.flip_h = i % 2 == 1
		tr.size = Vector2(w, h)
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		var from_left := i % 2 == 0
		tr.position = Vector2(-w if from_left else vp.x, vp.y * float(ys[i]))
		add_child(tr)
		strips.append({"n": tr, "left": from_left, "mid": (vp.x - w) * 0.5, "w": w})
	var tw := create_tween().set_parallel(true)
	for s in strips:
		tw.tween_property(s["n"], "position:x", float(s["mid"]), IN_T).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tw.tween_property(fog, "color:a", 1.0, IN_T)
	await tw.finished
	await get_tree().process_frame
	then.call()
	await get_tree().process_frame
	await get_tree().process_frame
	var t2 := create_tween().set_parallel(true)
	for s in strips:
		var to: float = vp.x if bool(s["left"]) else -float(s["w"])
		t2.tween_property(s["n"], "position:x", to, OUT_T).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	t2.tween_property(fog, "color:a", 0.0, OUT_T * 0.8)
	await t2.finished
	queue_free()
