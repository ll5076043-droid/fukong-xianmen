class_name SectDeco
extends RefCounted
## v26 依附浮岛的景物：外沿花草（MultiMesh）、木质灵桥（所有桥合成一个网格）、主峰瀑布（着色器条带）。

## 重制 M3：瀑布一网三层（主水帘 / 岩边细流 / 崖口与半空水雾），同一材质一次绘制。
## 顶点色：r = 流速倍数，g = 1 为水雾团（径向软边），a = 透明度倍数
const FALL_SHADER := """
shader_type spatial;
render_mode unshaded, cull_disabled, depth_draw_never, blend_mix;
uniform float t = 0.0;
float h(vec2 p) { return fract(sin(dot(p, vec2(127.1, 311.7))) * 43758.5453); }
float n(vec2 p) { vec2 i = floor(p); vec2 f = fract(p); f = f * f * (3.0 - 2.0 * f);
	return mix(mix(h(i), h(i + vec2(1, 0)), f.x), mix(h(i + vec2(0, 1)), h(i + vec2(1, 1)), f.x), f.y); }
void fragment() {
	vec2 uv = UV;
	if (COLOR.g > 0.5) {
		vec2 d = uv - vec2(0.5);
		float r = length(d) * 2.0;
		float puff = n(uv * 3.0 + vec2(t * 0.15, -t * 0.25)) * 0.5 + 0.5;
		ALBEDO = vec3(0.93, 0.96, 1.0);
		ALPHA = clamp((1.0 - smoothstep(0.35, 1.0, r)) * puff * COLOR.a, 0.0, 1.0);
	} else {
		float sp = COLOR.r;
		float s = n(vec2(uv.x * 9.0, uv.y * 3.0 - t * 2.2 * sp)) * 0.6 + n(vec2(uv.x * 23.0, uv.y * 7.0 - t * 3.1 * sp)) * 0.4;
		float streak = n(vec2(uv.x * 40.0, uv.y * 1.5 - t * 1.6 * sp));
		float edge = smoothstep(0.0, 0.18, uv.x) * smoothstep(1.0, 0.82, uv.x);
		float fade = smoothstep(1.0, 0.6, uv.y) * smoothstep(0.0, 0.03, uv.y);
		float foam = smoothstep(0.08, 0.0, uv.y) * 0.5;
		ALBEDO = mix(vec3(0.50, 0.72, 0.90), vec3(0.96, 0.99, 1.0), clamp(s + foam + streak * 0.25, 0.0, 1.0));
		ALPHA = clamp((0.5 + s * 0.4 + streak * 0.15) * edge * fade * COLOR.a, 0.0, 1.0);
	}
}
"""


static func _box(st: SurfaceTool, c: Vector3, ax: Vector3, ay: Vector3, az: Vector3, he: Vector3, col: Color) -> void:
	var X := ax * he.x
	var Y := ay * he.y
	var Z := az * he.z
	var p := func(sx: float, sy: float, sz: float) -> Vector3: return c + X * sx + Y * sy + Z * sz
	IslandGen.quad(st, p.call(-1, 1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(-1, 1, 1), ay, col)
	IslandGen.quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, -1, 1), p.call(-1, -1, 1), -ay, col.darkened(0.25))
	IslandGen.quad(st, p.call(1, -1, -1), p.call(1, 1, -1), p.call(1, 1, 1), p.call(1, -1, 1), ax, col.darkened(0.08))
	IslandGen.quad(st, p.call(-1, -1, -1), p.call(-1, 1, -1), p.call(-1, 1, 1), p.call(-1, -1, 1), -ax, col.darkened(0.08))
	IslandGen.quad(st, p.call(-1, -1, 1), p.call(1, -1, 1), p.call(1, 1, 1), p.call(-1, 1, 1), az, col.darkened(0.04))
	IslandGen.quad(st, p.call(-1, -1, -1), p.call(1, -1, -1), p.call(1, 1, -1), p.call(-1, 1, -1), -az, col.darkened(0.04))


## 从 a 到 b 的一座灵桥：木板 + 两侧立柱 + 扶绳，中间略下垂
static func bridge(st: SurfaceTool, a: Vector3, b: Vector3) -> void:
	var L := a.distance_to(b)
	var n := maxi(2, int(ceil(L / 0.9)))
	var sag := L * 0.045
	var pt := func(t: float) -> Vector3: return a.lerp(b, t) + Vector3.DOWN * sag * sin(PI * t)
	var flat := Vector3(b.x - a.x, 0, b.z - a.z).normalized()
	var side := flat.cross(Vector3.UP).normalized()
	var posts: Array = []
	for i in n + 1:
		var t := float(i) / float(n)
		var p: Vector3 = pt.call(t)
		var p2: Vector3 = pt.call(minf(1.0, t + 0.02))
		var p1: Vector3 = pt.call(maxf(0.0, t - 0.02))
		var fwd := (p2 - p1).normalized()
		var up := side.cross(fwd).normalized()
		if up.y < 0.0:
			up = -up
		var col := Color(0.55, 0.38, 0.22) if i % 2 == 0 else Color(0.49, 0.33, 0.19)
		_box(st, p, side, up, fwd, Vector3(1.25, 0.09, 0.3), col)
		if i % 4 == 0 or i == n:
			for s in [-1.0, 1.0]:
				var base: Vector3 = p + side * s * 1.2
				_box(st, base + Vector3.UP * 0.5, side, Vector3.UP, fwd, Vector3(0.07, 0.55, 0.07), Color(0.36, 0.24, 0.14))
				posts.append([s, base + Vector3.UP * 1.0])
	var rope := Color(0.80, 0.70, 0.50)
	for s in [-1.0, 1.0]:
		var prev: Variant = null
		for e in posts:
			if e[0] != s:
				continue
			var q: Vector3 = e[1]
			if prev != null:
				var pv: Vector3 = prev
				var m := (pv + q) * 0.5 + Vector3.DOWN * 0.12
				var f := (q - pv)
				var len := f.length()
				f = f.normalized()
				var u := side.cross(f).normalized()
				if u.y < 0.0:
					u = -u
				_box(st, m, side, u, f, Vector3(0.035, 0.035, len * 0.5), rope)
			prev = q


static func bridge_ends(rim_a: PackedVector3Array, rim_b: PackedVector3Array, cen_a: Vector3, cen_b: Vector3) -> Array:
	var best := INF
	var pa := Vector3.ZERO
	var pb := Vector3.ZERO
	for x in rim_a:
		for y in rim_b:
			var d := x.distance_squared_to(y)
			if d < best:
				best = d
				pa = x
				pb = y
	pa = pa.lerp(Vector3(cen_a.x, pa.y, cen_a.z), 0.06)
	pb = pb.lerp(Vector3(cen_b.x, pb.y, cen_b.z), 0.06)
	return [pa + Vector3.UP * 0.05, pb + Vector3.UP * 0.05]


static func tuft_mesh() -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var a := float(i) / 3.0 * PI
		var d := Vector3(cos(a), 0, sin(a)) * 0.35
		var n := d.cross(Vector3.UP).normalized()
		IslandGen.tri(st, -d, d, Vector3(0, 0.7, 0), n, Color.WHITE)
		IslandGen.tri(st, -d, d, Vector3(0, 0.7, 0), -n, Color.WHITE)
	var m := st.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	m.surface_set_material(0, mat)
	return m


static func tufts(rims: Array, cens: Array) -> MultiMeshInstance3D:
	var pts: Array = []
	for i in rims.size():
		var rim: PackedVector3Array = rims[i]
		var c: Vector3 = cens[i]
		for j in rim.size():
			if j % 2:
				continue
			var p: Vector3 = rim[j].lerp(Vector3(c.x, rim[j].y, c.z), 0.04 + IslandGen.h2(j, i, 2) * 0.05)
			pts.append(p)
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = Flora.grass_mesh(AppSettings.get_s("quality"), true)
	mm.instance_count = pts.size()
	var cols := [Color(0.40, 0.62, 0.28), Color(0.52, 0.70, 0.33), Color(0.93, 0.62, 0.72), Color(0.98, 0.88, 0.48), Color(0.36, 0.56, 0.25)]
	for i in pts.size():
		var p: Vector3 = pts[i]
		var hsh := IslandGen.h2(p.x, p.z, 4)
		mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, hsh * TAU).scaled(Vector3.ONE * (0.8 + hsh * 0.9)), p + Vector3.UP * 0.05))
		mm.set_instance_color(i, cols[int(hsh * 997.0) % cols.size()])
	var mi := MultiMeshInstance3D.new()
	mi.name = "RimFlora"
	mi.multimesh = mm
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi


## 一片下落水帘：外抛 out*(lead + 4*f^0.4)，宽度随落差放大
static func _fall_sheet(st: SurfaceTool, p: Vector3, out: Vector3, sd: Vector3, H: float, lead: float, w: float, speed: float, alpha: float, segs: int) -> void:
	var col := Color(speed, 0.0, 0.0, alpha)
	for i in segs:
		var t0 := float(i) / segs
		var t1 := float(i + 1) / segs
		var o0 := out * (0.5 + lead + 4.0 * pow(t0, 0.4))
		var o1 := out * (0.5 + lead + 4.0 * pow(t1, 0.4))
		var w0 := w * (1.0 + t0 * 0.7)
		var w1 := w * (1.0 + t1 * 0.7)
		var y0 := Vector3(p.x, p.y - H * t0, p.z) + o0
		var y1 := Vector3(p.x, p.y - H * t1, p.z) + o1
		var a := y0 - sd * w0
		var b := y0 + sd * w0
		var c := y1 + sd * w1
		var d := y1 - sd * w1
		for v in [[a, Vector2(0, t0)], [b, Vector2(1, t0)], [c, Vector2(1, t1)], [a, Vector2(0, t0)], [c, Vector2(1, t1)], [d, Vector2(0, t1)]]:
			st.set_color(col)
			st.set_uv(v[1])
			st.set_normal(out)
			st.add_vertex(v[0])


## 一团水雾：两片交叉方片（g = 1 走径向软边）
static func _mist(st: SurfaceTool, c: Vector3, out: Vector3, sd: Vector3, r: float, alpha: float) -> void:
	var col := Color(0.0, 1.0, 0.0, alpha)
	for axv in [sd, out]:
		var ax: Vector3 = axv
		var a := c - ax * r + Vector3.DOWN * r * 0.6
		var b := c + ax * r + Vector3.DOWN * r * 0.6
		var cc := c + ax * r + Vector3.UP * r * 0.6
		var d := c - ax * r + Vector3.UP * r * 0.6
		for v in [[a, Vector2(0, 1)], [b, Vector2(1, 1)], [cc, Vector2(1, 0)], [a, Vector2(0, 1)], [cc, Vector2(1, 0)], [d, Vector2(0, 0)]]:
			st.set_color(col)
			st.set_uv(v[1])
			st.set_normal(Vector3.UP)
			st.add_vertex(v[0])


## 瀑布：从外沿点 p 沿外法向挂到云海，一条着色器条带
static func waterfall(p: Vector3, out: Vector3, sea_y: float) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var sd := out.cross(Vector3.UP).normalized()
	var H := p.y - sea_y
	# 主水帘：崖口先向外抛出一段（不贴崖壁、不被崖下凸岩挡住），再垂落、渐宽，下段淡入云海
	_fall_sheet(st, p, out, sd, H, 0.0, 1.4, 1.0, 1.0, 22)
	# 岩边细流：两侧各一缕，窄、慢、淡，贴崖更近
	for kv in [-1.0, 1.0]:
		var k: float = kv
		_fall_sheet(st, p + sd * k * 1.9 + Vector3.DOWN * 0.3, out, sd, H * 0.55, -0.5, 0.35, 0.7, 0.55, 12)
	# 水雾：崖口一团、半空两团、云面一大团（交叉双片）
	var lip := p + out * 1.6 + Vector3.DOWN * 1.0
	_mist(st, lip, out, sd, 1.6, 0.45)
	for fv in [0.35, 0.6]:
		var f: float = fv
		var q := p + out * (0.5 + 4.0 * pow(f, 0.4)) + Vector3.DOWN * H * f
		_mist(st, q, out, sd, 2.4 + 2.0 * f, 0.3)
	_mist(st, Vector3(p.x, sea_y + 1.5, p.z) + out * 4.6, out, sd, 6.0, 0.5)
	var mi := MeshInstance3D.new()
	mi.name = "Waterfall"
	mi.mesh = st.commit()
	var m := ShaderMaterial.new()
	var sh := Shader.new()
	sh.code = FALL_SHADER
	m.shader = sh
	mi.material_override = m
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return mi
