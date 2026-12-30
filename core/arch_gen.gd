class_name ArchGen
extends RefCounted
## v32 程序化古建筑：每种建筑一个独立模型（飞角屋顶（四坡/攒尖）、瓦垄、彩画屋边口、朱柱、台基踏步）。
## 全部顶点色：普通部分一个材质，发光部分（阵纹、灵晶、炉火）一个不受光材质，一座建筑最多 2 次绘制。
## 坐标约定：建筑正面朝 +Z，底面 y=0，占地 s 格时宽约 1.9*s（与原来 Prefab 按宽度缩放的尺寸一致）。
## 只用坐标哈希做随机，不消耗游戏随机数。

const KINDS := ["hall", "dorm", "market", "corridor", "merit", "law", "library", "lingguan", "chuangong", "ancestor",
	"bell", "shanmen", "gate", "shield", "pillar", "array", "train", "arena", "tele", "mine", "alchemy", "forge",
	"mystic", "resonance", "cave", "crystal", "beast", "dorm0", "dorm1", "dorm2", "market0", "market1", "market2", "alchemy0", "alchemy1", "alchemy2", "forge0", "forge1", "forge2", "library0", "library1", "library2", "train0", "train1", "train2", "bell0", "bell1", "bell2", "lingguan0", "lingguan1", "lingguan2", "chuangong0", "chuangong1", "chuangong2", "merit0", "merit1", "merit2", "law0", "law1", "law2", "ancestor0", "ancestor1", "ancestor2", "beast0", "beast1", "beast2", "cave0", "cave1", "cave2", "mine0", "mine1", "mine2", "shanmen0", "shanmen1", "shanmen2"]

# 配色
const C_STONE := Color(0.72, 0.69, 0.63)
const C_STONE_D := Color(0.55, 0.53, 0.50)
const C_RED := Color(0.62, 0.16, 0.12)
const C_RED_D := Color(0.42, 0.10, 0.08)
const C_WALL := Color(0.90, 0.85, 0.74)
const C_WOOD := Color(0.42, 0.27, 0.16)
const C_WOOD_L := Color(0.62, 0.44, 0.26)
const C_TILE := Color(0.25, 0.29, 0.34)
const C_TILE_G := Color(0.20, 0.42, 0.34)
const C_TILE_Y := Color(0.80, 0.60, 0.20)
const C_TILE_B := Color(0.16, 0.17, 0.20)
const C_GOLD := Color(0.86, 0.68, 0.28)
const C_BAND := Color(0.16, 0.44, 0.42)
const C_BRONZE := Color(0.45, 0.34, 0.20)
const C_ROCK := Color(0.47, 0.45, 0.43)
const C_LATTICE := Color(0.30, 0.13, 0.09)
const C_QI := Color(0.55, 1.0, 0.95)
const C_FIRE := Color(1.0, 0.58, 0.18)
const C_FLAG := Color(0.78, 0.15, 0.12)

static var _cache: Dictionary = {}
static var _mat: StandardMaterial3D
static var _glow_mat: StandardMaterial3D
static var _xf := Transform3D.IDENTITY
static var _st: SurfaceTool
static var _gl: SurfaceTool
## 重制 M3：窗（槅扇色）顶点色 alpha 记 0，建筑材质夜里按 win_glow 给它发暖光；不加面、不加绘制
static var _wn_on := false
static var _wn_n := 0
const WIN_WARM := Color(1.0, 0.64, 0.3)


static func has(kind: String) -> bool:
	return kind in KINDS


## 与 GLB 同轴、同底面、同包围盒（2.10 × 0.96 × 0.967）。
## 两档都保持灰瓦和朱柱；中景补柱脚、瓦垄和屋脊，远景只保留剪影。
static func corridor_lod_mesh(far: bool) -> ArrayMesh:
	return build("corridor_far" if far else "corridor_mid", func(): _corridor_proxy(far), true)


static func _corridor_proxy(far: bool) -> void:
	var tile := Color(0.58, 0.54, 0.48)
	box(Vector3.ZERO, 1.0, 0.04, 0.37, C_STONE_D)
	for side in [-1.0, 1.0]:
		var z: float = side * 0.33
		for x in [-0.91, 0.0, 0.91]:
			var p := Vector3(x, 0.04, z)
			cyl(p, 0.03, 0.58, C_RED_D, 4 if far else 8)
			if not far:
				cyl(p, 0.046, 0.055, C_STONE, 8)
		box(Vector3(0, 0.55, z), 1.0, 0.06, 0.036, C_WOOD)
		var strips := 1 if far else 32
		for i in strips:
			var a := lerpf(-1.05, 1.05, float(i) / strips)
			var b := lerpf(-1.05, 1.05, float(i + 1) / strips)
			var eave: float = side * 0.4835
			var col := tile if i % 2 == 0 else tile.darkened(0.12)
			_quad(false, Vector3(a, 0.60, eave), Vector3(b, 0.60, eave), Vector3(b, 0.93, 0), Vector3(a, 0.93, 0), Vector3.UP, col)
		box(Vector3(0, 0.57, side * 0.465), 1.05, 0.03, 0.018, C_RED_D)
	box(Vector3(0, 0.91, 0), 1.05, 0.05, 0.036, tile.darkened(0.28))


static func tier_of(lvl: int) -> int:
	return 0 if lvl <= 2 else (1 if lvl <= 4 else 2)


## v35：建筑用共享细节材质（CC0 瓦、木、石、粉墙），见 DetailMat
static func material() -> Material:
	return DetailMat.arch()


## 不叠细节的纯顶点色材质（弟子、飞剑等小物件）
static func plain_material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.85
	return _mat


static func glow_material() -> StandardMaterial3D:
	if _glow_mat == null:
		_glow_mat = StandardMaterial3D.new()
		_glow_mat.vertex_color_use_as_albedo = true
		_glow_mat.vertex_color_is_srgb = true
		_glow_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	return _glow_mat


## v35：高画质开泛光时把发光部分（灯笼、阵纹、炉火）提亮，让泛光能照出来
## 重制 M3：夜色 0..1 → 窗光亮度（黄昏后渐亮，白天为 0）
static func set_night(night: float) -> void:
	var k := smoothstep(0.35, 0.85, night)
	var m := DetailMat.arch()
	m.set_shader_parameter("win_col", Vector3(WIN_WARM.r, WIN_WARM.g, WIN_WARM.b))
	m.set_shader_parameter("win_glow", 1.4 * k)


static func win_glow() -> float:
	return float(DetailMat.arch().get_shader_parameter("win_glow"))


static func set_glow_boost(k: float) -> void:
	glow_material().albedo_color = Color(k, k, k)


static func mesh(kind: String, tier := 0) -> ArrayMesh:
	# R2：有现成模型的建筑（演武场、灵纹长廊）直接用
	var ext: ArrayMesh = GlbKit.mesh(kind)
	if ext != null:
		return ext
	var key := "%s#%d" % [kind, tier]
	if _cache.has(key):
		return _cache[key]
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_gl = SurfaceTool.new()
	_gl.begin(Mesh.PRIMITIVE_TRIANGLES)
	_xf = Transform3D.IDENTITY
	_gl_n = 0
	_wn_on = true
	_wn_n = 0
	ArchGen.new().call("_k_" + kind, tier)
	_xf = Transform3D.IDENTITY
	var am := _st.commit()
	am.surface_set_material(0, material())
	if _gl_n > 0:
		_gl.commit(am)
		am.surface_set_material(1, glow_material())
	_wn_on = false
	_cache[key] = am
	return am


static var _gl_n := 0


## v34：用同一套基本形体拼任意模型（弟子、飞剑等），fn 里直接调用 box / cyl / sphere。结果按 key 缓存。
static func build(key: String, fn: Callable, plain := false) -> ArrayMesh:
	if _cache.has(key):
		return _cache[key]
	_st = SurfaceTool.new()
	_st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_gl = SurfaceTool.new()
	_gl.begin(Mesh.PRIMITIVE_TRIANGLES)
	_xf = Transform3D.IDENTITY
	_gl_n = 0
	fn.call()
	_xf = Transform3D.IDENTITY
	var am := _st.commit()
	am.surface_set_material(0, plain_material() if plain else material())
	if _gl_n > 0:
		_gl.commit(am)
		am.surface_set_material(1, glow_material())
	_cache[key] = am
	return am


## 设置后续形体的局部变换（用于斜放的部件），build 结束时自动复位
static func set_xf(t: Transform3D) -> void:
	_xf = t


## 球（可压扁：k 为各轴缩放），lat 纬向段数，lon 经向段数
static func sphere(c: Vector3, r: float, col: Color, k := Vector3.ONE, lat := 6, lon := 10, glow := false) -> void:
	for j in lat:
		var t0 := PI * j / lat
		var t1 := PI * (j + 1) / lat
		for i in lon:
			var a0 := TAU * i / lon
			var a1 := TAU * (i + 1) / lon
			var p := [Vector3(sin(t0) * cos(a0), cos(t0), sin(t0) * sin(a0)), Vector3(sin(t0) * cos(a1), cos(t0), sin(t0) * sin(a1)),
				Vector3(sin(t1) * cos(a1), cos(t1), sin(t1) * sin(a1)), Vector3(sin(t1) * cos(a0), cos(t1), sin(t1) * sin(a0))]
			var m: Vector3 = (p[0] + p[1] + p[2] + p[3]).normalized()
			var shade := col.darkened(0.10 * (0.5 - 0.5 * m.y))
			var q: Array = []
			for v in p:
				q.append(c + Vector3(v.x * k.x, v.y * k.y, v.z * k.z) * r)
			if j == 0:
				_tri(glow, q[0], q[2], q[3], m, shade)
			elif j == lat - 1:
				_tri(glow, q[0], q[1], q[2], m, shade)
			else:
				_quad(glow, q[0], q[1], q[2], q[3], m, shade)


# ------------------------------------------------------------------ 基本形体 ----
static func _h(x: float, y: float) -> float:
	var v := sin(x * 12.9898 + y * 78.233) * 43758.5453
	return v - floor(v)


static func _tri(glow: bool, a: Vector3, b: Vector3, c: Vector3, want: Vector3, col: Color) -> void:
	if glow:
		_gl_n += 1
	elif _wn_on and _is_win(col):
		_wn_n += 1
		col.a = 0.0
	IslandGen.tri(_gl if glow else _st, _xf * a, _xf * b, _xf * c, _xf.basis * want, col)


## 槅扇色（含 box 各面的压暗色）算作窗
static func _is_win(col: Color) -> bool:
	return absf(col.b / maxf(col.r, 0.001) - C_LATTICE.b / C_LATTICE.r) < 0.02 and absf(col.g / maxf(col.r, 0.001) - C_LATTICE.g / C_LATTICE.r) < 0.02 and col.r <= C_LATTICE.r + 0.001 and col.r > C_LATTICE.r * 0.75


static func _quad(glow: bool, a: Vector3, b: Vector3, c: Vector3, d: Vector3, want: Vector3, col: Color) -> void:
	_tri(glow, a, b, c, want, col)
	_tri(glow, a, c, d, want, col)


## 长方体：c 为底面中心，he 为半宽/高/半深（高是整高）
static func box(c: Vector3, sx: float, h: float, sz: float, col: Color, glow := false) -> void:
	var x0 := c.x - sx
	var x1 := c.x + sx
	var y0 := c.y
	var y1 := c.y + h
	var z0 := c.z - sz
	var z1 := c.z + sz
	_quad(glow, Vector3(x0, y1, z0), Vector3(x1, y1, z0), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.UP, col)
	_quad(glow, Vector3(x0, y0, z1), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x0, y1, z1), Vector3.BACK, col.darkened(0.06))
	_quad(glow, Vector3(x0, y0, z0), Vector3(x1, y0, z0), Vector3(x1, y1, z0), Vector3(x0, y1, z0), Vector3.FORWARD, col.darkened(0.18))
	_quad(glow, Vector3(x1, y0, z0), Vector3(x1, y0, z1), Vector3(x1, y1, z1), Vector3(x1, y1, z0), Vector3.RIGHT, col.darkened(0.10))
	_quad(glow, Vector3(x0, y0, z0), Vector3(x0, y0, z1), Vector3(x0, y1, z1), Vector3(x0, y1, z0), Vector3.LEFT, col.darkened(0.14))


## 圆柱 / 圆台（r1 顶半径，默认同 r0），带顶盖
static func cyl(c: Vector3, r0: float, h: float, col: Color, segs := 8, r1 := -1.0, glow := false, cap := true) -> void:
	if r1 < 0.0:
		r1 = r0
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := Vector3(cos(a0), 0, sin(a0))
		var p1 := Vector3(cos(a1), 0, sin(a1))
		var out := (p0 + p1).normalized()
		var shade := col.darkened(0.12 * (0.5 - 0.5 * out.z))
		_quad(glow, c + p0 * r0, c + p1 * r0, c + p1 * r1 + Vector3.UP * h, c + p0 * r1 + Vector3.UP * h, out, shade)
		if cap and r1 > 0.001:
			_tri(glow, c + Vector3.UP * h, c + p0 * r1 + Vector3.UP * h, c + p1 * r1 + Vector3.UP * h, Vector3.UP, col)


## 平放的圆环（阵纹、法轮）：半径 R，环宽 w
static func ring(c: Vector3, R: float, w: float, col: Color, segs := 24, glow := true, th := 0.02) -> void:
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var o0 := Vector3(cos(a0), 0, sin(a0))
		var o1 := Vector3(cos(a1), 0, sin(a1))
		var y := Vector3.UP * th
		_quad(glow, c + o0 * (R - w) + y, c + o1 * (R - w) + y, c + o1 * R + y, c + o0 * R + y, Vector3.UP, col)
		_quad(glow, c + o0 * R, c + o1 * R, c + o1 * R + y, c + o0 * R + y, o0 + o1, col.darkened(0.2))


## 竖立 / 倾斜的细环（浑天仪），绕 axis 旋转
static func hoop(c: Vector3, R: float, r: float, basis: Basis, col: Color, segs := 20, glow := false) -> void:
	for i in segs:
		var a0 := TAU * i / segs
		var a1 := TAU * (i + 1) / segs
		var p0 := basis * Vector3(cos(a0) * R, sin(a0) * R, 0)
		var p1 := basis * Vector3(cos(a1) * R, sin(a1) * R, 0)
		var n := basis * Vector3(0, 0, 1)
		var o0 := p0.normalized() * r
		var o1 := p1.normalized() * r
		_quad(glow, c + p0 - o0, c + p1 - o1, c + p1 + o1, c + p0 + o0, n, col)
		_quad(glow, c + p0 - o0, c + p1 - o1, c + p1 + o1, c + p0 + o0, -n, col.darkened(0.15))
		_quad(glow, c + p0 + n * r, c + p1 + n * r, c + p1 - n * r, c + p0 - n * r, p0 + p1, col.darkened(0.05))


## 不规则山石：抖动的多面锥台
static func rock(c: Vector3, r: float, h: float, seed: float, col: Color) -> void:
	var segs := 7
	var rings := [0.0, 0.45, 0.85, 1.0]
	var pts: Array = []
	for j in rings.size():
		var t: float = rings[j]
		var row: Array = []
		for i in segs:
			var a := TAU * i / segs + _h(seed, float(j)) * 0.4
			var rr: float = r * (1.0 - t * t * 0.85) * (0.75 + 0.5 * _h(seed + i, float(j) * 3.1))
			row.append(c + Vector3(cos(a) * rr, h * t * (0.85 + 0.3 * _h(seed * 2.0 + i, float(j))), sin(a) * rr))
		pts.append(row)
	for j in rings.size() - 1:
		for i in segs:
			var a: Vector3 = pts[j][i]
			var b: Vector3 = pts[j][(i + 1) % segs]
			var cc: Vector3 = pts[j + 1][(i + 1) % segs]
			var d: Vector3 = pts[j + 1][i]
			var m := (a + b + cc + d) * 0.25
			_quad(false, a, b, cc, d, Vector3(m.x - c.x, (m.y - c.y) * 0.3, m.z - c.z), col.darkened(0.15 * _h(seed + i, float(j)) - 0.05 * j))
	var top: Array = pts[rings.size() - 1]
	var tc := Vector3.ZERO
	for p in top:
		tc += p
	tc /= float(top.size())
	for i in segs:
		_tri(false, tc, top[i], top[(i + 1) % segs], Vector3.UP, col.lightened(0.06))


## 台基：石台 + 正面踏步
static func platform(c: Vector3, sx: float, h: float, sz: float, col := C_STONE, steps := true) -> void:
	box(c, sx, h, sz, col)
	box(c + Vector3(0, h - 0.04, 0), sx + 0.03, 0.05, sz + 0.03, col.lightened(0.08))
	if steps:
		var n := 3
		for i in n:
			var t := float(i) / n
			box(c + Vector3(0, 0, sz + 0.09 * (n - i)), sx * 0.32, h * (1.0 - t), 0.05, col.darkened(0.04 * i))


## 殿身：屋边柱 + 墙 + 正门 + 格窗
static func walls(c: Vector3, sx: float, h: float, sz: float, wall := C_WALL, column := C_RED, door := true, posts := 0) -> void:
	box(c, sx * 0.92, h, sz * 0.9, wall)
	# 下碱
	box(c, sx * 0.93, h * 0.16, sz * 0.91, C_STONE_D)
	# 柱：四角 + 正面等距
	var nf := posts if posts >= 2 else maxi(2, int(round(sx / 0.32)) + 1)
	for i in nf:
		var x := lerpf(-sx, sx, float(i) / (nf - 1))
		cyl(c + Vector3(x, 0, sz), 0.055, h, column, 6)
		cyl(c + Vector3(x, 0, -sz), 0.055, h, column, 6)
	for z in [-sz * 0.35, sz * 0.35]:
		cyl(c + Vector3(sx, 0, z), 0.055, h, column, 6)
		cyl(c + Vector3(-sx, 0, z), 0.055, h, column, 6)
	# 梁上彩画带
	box(c + Vector3(0, h - 0.12, 0), sx + 0.02, 0.12, sz + 0.02, C_BAND)
	box(c + Vector3(0, h - 0.14, 0), sx + 0.025, 0.025, sz + 0.025, C_GOLD)
	if door:
		box(c + Vector3(0, 0, sz * 0.9), sx * 0.2, h * 0.68, 0.025, C_RED_D)
		box(c + Vector3(0, h * 0.68, sz * 0.9), sx * 0.22, 0.04, 0.03, C_GOLD)
		for s in [-1.0, 1.0]:
			box(c + Vector3(s * sx * 0.55, h * 0.3, sz * 0.9), sx * 0.17, h * 0.4, 0.02, C_LATTICE)
			for k in 3:
				box(c + Vector3(s * sx * 0.55 + (k - 1) * sx * 0.1, h * 0.3, sz * 0.9 + 0.012), 0.008, h * 0.4, 0.012, C_WOOD_L)


## 屋顶：四坡顶（L>0，正脊长 L）或攒尖（L=0）。W/D 为屋边口半宽/半深，H 为举高，lift 为翼角起翘。
## 瓦垄用相邻条带明暗交替表现；屋边口一圈彩画封屋边板；屋边下一圈暗色椽底。
static func roof(base: Vector3, W: float, D: float, H: float, L: float, tile: Color, lift := 0.22, fascia := C_BAND, rings := 6, edge := 8, gilt := false) -> void:
	var R: Array = []
	for k in rings + 1:
		var t := float(k) / rings
		var wx := lerpf(W, maxf(L * 0.5, 0.0), t)
		var dz := lerpf(D, 0.0, t)
		var y := base.y + H * pow(t, 1.65 if L > 0.05 else 1.35)
		var row: Array = []
		var corners := [Vector2(wx, dz), Vector2(-wx, dz), Vector2(-wx, -dz), Vector2(wx, -dz)]
		for s in 4:
			var A: Vector2 = corners[s]
			var B: Vector2 = corners[(s + 1) % 4]
			for i in edge:
				var p := A.lerp(B, float(i) / edge)
				var f := 0.0
				if wx > 0.001 and dz > 0.001:
					f = pow(clampf(absf(p.x) / wx, 0, 1) * clampf(absf(p.y) / dz, 0, 1), 3.0)
				var up := lift * f * pow(1.0 - t, 2.0)
				var spread := 1.0 + 0.06 * f * (1.0 - t)
				row.append(Vector3(base.x + p.x * spread, y + up, base.z + p.y * spread))
		R.append(row)
	var n: int = 4 * edge
	for k in rings:
		for i in n:
			var a: Vector3 = R[k][i]
			var b: Vector3 = R[k][(i + 1) % n]
			var c: Vector3 = R[k + 1][(i + 1) % n]
			var d: Vector3 = R[k + 1][i]
			var m := (a + b) * 0.5
			var out := Vector3(m.x - base.x, 0, m.z - base.z).normalized() + Vector3.UP * 1.2
			var col := tile if i % 2 == 0 else tile.darkened(0.16)
			if k == 0:
				col = col.lightened(0.05)
			_quad(false, a, b, c, d, out, col)
	# 封屋边板 + 椽底
	var th := 0.07 + H * 0.04
	for i in n:
		var a: Vector3 = R[0][i]
		var b: Vector3 = R[0][(i + 1) % n]
		var out := Vector3((a.x + b.x) * 0.5 - base.x, 0, (a.z + b.z) * 0.5 - base.z).normalized()
		# 大殿用分色压边，金线和青绿边板共用原材质，不叠共面几何。
		if gilt:
			var trim := Vector3.UP * 0.021
			_quad(false, a, b, b - trim, a - trim, out, C_GOLD)
			_quad(false, a - trim, b - trim, b - Vector3.UP * th, a - Vector3.UP * th, out, fascia)
		else:
			_quad(false, a, b, b - Vector3.UP * th, a - Vector3.UP * th, out, fascia)
		var ai := Vector3(base.x + (a.x - base.x) * 0.72, base.y - th, base.z + (a.z - base.z) * 0.72)
		var bi := Vector3(base.x + (b.x - base.x) * 0.72, base.y - th, base.z + (b.z - base.z) * 0.72)
		_quad(false, a - Vector3.UP * th, b - Vector3.UP * th, bi, ai, Vector3.DOWN, C_WOOD.darkened(0.3))
	var top := base.y + H
	# 垂脊 / 角脊：沿每一圈的角点走，贴合凹曲屋面
	for i in 4:
		for k in rings:
			_ridge(R[k][i * edge], R[k + 1][i * edge], tile.darkened(0.35))
	if L > 0.05:
		# 正脊 + 两端脊兽
		box(Vector3(base.x, top - 0.02, base.z), L * 0.5 + 0.06, 0.1 + H * 0.05, 0.05, tile.darkened(0.35))
		for s in [-1.0, 1.0]:
			box(Vector3(base.x + s * (L * 0.5 + 0.04), top, base.z), 0.05, 0.16 + H * 0.12, 0.04, tile.darkened(0.35))
			box(Vector3(base.x + s * (L * 0.5 - 0.02), top + 0.12 + H * 0.1, base.z), 0.06, 0.05, 0.035, C_GOLD)
	else:
		cyl(Vector3(base.x, top - 0.04, base.z), 0.06, 0.12, C_GOLD, 6)
		cyl(Vector3(base.x, top + 0.08, base.z), 0.07, 0.08, C_GOLD, 6, 0.02)
		cyl(Vector3(base.x, top + 0.14, base.z), 0.025, 0.18, C_GOLD, 5, 0.0)


static func _ridge(a: Vector3, b: Vector3, col: Color) -> void:
	var dir := (b - a)
	var side := dir.cross(Vector3.UP).normalized() * 0.035
	var up := Vector3.UP * 0.05
	_quad(false, a + side + up, b + side + up, b - side + up, a - side + up, Vector3.UP, col)
	_quad(false, a + side, b + side, b + side + up, a + side + up, side, col.darkened(0.1))
	_quad(false, a - side, b - side, b - side + up, a - side + up, -side, col.darkened(0.1))


## 屋边下红灯笼（发光）
static func lanterns(c: Vector3, sx: float, sz: float, y: float, n := 2) -> void:
	for i in n:
		var x := lerpf(-sx, sx, (i + 0.5) / n)
		box(c + Vector3(x, y - 0.2, sz), 0.005, 0.1, 0.005, C_WOOD)
		cyl(c + Vector3(x, y - 0.32, sz), 0.05, 0.12, Color(1.0, 0.35, 0.2), 6, 0.05, true)


static func flag(c: Vector3, h: float, col := C_FLAG) -> void:
	cyl(c, 0.025, h, C_WOOD, 5)
	cyl(c + Vector3.UP * h, 0.035, 0.04, C_GOLD, 5, 0.0)
	_quad(false, c + Vector3(0.02, h - 0.04, 0), c + Vector3(0.36, h - 0.08, 0), c + Vector3(0.36, h - 0.34, 0), c + Vector3(0.02, h - 0.4, 0), Vector3.BACK, col)
	_quad(false, c + Vector3(0.02, h - 0.04, 0), c + Vector3(0.36, h - 0.08, 0), c + Vector3(0.36, h - 0.34, 0), c + Vector3(0.02, h - 0.4, 0), Vector3.FORWARD, col.darkened(0.2))


## 一座单屋边殿：台基 + 殿身 + 屋顶，返回屋屋边高度
static func hall_unit(c: Vector3, sx: float, sz: float, wall_h: float, tile: Color, plat_h := 0.18, wall := C_WALL, column := C_RED, pyramid := false, lift := 0.22) -> float:
	platform(c, sx + 0.12, plat_h, sz + 0.12)
	var y := c.y + plat_h
	walls(Vector3(c.x, y, c.z), sx, wall_h, sz, wall, column)
	var ry := y + wall_h
	roof(Vector3(c.x, ry, c.z), sx + 0.28, sz + 0.26, 0.42 + sx * 0.32, 0.0 if pyramid else sx * 1.1, tile, lift)
	return ry


# ------------------------------------------------------------------ 各建筑 ----
## 宗门大殿（2 格）。重制 M1-C：主殿按「台基—柱网—门窗—屋顶」四个模块重做，三档轮廓明显不同：
## 初建：两层青石台基 + 五开间 + 单层歇山青黑瓦；中阶：加石栏、两重屋顶；高阶：三层台基、两重屋顶、东西侧廊、正脊宝珠。
## 配色：青黑瓦、深栗柱、淡灰青石、少量暗金，不用整块亮白台面。
const HALL_TILE := Color(0.19, 0.23, 0.27)
const HALL_COL := Color(0.36, 0.14, 0.10)
const HALL_STONE := Color(0.47, 0.49, 0.48)
const HALL_STONE_D := Color(0.36, 0.38, 0.37)
const HALL_WALL := Color(0.80, 0.74, 0.62)
const HALL_GOLD := Color(0.62, 0.48, 0.22)

static func _hall_base(levels: int) -> float:
	var y := 0.0
	var sx := 1.62
	var sz := 1.22
	for l in levels:
		var h := 0.16 if l == 0 else 0.13
		# 每层台基：主体 + 压沿条石 + 底部暗色勒脚
		box(Vector3(0, y, 0), sx, h, sz, HALL_STONE_D if l == 0 else HALL_STONE)
		box(Vector3(0, y + h - 0.035, 0), sx + 0.03, 0.04, sz + 0.03, HALL_STONE.lightened(0.06))
		y += h
		sx -= 0.13
		sz -= 0.1
	# 正面踏跺对正门轴：中间御路石 + 两侧台阶，最下一级落地
	var steps := maxi(3, levels * 2 + 1)
	for i in steps:
		var t := float(i) / steps
		var hh := y * (1.0 - t)
		var zz := 1.22 + 0.10 * (steps - i)
		box(Vector3(0, 0, zz - 0.05), 0.5, hh, 0.05, HALL_STONE.darkened(0.03 * (i % 2)))
	box(Vector3(0, 0, 1.22 + 0.05 * steps), 0.12, y * 0.55, 0.05 * steps, HALL_STONE_D)
	for s in [-1.0, 1.0]:
		box(Vector3(s * 0.56, 0, 1.22 + 0.05 * steps), 0.05, y + 0.02, 0.05 * steps + 0.02, HALL_STONE_D)
	return y


static func _hall_body(y: float, sx: float, sz: float, h: float, bays: int) -> void:
	# 殿身：槛墙 + 隔扇门窗 + 柱网（柱础落在台面，柱头接额梁）
	box(Vector3(0, y, -0.02), sx * 0.96, h, sz * 0.92, HALL_WALL)
	box(Vector3(0, y, -0.02), sx * 0.97, h * 0.2, sz * 0.93, HALL_STONE_D)
	var cols := bays + 1
	for i in cols:
		var x := lerpf(-sx, sx, float(i) / bays)
		for z in [sz, -sz]:
			cyl(Vector3(x, y, z), 0.085, 0.05, HALL_STONE_D, 8, 0.07)
			cyl(Vector3(x, y + 0.05, z), 0.058, h - 0.05, HALL_COL, 8)
	for z in [-sz * 0.33, sz * 0.33]:
		for x in [sx, -sx]:
			cyl(Vector3(x, y, z), 0.085, 0.05, HALL_STONE_D, 8, 0.07)
			cyl(Vector3(x, y + 0.05, z), 0.058, h - 0.05, HALL_COL, 8)
	# 额梁 + 平板梁 + 斗拱（每柱头一组，屋下读得出结构）
	box(Vector3(0, y + h - 0.13, 0), sx + 0.03, 0.1, sz + 0.03, HALL_COL.darkened(0.15))
	box(Vector3(0, y + h - 0.03, 0), sx + 0.05, 0.03, sz + 0.05, Color(0.16, 0.30, 0.30))
	for i in cols:
		var x := lerpf(-sx, sx, float(i) / bays)
		for z in [sz + 0.03, -sz - 0.03]:
			box(Vector3(x, y + h, z), 0.06, 0.05, 0.06, HALL_COL)
			box(Vector3(x, y + h + 0.05, z), 0.12, 0.035, 0.08, HALL_GOLD.darkened(0.25))
	# 正面：中三间隔扇门，梢间槛窗；门缝、横披、门钉
	var bw := 2.0 * sx / bays
	for i in bays:
		var cx := -sx + bw * (i + 0.5)
		var zf := sz * 0.93
		var mid := absi(i - bays / 2) <= 1
		var top := h * (0.78 if mid else 0.72)
		var bot := 0.0 if mid else h * 0.2
		box(Vector3(cx, y + bot, zf), bw * 0.44, top - bot, 0.02, Color(0.42, 0.16, 0.10))
		# 格心窗纸（槅扇色，夜里亮暖光，见 set_night）
		box(Vector3(cx, y + bot + (top - bot) * 0.38, zf + 0.022), bw * 0.4, (top - bot) * 0.5, 0.003, C_LATTICE)
		# 格心：竖棂
		for k in 4:
			var lx := cx + (k - 1.5) * bw * 0.2
			box(Vector3(lx, y + bot + (top - bot) * 0.35, zf + 0.028), 0.007, (top - bot) * 0.55, 0.008, HALL_COL.darkened(0.35))
		box(Vector3(cx, y + bot + (top - bot) * 0.35, zf + 0.029), bw * 0.42, 0.007, 0.008, HALL_COL.darkened(0.35))
		box(Vector3(cx, y + top + 0.02, zf), bw * 0.46, 0.06, 0.022, HALL_COL.darkened(0.1))
		if i == bays / 2:
			box(Vector3(cx, y, zf + 0.02), 0.006, top, 0.006, Color(0.1, 0.05, 0.03))
			for sd in [-1.0, 1.0]:
				box(Vector3(cx + sd * 0.05, y + top * 0.45, zf + 0.024), 0.012, 0.04, 0.01, HALL_GOLD)
	# 匾额槽（只留底板，不写假字）
	box(Vector3(0, y + h - 0.02, sz + 0.06), 0.26, 0.16, 0.02, Color(0.12, 0.22, 0.24))
	box(Vector3(0, y + h + 0.0, sz + 0.075), 0.22, 0.12, 0.008, HALL_GOLD.darkened(0.1))


static func _hall_rail(y: float, sx: float, sz: float) -> void:
	# 台基石栏：望柱 + 栏板，正面中段留口
	var n := 9
	for i in n:
		var x := lerpf(-sx, sx, float(i) / (n - 1))
		if absf(x) < 0.55:
			continue
		cyl(Vector3(x, y, sz), 0.03, 0.2, HALL_STONE.lightened(0.04), 6)
		if i < n - 1 and absf(lerpf(-sx, sx, float(i + 1) / (n - 1))) >= 0.55:
			box(Vector3(x + sx / (n - 1), y, sz), sx / (n - 1) - 0.03, 0.12, 0.012, HALL_STONE)
	for s in [-1.0, 1.0]:
		for k in 5:
			var z := lerpf(-sz, sz, k / 4.0)
			cyl(Vector3(s * sx, y, z), 0.03, 0.2, HALL_STONE.lightened(0.04), 6)
		box(Vector3(s * sx, y, 0), 0.012, 0.12, sz, HALL_STONE)


static func _k_hall(tier: int) -> void:
	# 主殿撑满 2 格占地（原 GLB 殿宽约 3.8 米），整体放大 1.12
	set_xf(Transform3D(Basis().scaled(Vector3.ONE * (1.12 if tier < 2 else 1.08)), Vector3.ZERO))   # 高阶带侧廊，略收一点免得出占地
	var levels := 2 if tier < 2 else 3
	var y := _hall_base(levels)
	var sx := 1.12 if tier < 2 else 0.92
	var sz := 0.72
	var h := 0.92
	_hall_body(y, sx, sz, h, 5)
	if tier == 0:
		# 初建：单层歇山，出挑深、翼角起翘
		roof(Vector3(0, y + h + 0.06, -0.02), sx + 0.46, sz + 0.42, 0.62, 1.15, HALL_TILE, 0.26, Color(0.14, 0.26, 0.27), 7, 9, false)
	else:
		_hall_rail(y, sx + 0.3, sz + 0.28)
		# 两重屋顶：下层一圈腰顶 + 上层殿身收进 + 上顶
		roof(Vector3(0, y + h + 0.04, -0.02), sx + 0.5, sz + 0.44, 0.34, sx * 2.0 + 0.3, HALL_TILE, 0.22, Color(0.14, 0.26, 0.27), 4, 9, true)
		var y2 := y + h + 0.2
		box(Vector3(0, y2, -0.02), sx * 0.78, 0.36, sz * 0.7, HALL_WALL.darkened(0.05))
		for i in 6:
			var x := lerpf(-sx * 0.78, sx * 0.78, i / 5.0)
			cyl(Vector3(x, y2, sz * 0.7), 0.045, 0.36, HALL_COL, 6)
		box(Vector3(0, y2 + 0.28, 0), sx * 0.8, 0.08, sz * 0.72, Color(0.16, 0.30, 0.30))
		roof(Vector3(0, y2 + 0.36, -0.02), sx + 0.3, sz + 0.34, 0.66, 1.0, HALL_TILE, 0.3, Color(0.14, 0.26, 0.27), 7, 9, true)
	if tier >= 2:
		# 东西侧廊：低一级的连廊，单坡顶贴主殿山墙，扩大主次层次
		for s in [-1.0, 1.0]:
			var cx: float = s * (sx + 0.52)
			box(Vector3(cx, y - 0.13, 0.05), 0.34, 0.13, 0.5, HALL_STONE)
			for k in 3:
				cyl(Vector3(cx + s * 0.26, y, lerpf(-0.42, 0.42, k / 2.0)), 0.04, 0.6, HALL_COL, 6)
			box(Vector3(cx, y, 0.05), 0.32, 0.6, 0.04, HALL_WALL)
			roof(Vector3(cx, y + 0.6, 0.05), 0.38, 0.56, 0.24, 0.4, HALL_TILE, 0.14, Color(0.14, 0.26, 0.27), 4, 6, false)
		# 正脊宝珠（暗金，不发光）
		var top := y + h + 0.2 + 0.36 + 0.66
		cyl(Vector3(0, top, -0.02), 0.06, 0.08, HALL_GOLD, 8, 0.045)
		cyl(Vector3(0, top + 0.08, -0.02), 0.045, 0.09, HALL_GOLD.lightened(0.1), 8, 0.02)
	# 灯笼挂屋下（中阶以上）（夜里暖窗之外的少量暖点）
	if tier >= 1:
		for x in [-0.8, 0.8]:
			var hook := Vector3(x, y + h - 0.08, sz + 0.34)
			box(hook - Vector3.UP * 0.08, 0.006, 0.09, 0.006, C_WOOD)
			cyl(hook - Vector3.UP * 0.22, 0.055, 0.13, Color(1.0, 0.30, 0.10), 8, 0.055, true)


## 弟子舍：一进小院，二阶后起二层
static func _k_dorm(tier: int) -> void:
	var ry := hall_unit(Vector3(0, 0, -0.1), 0.62, 0.42, 0.62, C_TILE, 0.12)
	if tier >= 1:
		walls(Vector3(0, ry + 0.16, -0.1), 0.48, 0.38, 0.32, C_WALL, C_RED, false)
		roof(Vector3(0, ry + 0.54, -0.1), 0.72, 0.56, 0.42, 0.55, C_TILE, 0.22)
	# 院墙
	box(Vector3(-0.85, 0, 0.35), 0.04, 0.32, 0.5, C_WALL)
	box(Vector3(0.85, 0, 0.35), 0.04, 0.32, 0.5, C_WALL)
	box(Vector3(-0.85, 0.32, 0.35), 0.07, 0.05, 0.53, C_TILE)
	box(Vector3(0.85, 0.32, 0.35), 0.07, 0.05, 0.53, C_TILE)
	if tier >= 2:
		lanterns(Vector3(0, 0.12, -0.1), 0.6, 0.45, ry, 2)


## 重制 M2 弟子舍：三款按建筑编号轮换（Sect.arch_kind），每款三档，配色随主殿（青黑瓦、深栗柱、灰青石）。
## 0 一进小院：三开间正房 + 前院矮墙门楼；中阶加东厢；高阶正房起二层。
static func _k_dorm0(tier: int) -> void:
	platform(Vector3(0, 0, -0.3), 0.66, 0.1, 0.4, HALL_STONE_D, false)
	_dorm_house(Vector3(0, 0.1, -0.3), 0.6, 0.36, 0.58, 4)
	var ry := 0.1 + 0.58
	if tier >= 2:
		walls(Vector3(0, ry + 0.08, -0.3), 0.46, 0.34, 0.28, HALL_WALL, HALL_COL, false, 4)
		roof(Vector3(0, ry + 0.42, -0.3), 0.62, 0.42, 0.26, 0.6, HALL_TILE, 0.14, Color(0.14, 0.26, 0.27), 5, 6)
	# 前院：矮墙压瓦 + 门楼
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.86, 0, 0.42), 0.04, 0.26, 0.42, HALL_WALL)
		box(Vector3(sx * 0.86, 0.26, 0.42), 0.07, 0.04, 0.45, HALL_TILE)
		box(Vector3(sx * 0.5, 0, 0.84), 0.32, 0.26, 0.04, HALL_WALL)
		box(Vector3(sx * 0.5, 0.26, 0.84), 0.34, 0.04, 0.07, HALL_TILE)
	for sx in [-1.0, 1.0]:
		cyl(Vector3(sx * 0.16, 0, 0.84), 0.03, 0.42, HALL_COL, 6)
	roof(Vector3(0, 0.42, 0.84), 0.26, 0.11, 0.1, 0.3, HALL_TILE, 0.06, C_WOOD.darkened(0.3), 3, 4)
	box(Vector3(0, 0, 0.42), 0.12, 0.012, 0.4, HALL_STONE)
	if tier >= 1:
		_dorm_house(Vector3(0.52, 0, 0.36), 0.26, 0.3, 0.44, 3)


## 1 林间木舍：石墩托起的木地台、长坡顶、竹篱；中阶加檐廊坐凳；高阶添侧屋。
static func _k_dorm1(tier: int) -> void:
	for x in [-0.55, 0.0, 0.55]:
		for z in [-0.35, 0.35]:
			cyl(Vector3(x, 0, z), 0.07, 0.16, HALL_STONE_D, 6, 0.055)
	box(Vector3(0, 0.16, 0), 0.68, 0.05, 0.46, C_WOOD)
	box(Vector3(0, 0.21, -0.05), 0.6, 0.5, 0.34, C_WOOD_L)
	for x in [-0.6, -0.2, 0.2, 0.6]:
		cyl(Vector3(x, 0.21, 0.32), 0.03, 0.52, HALL_COL, 6)
	box(Vector3(0, 0.21, 0.3), 0.12, 0.36, 0.012, C_LATTICE)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.38, 0.38, 0.3), 0.12, 0.16, 0.012, C_LATTICE)
		for k in 3:
			box(Vector3(sx * 0.38 + (k - 1) * 0.06, 0.38, 0.31), 0.006, 0.16, 0.008, C_WOOD_L)
	roof(Vector3(0, 0.71, -0.02), 0.76, 0.52, 0.24, 1.15, HALL_TILE.darkened(0.05), 0.08, C_WOOD.darkened(0.2), 5, 6)
	# 竹篱（前方半圈，留门口）
	for i in 9:
		var x := lerpf(-0.9, 0.9, i / 8.0)
		if absf(x) < 0.2:
			continue
		cyl(Vector3(x, 0, 0.82), 0.018, 0.3, Color(0.52, 0.56, 0.32), 5)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.55, 0.2, 0.82), 0.35, 0.012, 0.012, Color(0.48, 0.5, 0.3))
	box(Vector3(0, 0, 0.55), 0.14, 0.16, 0.05, HALL_STONE)
	if tier >= 1:
		box(Vector3(0, 0.21, 0.42), 0.6, 0.12, 0.05, C_WOOD)
	if tier >= 2:
		# 侧屋放在前右角，正面看得见
		platform(Vector3(0.66, 0, 0.5), 0.26, 0.08, 0.24, HALL_STONE_D, false)
		box(Vector3(0.66, 0.08, 0.5), 0.22, 0.34, 0.2, HALL_WALL)
		box(Vector3(0.66, 0.08, 0.705), 0.06, 0.24, 0.01, Color(0.42, 0.16, 0.10))
		roof(Vector3(0.66, 0.42, 0.5), 0.3, 0.28, 0.2, 0.0, HALL_TILE, 0.08, C_WOOD.darkened(0.2), 3, 4)


## 2 石基廊屋：条石台基、前出廊、悬一对灯笼；中阶加后罩小屋；高阶两层出平座。
static func _k_dorm2(tier: int) -> void:
	platform(Vector3(0, 0, 0), 0.8, 0.16, 0.56, HALL_STONE, true)
	_dorm_house(Vector3(0, 0.16, -0.08), 0.64, 0.34, 0.6, 5, true, true)
	var ry := 0.16 + 0.6
	if tier >= 1:
		box(Vector3(0, 0, -0.78), 0.4, 0.3, 0.16, HALL_WALL.darkened(0.05))
		roof(Vector3(0, 0.3, -0.78), 0.5, 0.24, 0.14, 0.5, HALL_TILE, 0.06, C_WOOD.darkened(0.2), 3, 4)
	if tier >= 2:
		box(Vector3(0, ry + 0.06, -0.08), 0.58, 0.04, 0.42, C_WOOD)
		for i in 7:
			cyl(Vector3(lerpf(-0.56, 0.56, i / 6.0), ry + 0.1, 0.34), 0.012, 0.12, HALL_COL, 4)
		walls(Vector3(0, ry + 0.1, -0.1), 0.48, 0.32, 0.3, HALL_WALL, HALL_COL, false, 4)
		roof(Vector3(0, ry + 0.42, -0.1), 0.62, 0.44, 0.26, 0.7, HALL_TILE, 0.14, Color(0.14, 0.26, 0.27), 5, 6)
	lanterns(Vector3(0, 0.16, -0.08), 0.42, 0.52, ry - 0.02, 2)


## 弟子舍共用：一座小屋（墙 + 柱 + 门窗 + 屋顶）。porch 前出一步廊。
static func _dorm_house(c: Vector3, sx: float, sz: float, h: float, posts: int, roof_on := true, porch := false) -> void:
	box(c, sx * 0.94, h, sz * 0.9, HALL_WALL)
	box(c, sx * 0.95, h * 0.18, sz * 0.91, HALL_STONE_D)
	for i in posts:
		var x := lerpf(-sx, sx, float(i) / (posts - 1))
		cyl(c + Vector3(x, 0, sz), 0.035, h, HALL_COL, 6)
		if porch:
			cyl(c + Vector3(x, 0, sz + 0.18), 0.032, h, HALL_COL, 6)
	box(c + Vector3(0, h - 0.07, 0), sx + 0.02, 0.07, sz + 0.02, HALL_COL.darkened(0.15))
	box(c + Vector3(0, 0, sz * 0.91), sx * 0.18, h * 0.7, 0.02, Color(0.42, 0.16, 0.10))
	for sd in [-1.0, 1.0]:
		box(c + Vector3(sd * sx * 0.58, h * 0.3, sz * 0.91), sx * 0.2, h * 0.36, 0.016, C_LATTICE)
		for k in 3:
			box(c + Vector3(sd * sx * 0.58 + (k - 1) * sx * 0.11, h * 0.3, sz * 0.91 + 0.01), 0.006, h * 0.36, 0.008, C_WOOD_L)
	if roof_on:
		var d := sz + (0.32 if porch else 0.2)
		roof(c + Vector3(0, h, 0.09 if porch else 0.0), sx + 0.16, d - 0.04, 0.22 + sx * 0.12, sx * 1.3, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 5, 6)


## 坊市：两排摊棚 + 中间牌楼小亭 + 幌子
static func _k_market(tier: int) -> void:
	platform(Vector3.ZERO, 0.92, 0.08, 0.88, C_STONE, false)
	for s in [-1.0, 1.0]:
		var c := Vector3(s * 0.52, 0.08, -0.15)
		box(c, 0.32, 0.3, 0.5, C_WOOD_L)
		box(c + Vector3(0, 0.3, 0.0), 0.34, 0.03, 0.52, C_WOOD)
		roof(c + Vector3(0, 0.55, 0), 0.46, 0.62, 0.28, 0.3, C_TILE, 0.12, C_RED)
		for k in 3:
			cyl(c + Vector3(s * -0.34, 0, -0.4 + k * 0.4), 0.03, 0.55, C_RED, 5)
		box(c + Vector3(s * -0.2, 0.3, 0.2), 0.08, 0.08, 0.08, Color(0.75, 0.6, 0.3))
		box(c + Vector3(s * -0.2, 0.3, -0.2), 0.08, 0.06, 0.08, Color(0.4, 0.55, 0.3))
	var p := Vector3(0, 0.08, 0.55)
	for s in [-1.0, 1.0]:
		cyl(p + Vector3(s * 0.22, 0, 0), 0.04, 0.75, C_RED, 6)
	box(p + Vector3(0, 0.62, 0), 0.3, 0.1, 0.04, C_BAND)
	box(p + Vector3(0, 0.64, 0.04), 0.14, 0.06, 0.01, C_GOLD)
	roof(p + Vector3(0, 0.75, 0), 0.38, 0.14, 0.2, 0.4, C_TILE_G, 0.12)
	flag(Vector3(0.55, 0.08, 0.72), 1.1, Color(0.85, 0.55, 0.15))
	flag(Vector3(-0.88, 0.08, 0.72), 1.0)
	if tier >= 1:
		lanterns(Vector3(0, 0.08, 0.55), 0.22, 0.02, 0.83, 2)


## 重制 M2 坊市：三款按编号轮换（Sect.arch_kind）。配色随主殿；货物色块小而碎，远看是热闹的杂色。
const MK_GOODS := [Color(0.78, 0.58, 0.28), Color(0.42, 0.56, 0.32), Color(0.66, 0.3, 0.22), Color(0.5, 0.42, 0.62), Color(0.82, 0.76, 0.6)]
const MK_CLOTH := Color(0.64, 0.54, 0.38)


## 坊市共用：一个摊位（四柱布棚 + 案板 + 货物）
static func _mk_stall(c: Vector3, w: float, d: float, cloth: Color, seed: int) -> void:
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(c + Vector3(sx * w, 0, sz * d), 0.018, 0.42, C_WOOD, 5)
	box(c + Vector3(0, 0.2, d * 0.4), w * 0.95, 0.03, d * 0.5, C_WOOD_L)
	for k in 3:
		var g: Color = MK_GOODS[(seed + k) % MK_GOODS.size()]
		box(c + Vector3((k - 1) * w * 0.6, 0.23, d * 0.4), w * 0.22, 0.05 + 0.02 * k, d * 0.3, g)
	# 布棚：前低后高的一片斜布 + 前沿垂边
	var x0 := c.x - w - 0.06
	var x1 := c.x + w + 0.06
	var zf := c.z + d + 0.08
	var zb := c.z - d - 0.08
	var yf := c.y + 0.4
	var yb := c.y + 0.5
	var nrm := Vector3(0, 1, 0.5).normalized()
	_quad(false, Vector3(x0, yb, zb), Vector3(x1, yb, zb), Vector3(x1, yf, zf), Vector3(x0, yf, zf), nrm, cloth)
	_quad(false, Vector3(x0, yf - 0.01, zf), Vector3(x1, yf - 0.01, zf), Vector3(x1, yb - 0.01, zb), Vector3(x0, yb - 0.01, zb), -nrm, cloth.darkened(0.3))
	box(c + Vector3(0, 0.36, d + 0.06), w + 0.06, 0.06, 0.006, cloth.darkened(0.2))


## 0 街口集市：牌楼 + 两排摊位；中阶加灯笼和货车；高阶后加二层货楼。
static func _k_market0(tier: int) -> void:
	platform(Vector3.ZERO, 0.92, 0.05, 0.9, HALL_STONE, false)
	box(Vector3(0, 0.05, 0), 0.14, 0.006, 0.86, HALL_STONE_D)
	for i in 3:
		var z := -0.5 + i * 0.42
		_mk_stall(Vector3(-0.52, 0.05, z), 0.2, 0.15, MK_CLOTH if i % 2 == 0 else Color(0.62, 0.32, 0.24), i)
		_mk_stall(Vector3(0.52, 0.05, z), 0.2, 0.15, Color(0.4, 0.5, 0.52) if i % 2 == 0 else MK_CLOTH, i + 2)
	var p := Vector3(0, 0.05, 0.84)
	for sx in [-1.0, 1.0]:
		cyl(p + Vector3(sx * 0.24, 0, 0), 0.035, 0.72, HALL_COL, 6)
	box(p + Vector3(0, 0.56, 0), 0.3, 0.09, 0.035, C_WOOD.darkened(0.2))
	box(p + Vector3(0, 0.58, 0.036), 0.13, 0.05, 0.01, C_GOLD)
	roof(p + Vector3(0, 0.72, 0), 0.4, 0.13, 0.16, 0.4, HALL_TILE, 0.08, Color(0.14, 0.26, 0.27), 3, 4)
	if tier >= 1:
		lanterns(p, 0.24, 0.03, 0.66, 2)
		box(Vector3(0.0, 0.05, -0.1), 0.1, 0.12, 0.16, C_WOOD)
		cyl(Vector3(-0.1, 0.05, -0.1), 0.07, 0.03, C_WOOD.darkened(0.2), 8)
	if tier >= 2:
		var h := Vector3(0, 0.05, -0.82)
		box(h, 0.5, 0.36, 0.14, HALL_WALL)
		box(h + Vector3(0, 0.36, 0), 0.52, 0.04, 0.16, C_WOOD)
		box(h + Vector3(0, 0.4, 0), 0.46, 0.26, 0.12, HALL_WALL)
		roof(h + Vector3(0, 0.66, 0), 0.62, 0.24, 0.18, 0.7, HALL_TILE, 0.1, Color(0.14, 0.26, 0.27), 4, 5)
		flag(Vector3(0.75, 0.05, -0.72), 1.0, Color(0.72, 0.28, 0.2))


## 1 临街茶楼：两层木楼、二楼挑台、门前布幌与茶座；中阶加侧棚；高阶三层出顶。
static func _k_market1(tier: int) -> void:
	platform(Vector3(0, 0, -0.15), 0.78, 0.1, 0.6, HALL_STONE, true)
	var c := Vector3(0, 0.1, -0.25)
	box(c, 0.66, 0.42, 0.42, C_WOOD_L)
	for i in 5:
		var x := lerpf(-0.66, 0.66, i / 4.0)
		cyl(c + Vector3(x, 0, 0.44), 0.03, 0.42, HALL_COL, 6)
	for i in 4:
		box(c + Vector3(lerpf(-0.48, 0.48, i / 3.0), 0.06, 0.43), 0.14, 0.3, 0.012, C_LATTICE)
	box(c + Vector3(0, 0.42, 0.05), 0.76, 0.04, 0.54, C_WOOD)
	for i in 9:
		cyl(c + Vector3(lerpf(-0.72, 0.72, i / 8.0), 0.46, 0.56), 0.01, 0.12, C_WOOD.darkened(0.2), 4)
	box(c + Vector3(0, 0.56, 0.56), 0.74, 0.012, 0.012, C_WOOD.darkened(0.2))
	box(c + Vector3(0, 0.46, -0.02), 0.6, 0.34, 0.36, C_WOOD_L)
	roof(c + Vector3(0, 0.8, 0), 0.84, 0.58, 0.26, 0.7, HALL_TILE, 0.14, Color(0.14, 0.26, 0.27), 5, 6)
	# 布幌 + 茶座
	cyl(Vector3(0.7, 0, 0.6), 0.016, 0.9, C_WOOD, 5)
	box(Vector3(0.62, 0.5, 0.6), 0.07, 0.3, 0.008, MK_CLOTH)
	for sx in [-1.0, 1.0]:
		cyl(Vector3(sx * 0.32, 0, 0.62), 0.09, 0.12, C_WOOD, 8)
		cyl(Vector3(sx * 0.32 + 0.14, 0, 0.62), 0.035, 0.08, C_WOOD.darkened(0.15), 6)
	if tier >= 1:
		box(Vector3(-0.66, 0.1, 0.36), 0.18, 0.012, 0.16, MK_CLOTH)
		for sz in [0.22, 0.5]:
			cyl(Vector3(-0.8, 0, sz), 0.015, 0.4, C_WOOD, 5)
		box(Vector3(-0.66, 0.4, 0.36), 0.2, 0.012, 0.18, Color(0.62, 0.32, 0.24))
		lanterns(c, 0.66, 0.45, 0.4, 2)
	if tier >= 2:
		box(c + Vector3(0, 0.9, -0.02), 0.4, 0.24, 0.26, C_WOOD_L)
		roof(c + Vector3(0, 1.14, -0.02), 0.56, 0.4, 0.22, 0.5, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)


## 2 货栈：硬山仓房 + 前檐卸货棚 + 堆货；中阶加秤台和货车；高阶旁起货塔。
static func _k_market2(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.06, 0.88, HALL_STONE_D, false)
	var c := Vector3(0, 0.06, -0.35)
	box(c, 0.7, 0.5, 0.32, HALL_WALL)
	box(c, 0.71, 0.12, 0.33, HALL_STONE_D)
	box(c + Vector3(0, 0, 0.325), 0.22, 0.38, 0.012, C_WOOD.darkened(0.25))
	roof(c + Vector3(0, 0.5, 0), 0.8, 0.44, 0.24, 1.1, HALL_TILE, 0.06, C_WOOD.darkened(0.2), 4, 5)
	for i in 4:
		cyl(Vector3(lerpf(-0.66, 0.66, i / 3.0), 0.06, 0.25), 0.028, 0.42, C_WOOD, 5)
	box(Vector3(0, 0.48, 0.12), 0.72, 0.016, 0.2, MK_CLOTH.darkened(0.1))
	for i in 6:
		var x := lerpf(-0.62, 0.62, i / 5.0)
		var hgt := 0.1 + 0.05 * (i % 3)
		box(Vector3(x, 0.06, 0.55 + 0.08 * (i % 2)), 0.09, hgt, 0.09, C_WOOD_L if i % 2 == 0 else C_WOOD)
	for k in 3:
		cyl(Vector3(-0.72 + k * 0.1, 0.06, 0.78), 0.05, 0.14, Color(0.55, 0.42, 0.28), 8)
	if tier >= 1:
		box(Vector3(0.6, 0.06, 0.78), 0.12, 0.04, 0.1, C_WOOD.darkened(0.15))
		cyl(Vector3(0.6, 0.1, 0.78), 0.01, 0.3, C_WOOD, 4)
		box(Vector3(0.0, 0.06, 0.72), 0.16, 0.08, 0.1, C_WOOD)
		for sx in [-1.0, 1.0]:
			cyl(Vector3(sx * 0.17, 0.1, 0.72), 0.07, 0.02, C_WOOD.darkened(0.3), 8)
	if tier >= 2:
		var t := Vector3(0.74, 0.06, -0.62)
		box(t, 0.16, 0.8, 0.16, HALL_WALL)
		box(t + Vector3(0, 0.62, 0.162), 0.06, 0.1, 0.01, C_LATTICE)
		roof(t + Vector3(0, 0.8, 0), 0.26, 0.26, 0.18, 0.0, HALL_TILE, 0.1, Color(0.14, 0.26, 0.27), 3, 4)


## 灵纹长廊：两排廊柱 + 长坡顶，地面发光灵纹
static func _k_corridor(tier: int) -> void:
	platform(Vector3.ZERO, 0.95, 0.1, 0.36, C_STONE, false)
	for i in 6:
		var x := lerpf(-0.85, 0.85, i / 5.0)
		cyl(Vector3(x, 0.1, 0.26), 0.035, 0.62, C_RED, 6)
		cyl(Vector3(x, 0.1, -0.26), 0.035, 0.62, C_RED, 6)
	box(Vector3(0, 0.66, 0.26), 0.9, 0.06, 0.03, C_BAND)
	box(Vector3(0, 0.66, -0.26), 0.9, 0.06, 0.03, C_BAND)
	box(Vector3(0, 0.1, 0.26), 0.9, 0.12, 0.02, C_RED_D)
	roof(Vector3(0, 0.72, 0), 0.92, 0.42, 0.3, 1.5, C_TILE_G, 0.1)
	for i in 5:
		box(Vector3(lerpf(-0.7, 0.7, i / 4.0), 0.105, 0), 0.06, 0.01, 0.15, C_QI, true)
	box(Vector3(0, 0.104, 0), 0.82, 0.008, 0.02, C_QI, true)
	if tier >= 1:
		lanterns(Vector3(0, 0, 0.0), 0.8, 0.3, 0.72, 3)


## 功德殿：绿琉璃单屋边殿 + 香炉
static func _k_merit(tier: int) -> void:
	var ry := hall_unit(Vector3(0, 0, -0.15), 0.62, 0.46, 0.66, C_TILE_G, 0.2)
	cyl(Vector3(0, 0, 0.62), 0.11, 0.18, C_BRONZE, 8, 0.15)
	cyl(Vector3(0, 0.18, 0.62), 0.15, 0.05, C_BRONZE, 8, 0.07)
	for s in [-1.0, 0.0, 1.0]:
		cyl(Vector3(s * 0.04, 0.23, 0.62), 0.006, 0.12, C_FIRE, 4, -1.0, true)
	box(Vector3(0, ry - 0.3, 0.33), 0.16, 0.12, 0.01, C_GOLD)
	if tier >= 1:
		lanterns(Vector3(0, 0.2, -0.15), 0.6, 0.5, ry, 2)


## 执法堂：青砖墙、黑瓦、门前石狮与鸣冤鼓
static func _k_law(tier: int) -> void:
	var ry := hall_unit(Vector3(0, 0, -0.15), 0.62, 0.46, 0.68, C_TILE_B, 0.22, Color(0.46, 0.47, 0.50), C_RED_D)
	for s in [-1.0, 1.0]:
		box(Vector3(s * 0.42, 0, 0.62), 0.08, 0.1, 0.1, C_STONE_D)
		box(Vector3(s * 0.42, 0.1, 0.6), 0.06, 0.16, 0.07, C_STONE)
		box(Vector3(s * 0.42, 0.26, 0.64), 0.065, 0.08, 0.06, C_STONE)
	cyl(Vector3(0.72, 0, 0.45), 0.02, 0.4, C_WOOD, 5)
	var b := Basis(Vector3.RIGHT, PI * 0.5)
	hoop(Vector3(0.72, 0.42, 0.45), 0.1, 0.02, b, C_RED, 12)
	cyl(Vector3(0.72, 0.36, 0.45), 0.1, 0.12, C_RED_D, 10)
	if tier >= 1:
		lanterns(Vector3(0, 0.22, -0.15), 0.6, 0.5, ry, 2)


## 藏经阁：三层楼阁、三双层屋顶
static func _k_library(tier: int) -> void:
	platform(Vector3.ZERO, 0.85, 0.16, 0.8)
	var y := 0.16
	var sx := 0.62
	var floors := 3 if tier < 2 else 4
	for f in floors:
		var h := 0.5 - f * 0.05
		walls(Vector3(0, y, 0), sx, h, sx * 0.85, C_WALL if f == 0 else C_RED, C_RED, f == 0)
		roof(Vector3(0, y + h, 0), sx + 0.24, sx * 0.85 + 0.22, 0.3 if f < floors - 1 else 0.48, 0.0 if f == floors - 1 else sx * 0.9, C_TILE_G, 0.24)
		box(Vector3(0, y + h, 0), sx + 0.04, 0.04, sx * 0.85 + 0.04, C_RED)
		y += h + 0.18
		sx *= 0.8
	box(Vector3(0, 0.75, 0.62), 0.14, 0.1, 0.01, C_GOLD)
	if tier >= 1:
		lanterns(Vector3(0, 0, 0), 0.6, 0.6, 0.66, 2)


## 重制 M2 藏经阁 0 重楼：逐层收分的楼阁，每层挑出平座栏杆；初建两层，中阶三层，高阶四层加宝顶。
static func _k_library0(tier: int) -> void:
	platform(Vector3.ZERO, 0.84, 0.14, 0.78, HALL_STONE, true)
	var y := 0.14
	var sx := 0.6
	var floors := 2 + tier
	for f in floors:
		var h := 0.44 - f * 0.05
		box(Vector3(0, y, 0), sx, h, sx * 0.82, HALL_WALL if f == 0 else C_WOOD_L)
		for i in 4:
			var x := lerpf(-sx, sx, i / 3.0)
			cyl(Vector3(x, y, sx * 0.82 + 0.01), 0.026, h, HALL_COL, 6)
		box(Vector3(0, y + h * 0.12, sx * 0.82 + 0.005), sx * 0.7, h * 0.7, 0.008, C_LATTICE)
		var top := f == floors - 1
		roof(Vector3(0, y + h, 0), sx + 0.2, sx * 0.82 + 0.18, 0.26 if not top else 0.36, 0.0 if top else sx * 0.9, HALL_TILE, 0.16, Color(0.14, 0.26, 0.27), 4, 5)
		if not top:
			box(Vector3(0, y + h + 0.12, 0), sx * 0.9, 0.03, sx * 0.75, C_WOOD)
			for i in 7:
				cyl(Vector3(lerpf(-sx * 0.88, sx * 0.88, i / 6.0), y + h + 0.15, sx * 0.74), 0.008, 0.08, C_WOOD.darkened(0.2), 4)
		y += h + 0.15
		sx *= 0.8
	if tier >= 2:
		sphere(Vector3(0, y + 0.12, 0), 0.05, HALL_GOLD, Vector3(1, 1.5, 1), 4, 6)
	box(Vector3(0, 0.5, 0.52), 0.12, 0.08, 0.01, C_GOLD)
	if tier >= 1:
		lanterns(Vector3.ZERO, 0.6, 0.52, 0.56, 2)


## 1 书院：一字长屋带东西两厢围出小院，院中碑亭；中阶加廊；高阶正屋升为两层。
static func _k_library1(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.08, 0.86, HALL_STONE, false)
	var c := Vector3(0, 0.08, -0.5)
	var two := tier >= 2
	box(c, 0.7, 0.38, 0.24, HALL_WALL)
	for i in 6:
		cyl(c + Vector3(lerpf(-0.68, 0.68, i / 5.0), 0, 0.25), 0.025, 0.38, HALL_COL, 6)
	for i in 5:
		box(c + Vector3(lerpf(-0.56, 0.56, i / 4.0), 0.06, 0.245), 0.1, 0.26, 0.008, C_LATTICE)
	if two:
		box(c + Vector3(0, 0.38, 0), 0.72, 0.03, 0.26, C_WOOD)
		box(c + Vector3(0, 0.41, -0.02), 0.62, 0.28, 0.2, C_WOOD_L)
		roof(c + Vector3(0, 0.69, -0.02), 0.78, 0.34, 0.22, 1.0, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)
	else:
		roof(c + Vector3(0, 0.38, 0), 0.84, 0.38, 0.24, 1.1, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)
	for sx in [-1.0, 1.0]:
		var w := Vector3(sx * 0.66, 0.08, 0.2)
		box(w, 0.16, 0.3, 0.34, HALL_WALL)
		box(w + Vector3(-sx * 0.161, 0.05, 0), 0.005, 0.2, 0.24, C_LATTICE)
		roof(w + Vector3(0, 0.3, 0), 0.2, 0.38, 0.13, 0.3, HALL_TILE, 0.08, Color(0.14, 0.26, 0.27), 3, 4)
	var t := Vector3(0, 0.08, 0.42)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		cyl(t + Vector3(cos(a) * 0.13, 0, sin(a) * 0.13), 0.016, 0.3, HALL_COL, 5)
	box(t, 0.04, 0.22, 0.012, HALL_STONE_D)
	roof(t + Vector3(0, 0.3, 0), 0.16, 0.16, 0.1, 0.0, HALL_TILE, 0.08, Color(0.14, 0.26, 0.27), 3, 4)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.3, 0.38, -0.2), 0.12, 0.02, 0.06, HALL_TILE)
			cyl(Vector3(sx * 0.3, 0.08, -0.16), 0.014, 0.3, HALL_COL, 5)
		lanterns(c, 0.7, 0.26, 0.34, 2)


## 2 八角经塔：八角三层塔，底层回廊；中阶四层；高阶五层加塔刹。
static func _k_library2(tier: int) -> void:
	platform(Vector3.ZERO, 0.78, 0.12, 0.78, HALL_STONE, true)
	cyl(Vector3(0, 0.12, 0), 0.66, 0.05, HALL_STONE_D, 8)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		cyl(Vector3(cos(a) * 0.6, 0.17, sin(a) * 0.6), 0.024, 0.3, HALL_COL, 5)
	cyl(Vector3(0, 0.47, 0), 0.72, 0.12, HALL_TILE, 8, 0.5)
	var y := 0.17
	var r := 0.44
	var floors := 3 + tier
	for f in floors:
		var h := 0.36 - f * 0.03
		cyl(Vector3(0, y, 0), r, h, HALL_WALL if f == 0 else C_WOOD_L, 8)
		for i in 4:
			var a := TAU * i / 4.0 + PI / 8.0
			box(Vector3(cos(a) * r * 0.93, y + h * 0.2, sin(a) * r * 0.93), 0.06, h * 0.55, 0.06, C_LATTICE)
		cyl(Vector3(0, y + h, 0), r + 0.14, 0.03, Color(0.14, 0.26, 0.27), 8)
		cyl(Vector3(0, y + h + 0.03, 0), r + 0.14, 0.1, HALL_TILE, 8, r * 0.8)
		y += h + 0.13
		r *= 0.84
	cyl(Vector3(0, y - 0.1, 0), r * 0.8, 0.18, HALL_TILE, 8, 0.02)
	if tier >= 2:
		cyl(Vector3(0, y + 0.08, 0), 0.015, 0.3, HALL_GOLD, 5)
		for k in 3:
			cyl(Vector3(0, y + 0.12 + k * 0.07, 0), 0.05 - k * 0.01, 0.015, HALL_GOLD, 8)


## 重制 M2 演武场 0 木桩场：木地台 + 梅花桩 + 兵器架 + 矮栏；中阶加箭靶；高阶加观武亭。
static func _k_train0(tier: int) -> void:
	box(Vector3.ZERO, 0.9, 0.08, 0.9, C_WOOD)
	box(Vector3(0, 0.08, 0), 0.84, 0.005, 0.84, C_WOOD_L)
	for i in 8:
		box(Vector3(lerpf(-0.74, 0.74, i / 7.0), 0.085, 0), 0.004, 0.002, 0.84, C_WOOD.darkened(0.1))
	for i in 5:
		var a := TAU * i / 5.0
		var p := Vector3(-0.45 + cos(a) * 0.18, 0.08, -0.4 + sin(a) * 0.18)
		cyl(p, 0.035, 0.2 + 0.06 * (i % 3), C_WOOD.darkened(0.15), 6)
	var r := Vector3(0.55, 0.08, -0.6)
	box(r, 0.22, 0.03, 0.04, C_WOOD)
	box(r + Vector3(0, 0.42, 0), 0.24, 0.03, 0.04, C_WOOD)
	for sx in [-1.0, 1.0]:
		box(r + Vector3(sx * 0.22, 0, 0), 0.02, 0.48, 0.03, C_WOOD)
	for k in 5:
		box(r + Vector3(-0.16 + k * 0.08, 0.03, 0.03), 0.006, 0.46, 0.006, Color(0.72, 0.73, 0.76))
	for i in 9:
		var x := lerpf(-0.88, 0.88, i / 8.0)
		for v in [Vector3(x, 0.08, -0.88), Vector3(-0.88, 0.08, x), Vector3(0.88, 0.08, x)]:
			cyl(v, 0.016, 0.18, C_WOOD, 4)
	box(Vector3(0, 0.23, -0.88), 0.88, 0.015, 0.015, C_WOOD)
	box(Vector3(-0.88, 0.23, 0), 0.015, 0.015, 0.88, C_WOOD)
	box(Vector3(0.88, 0.23, 0), 0.015, 0.015, 0.88, C_WOOD)
	if tier >= 1:
		var t := Vector3(-0.7, 0.08, 0.55)
		cyl(t, 0.014, 0.3, C_WOOD, 4)
		hoop(t + Vector3(0, 0.42, 0), 0.12, 0.012, Basis(), Color(0.9, 0.85, 0.7), 14)
		hoop(t + Vector3(0, 0.42, 0), 0.06, 0.012, Basis(), C_RED, 10)
		flag(Vector3(0.84, 0.08, 0.02), 0.8)
	if tier >= 2:
		var g := Vector3(0.55, 0.08, 0.55)
		for i in 4:
			var a := TAU * i / 4.0 + PI / 4.0
			cyl(g + Vector3(cos(a) * 0.16, 0, sin(a) * 0.16), 0.016, 0.36, HALL_COL, 5)
		roof(g + Vector3(0, 0.36, 0), 0.22, 0.22, 0.14, 0.0, HALL_TILE, 0.1, Color(0.14, 0.26, 0.27), 3, 4)


## 1 石台演武：方石台四面踏步 + 台边兵器架与战鼓 + 四角旗杆；中阶加石狮门柱；高阶加台后照壁。
static func _k_train1(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.04, 0.88, HALL_STONE_D, false)
	platform(Vector3(0, 0.04, 0), 0.7, 0.08, 0.7, HALL_STONE, true)
	ring(Vector3(0, 0.125, 0), 0.4, 0.012, HALL_STONE_D, 28, false, 0.003)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		var p := Vector3(cos(a) * 0.95, 0.04, sin(a) * 0.95) * Vector3(0.86, 1, 0.86)
		cyl(p, 0.018, 0.9, C_WOOD, 5)
		box(p + Vector3(0.05, 0.62, 0), 0.05, 0.22, 0.004, C_FLAG if i % 2 == 0 else Color(0.85, 0.7, 0.3))
	var d := Vector3(-0.78, 0.04, 0.0)
	for sz in [-1.0, 1.0]:
		cyl(d + Vector3(0, 0, sz * 0.08), 0.012, 0.22, C_WOOD, 4)
	cyl(d + Vector3(0, 0.22, 0), 0.1, 0.12, C_RED_D, 10)
	cyl(d + Vector3(0, 0.34, 0), 0.1, 0.004, Color(0.85, 0.78, 0.6), 10)
	var r := Vector3(0.78, 0.04, 0.0)
	box(r, 0.04, 0.03, 0.22, C_WOOD)
	box(r + Vector3(0, 0.46, 0), 0.04, 0.03, 0.24, C_WOOD)
	for k in 5:
		cyl(r + Vector3(0, 0.03, -0.16 + k * 0.08), 0.006, 0.55, Color(0.4, 0.3, 0.2), 4)
		box(r + Vector3(0, 0.56, -0.16 + k * 0.08), 0.004, 0.06, 0.02, Color(0.72, 0.73, 0.76))
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.22, 0.04, 0.82), 0.05, 0.36, 0.05, HALL_STONE)
			box(Vector3(sx * 0.22, 0.4, 0.82), 0.07, 0.04, 0.07, HALL_STONE_D)
	if tier >= 2:
		box(Vector3(0, 0.04, -0.82), 0.5, 0.5, 0.05, Color(0.62, 0.22, 0.16))
		box(Vector3(0, 0.04, -0.82), 0.52, 0.06, 0.06, HALL_STONE_D)
		roof(Vector3(0, 0.54, -0.82), 0.58, 0.1, 0.08, 1.0, HALL_TILE, 0.04, Color(0.14, 0.26, 0.27), 3, 4)


## 2 射圃：长条草地靶道，一端三座草靶、一端射亭；中阶加箭囊架和栏；高阶射亭变两层观楼。
static func _k_train2(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.04, 0.9, HALL_STONE_D, false)
	box(Vector3(0, 0.04, 0.05), 0.5, 0.006, 0.8, Color(0.4, 0.5, 0.3))
	for i in 3:
		var t := Vector3(-0.3 + i * 0.3, 0.04, -0.68)
		box(t + Vector3(0, 0, -0.04), 0.1, 0.14, 0.05, Color(0.66, 0.56, 0.32))
		cyl(t + Vector3(0, 0.12, 0), 0.016, 0.14, C_WOOD, 4)
		hoop(t + Vector3(0, 0.34, 0), 0.11, 0.014, Basis(), Color(0.9, 0.85, 0.7), 14)
		hoop(t + Vector3(0, 0.34, 0), 0.05, 0.014, Basis(), C_RED, 10)
	var g := Vector3(0, 0.04, 0.66)
	box(g, 0.5, 0.06, 0.2, HALL_STONE)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(g + Vector3(sx * 0.44, 0.06, sz * 0.15), 0.022, 0.36, HALL_COL, 5)
	var two := tier >= 2
	if two:
		box(g + Vector3(0, 0.42, 0), 0.46, 0.03, 0.18, C_WOOD)
		box(g + Vector3(0, 0.45, 0), 0.36, 0.22, 0.13, C_WOOD_L)
		roof(g + Vector3(0, 0.67, 0), 0.54, 0.26, 0.18, 0.8, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)
	else:
		roof(g + Vector3(0, 0.42, 0), 0.5, 0.24, 0.15, 0.8, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)
	if tier >= 1:
		for i in 7:
			var z := lerpf(-0.7, 0.42, i / 6.0)
			for sx in [-0.56, 0.56]:
				cyl(Vector3(sx, 0.04, z), 0.012, 0.16, C_WOOD, 4)
		box(Vector3(-0.56, 0.18, -0.14), 0.01, 0.01, 0.56, C_WOOD)
		box(Vector3(0.56, 0.18, -0.14), 0.01, 0.01, 0.56, C_WOOD)
		var q := Vector3(0.75, 0.04, 0.3)
		box(q, 0.05, 0.3, 0.12, C_WOOD)
		for k in 3:
			cyl(q + Vector3(0.0, 0.3, -0.06 + k * 0.06), 0.022, 0.1, Color(0.45, 0.3, 0.18), 6)


## ===== 重制 M2 其余十类：每类三款（<kind>0..2，按编号轮换），每款三档 =====
const HF := Color(0.14, 0.26, 0.27)
const RED_WALL := Color(0.58, 0.2, 0.15)
const DARK_WALL := Color(0.3, 0.29, 0.28)


## 共用：一进殿身（墙 + 前檐柱 + 槅扇 + 屋顶），返回屋脊高度。L<0 取歇山默认，L=0 攒尖。
static func _hb(c: Vector3, sx: float, sz: float, h: float, wall := HALL_WALL, L := -1.0, tile := HALL_TILE, cols := 4, rh := 0.24) -> float:
	box(c, sx, h, sz, wall)
	box(c, sx + 0.01, 0.06, sz + 0.01, HALL_STONE_D)
	for i in cols:
		cyl(c + Vector3(lerpf(-sx, sx, i / float(cols - 1)), 0, sz + 0.012), 0.026, h, HALL_COL, 6)
	box(c + Vector3(0, 0.05, sz + 0.006), sx * 0.62, h * 0.74, 0.008, C_LATTICE)
	var ll := sx * 0.9 if L < 0.0 else L
	roof(c + Vector3(0, h, 0), sx + 0.16, sz + 0.15, rh, ll, tile, 0.14, HF, 4, 5)
	return c.y + h + rh


## 共用：碑（底座 + 碑身 + 碑首）
static func _stele(c: Vector3, k := 1.0) -> void:
	box(c, 0.06 * k, 0.04 * k, 0.04 * k, HALL_STONE_D)
	box(c + Vector3(0, 0.04 * k, 0), 0.045 * k, 0.24 * k, 0.014 * k, HALL_STONE)
	box(c + Vector3(0, 0.28 * k, 0), 0.05 * k, 0.04 * k, 0.018 * k, HALL_STONE_D)


## 共用：四柱方亭（攒尖）
static func _pav(c: Vector3, r: float, h: float, tile := HALL_TILE) -> void:
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		cyl(c + Vector3(cos(a) * r, 0, sin(a) * r), 0.018, h, HALL_COL, 5)
	roof(c + Vector3(0, h, 0), r + 0.08, r + 0.08, r * 0.7, 0.0, tile, 0.1, HF, 3, 4)


## 共用：灵晶簇
static func _crystals(c: Vector3, k: float, n := 5) -> void:
	for i in n:
		var a := TAU * i / float(n) + 0.4
		var p := c + Vector3(cos(a) * 0.06 * k, 0, sin(a) * 0.06 * k) * float(i % 2)
		cyl(p, 0.035 * k, (0.16 + 0.06 * (i % 3)) * k, C_QI, 5, 0.0, true)


# ---------- 钟楼 ----------
## 0 钟楼：石台基 + 拱门洞 + 上层木楼挂钟；中阶加平座栏；高阶重檐。
static func _k_bell0(tier: int) -> void:
	platform(Vector3.ZERO, 0.7, 0.06, 0.7, HALL_STONE, false)
	box(Vector3(0, 0.06, 0), 0.5, 0.5, 0.5, HALL_STONE)
	box(Vector3(0, 0.06, 0.502), 0.12, 0.28, 0.01, Color(0.12, 0.1, 0.08))
	box(Vector3(0, 0.56, 0), 0.54, 0.04, 0.54, HALL_STONE_D)
	var u := Vector3(0, 0.6, 0)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(u + Vector3(sx * 0.36, 0, sz * 0.36), 0.026, 0.4, HALL_COL, 6)
	cyl(u + Vector3(0, 0.12, 0), 0.12, 0.22, C_BRONZE, 10, 0.08)
	box(u + Vector3(0, 0.34, 0), 0.36, 0.02, 0.02, C_WOOD)
	roof(u + Vector3(0, 0.4, 0), 0.52, 0.52, 0.26, 0.0 if tier < 2 else 0.3, HALL_TILE, 0.16, HF, 4, 5)
	if tier >= 1:
		for i in 9:
			var x := lerpf(-0.42, 0.42, i / 8.0)
			cyl(u + Vector3(x, 0, 0.42), 0.008, 0.08, C_WOOD, 4)
			cyl(u + Vector3(x, 0, -0.42), 0.008, 0.08, C_WOOD, 4)
		lanterns(u, 0.36, 0.36, 0.3, 2)
	if tier >= 2:
		box(u + Vector3(0, 0.66, 0), 0.24, 0.16, 0.24, C_WOOD_L)
		roof(u + Vector3(0, 0.82, 0), 0.36, 0.36, 0.2, 0.0, HALL_TILE, 0.14, HF, 3, 4)


## 1 鼓楼：两层楼阁，二层敞开架大鼓；中阶加台阶两侧石灯；高阶三层。
static func _k_bell1(tier: int) -> void:
	platform(Vector3.ZERO, 0.74, 0.1, 0.74, HALL_STONE, true)
	var y := _hb(Vector3(0, 0.1, 0), 0.5, 0.46, 0.4, RED_WALL, 0.4)
	var u := Vector3(0, 0.62, 0)
	box(u, 0.42, 0.03, 0.4, C_WOOD)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(u + Vector3(sx * 0.34, 0, sz * 0.32), 0.022, 0.36, HALL_COL, 5)
	cyl(u + Vector3(0, 0.08, 0), 0.04, 0.2, C_WOOD, 6)
	var drum := Basis(Vector3.RIGHT, PI / 2.0)
	set_xf(Transform3D(drum, u + Vector3(0, 0.22, -0.08)))
	cyl(Vector3.ZERO, 0.14, 0.16, RED_WALL.darkened(0.2), 12)
	cyl(Vector3(0, 0.16, 0), 0.14, 0.004, Color(0.86, 0.8, 0.64), 12)
	set_xf(Transform3D.IDENTITY)
	roof(u + Vector3(0, 0.36, 0), 0.5, 0.48, 0.24, 0.3, HALL_TILE, 0.16, HF, 4, 5)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.62, 0.1, 0.62), 0.05, 0.22, 0.05, HALL_STONE)
			box(Vector3(sx * 0.62, 0.32, 0.62), 0.04, 0.06, 0.04, C_FIRE, true)
	if tier >= 2:
		box(u + Vector3(0, 0.6, 0), 0.24, 0.2, 0.24, C_WOOD_L)
		roof(u + Vector3(0, 0.8, 0), 0.36, 0.36, 0.2, 0.0, HALL_TILE, 0.14, HF, 3, 4)


## 2 钟亭：六角重檐亭立于高台，亭中挂大钟；中阶台加栏；高阶亭顶加宝珠。
static func _k_bell2(tier: int) -> void:
	platform(Vector3.ZERO, 0.66, 0.24, 0.66, HALL_STONE, true)
	var c := Vector3(0, 0.24, 0)
	for i in 6:
		var a := TAU * i / 6.0
		cyl(c + Vector3(cos(a) * 0.4, 0, sin(a) * 0.4), 0.025, 0.5, HALL_COL, 6)
	cyl(c + Vector3(0, 0.14, 0), 0.15, 0.28, C_BRONZE, 12, 0.1)
	cyl(c + Vector3(0, 0.14, 0), 0.16, 0.02, C_BRONZE.darkened(0.2), 12)
	cyl(c + Vector3(0, 0.5, 0), 0.5, 0.04, C_WOOD, 6)
	cyl(c + Vector3(0, 0.54, 0), 0.58, 0.22, HALL_TILE, 6, 0.18)
	cyl(c + Vector3(0, 0.72, 0), 0.22, 0.1, C_WOOD, 6)
	cyl(c + Vector3(0, 0.82, 0), 0.32, 0.2, HALL_TILE, 6, 0.03)
	if tier >= 1:
		for i in 12:
			var a := TAU * i / 12.0
			cyl(Vector3(cos(a) * 0.62, 0.24, sin(a) * 0.62), 0.012, 0.1, HALL_STONE_D, 4)
		lanterns(c, 0.4, 0.0, 0.42, 2)
	if tier >= 2:
		sphere(c + Vector3(0, 1.06, 0), 0.05, HALL_GOLD, Vector3(1, 1.4, 1), 4, 6)


# ---------- 灵官殿 ----------
## 0 红墙殿 + 前出抱厦；中阶两侧配廊；高阶重檐。
static func _k_lingguan0(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.12, 0.84, HALL_STONE, true)
	var c := Vector3(0, 0.12, -0.15)
	box(c, 0.66, 0.46, 0.4, RED_WALL)
	for i in 6:
		cyl(c + Vector3(lerpf(-0.64, 0.64, i / 5.0), 0, 0.41), 0.028, 0.46, HALL_COL, 6)
	roof(c + Vector3(0, 0.46, 0), 0.82, 0.56, 0.3, 0.6, HALL_TILE, 0.18, HF, 5, 6)
	var p := Vector3(0, 0.12, 0.42)
	for sx in [-1.0, 1.0]:
		cyl(p + Vector3(sx * 0.24, 0, 0.12), 0.028, 0.38, HALL_COL, 6)
	box(p + Vector3(0, 0.02, 0), 0.14, 0.3, 0.01, C_LATTICE)
	roof(p + Vector3(0, 0.38, 0.02), 0.34, 0.18, 0.14, 0.34, HALL_TILE, 0.14, HF, 3, 4)
	box(p + Vector3(0, 0.3, 0.13), 0.1, 0.05, 0.01, C_GOLD)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.8, 0.12, 0.25), 0.08, 0.26, 0.3, HALL_WALL)
			roof(Vector3(sx * 0.8, 0.38, 0.25), 0.12, 0.36, 0.1, 0.3, HALL_TILE, 0.06, HF, 3, 4)
	if tier >= 2:
		box(c + Vector3(0, 0.62, 0), 0.5, 0.18, 0.28, RED_WALL)
		roof(c + Vector3(0, 0.8, 0), 0.64, 0.42, 0.24, 0.5, HALL_TILE, 0.16, HF, 4, 5)


## 1 高台殿：三层须弥台上的歇山殿，正面长阶；中阶台角石灯；高阶殿后加阁。
static func _k_lingguan1(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.08, 0.88, HALL_STONE_D, false)
	platform(Vector3(0, 0.08, -0.1), 0.74, 0.1, 0.66, HALL_STONE, false)
	platform(Vector3(0, 0.18, -0.15), 0.6, 0.1, 0.52, HALL_STONE, false)
	box(Vector3(0, 0.0, 0.66), 0.16, 0.14, 0.18, HALL_STONE)
	_hb(Vector3(0, 0.28, -0.2), 0.5, 0.34, 0.44, RED_WALL, 0.5, HALL_TILE, 5, 0.3)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				box(Vector3(sx * 0.7, 0.18, -0.1 + sz * 0.6), 0.04, 0.16, 0.04, HALL_STONE)
				box(Vector3(sx * 0.7, 0.34, -0.1 + sz * 0.6), 0.03, 0.04, 0.03, C_FIRE, true)
	if tier >= 2:
		_hb(Vector3(0, 0.28, -0.68), 0.36, 0.12, 0.6, C_WOOD_L, 0.3, HALL_TILE, 4, 0.2)


## 2 殿院：正殿 + 两侧配殿成品字形，前立香炉；中阶加院墙；高阶正殿加抱厦。
static func _k_lingguan2(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.06, 0.88, HALL_STONE, false)
	_hb(Vector3(0, 0.06, -0.48), 0.56, 0.28, 0.44, RED_WALL, 0.5, HALL_TILE, 5, 0.28)
	for sx in [-1.0, 1.0]:
		_hb(Vector3(sx * 0.66, 0.06, 0.2), 0.18, 0.26, 0.32, HALL_WALL, 0.14, HALL_TILE, 2, 0.16)
	cyl(Vector3(0, 0.06, 0.3), 0.08, 0.1, C_BRONZE, 8, 0.1)
	cyl(Vector3(0, 0.16, 0.3), 0.1, 0.03, C_BRONZE.darkened(0.2), 8)
	if tier >= 1:
		box(Vector3(0, 0.06, 0.86), 0.9, 0.2, 0.03, RED_WALL)
		box(Vector3(0, 0.26, 0.86), 0.92, 0.03, 0.05, HALL_TILE)
		box(Vector3(0, 0.06, 0.88), 0.16, 0.18, 0.01, C_WOOD.darkened(0.2))
	if tier >= 2:
		for sx in [-1.0, 1.0]:
			cyl(Vector3(sx * 0.2, 0.06, -0.05), 0.024, 0.34, HALL_COL, 6)
		roof(Vector3(0, 0.4, -0.12), 0.3, 0.14, 0.12, 0.3, HALL_TILE, 0.12, HF, 3, 4)


# ---------- 传功殿 ----------
## 0 讲堂：敞开大堂，堂内蒲团成排，前檐长廊；中阶加两侧书架厢；高阶堂后起二层。
static func _k_chuangong0(tier: int) -> void:
	platform(Vector3.ZERO, 0.86, 0.1, 0.8, HALL_STONE, true)
	var c := Vector3(0, 0.1, -0.1)
	box(c + Vector3(0, 0, -0.38), 0.66, 0.42, 0.04, HALL_WALL)
	for sx in [-1.0, 1.0]:
		box(c + Vector3(sx * 0.64, 0, -0.1), 0.02, 0.42, 0.3, HALL_WALL)
	for i in 6:
		var x := lerpf(-0.64, 0.64, i / 5.0)
		cyl(c + Vector3(x, 0, 0.3), 0.026, 0.42, HALL_COL, 6)
	box(c + Vector3(0, 0, -0.3), 0.14, 0.08, 0.05, C_WOOD)
	for r in 2:
		for i in 4:
			cyl(c + Vector3(lerpf(-0.36, 0.36, i / 3.0), 0, -0.05 + r * 0.18), 0.05, 0.03, Color(0.7, 0.55, 0.3), 8)
	roof(c + Vector3(0, 0.42, -0.04), 0.8, 0.48, 0.28, 0.8, HALL_TILE, 0.16, HF, 4, 5)
	box(c + Vector3(0, 0.36, 0.31), 0.12, 0.05, 0.01, C_GOLD)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.78, 0.1, 0.4), 0.06, 0.3, 0.18, C_WOOD)
			for k in 3:
				box(Vector3(sx * 0.78 - sx * 0.061, 0.14 + k * 0.08, 0.4), 0.002, 0.03, 0.15, Color(0.75, 0.68, 0.5).darkened(0.1 * k))
	if tier >= 2:
		_hb(Vector3(0, 0.62, -0.32), 0.4, 0.14, 0.26, C_WOOD_L, 0.3, HALL_TILE, 4, 0.18)


## 1 讲经台：圆形石台 + 中央讲座 + 弧形石凳，后立大照壁；中阶加华盖；高阶后壁升为亭廊。
static func _k_chuangong1(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.04, 0.88, HALL_STONE_D, false)
	cyl(Vector3(0, 0.04, 0), 0.7, 0.08, HALL_STONE, 24)
	ring(Vector3(0, 0.121, 0), 0.5, 0.01, HALL_GOLD, 32, false, 0.002)
	cyl(Vector3(0, 0.12, -0.25), 0.14, 0.06, HALL_STONE_D, 10)
	cyl(Vector3(0, 0.18, -0.25), 0.07, 0.03, Color(0.7, 0.55, 0.3), 8)
	for i in 7:
		var a := lerpf(-1.0, 1.0, i / 6.0) + PI / 2.0
		box(Vector3(cos(a) * 0.5, 0.12, sin(a) * 0.5 - 0.05), 0.05, 0.04, 0.03, HALL_STONE_D)
	_pav(Vector3(0, 0.12, -0.25), 0.16, 0.42)
	for sx in [-1.0, 1.0]:
		cyl(Vector3(sx * 0.5, 0.12, 0.45), 0.06, 0.1, C_BRONZE, 8, 0.08)
	box(Vector3(0, 0.04, -0.78), 0.56, 0.4, 0.05, RED_WALL)
	roof(Vector3(0, 0.44, -0.78), 0.62, 0.1, 0.08, 1.0, HALL_TILE, 0.04, HF, 3, 4)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			_stele(Vector3(sx * 0.66, 0.04, -0.5), 1.2)
	if tier >= 2:
		for i in 5:
			cyl(Vector3(lerpf(-0.56, 0.56, i / 4.0), 0.04, -0.68), 0.02, 0.36, HALL_COL, 5)
		roof(Vector3(0, 0.44, -0.72), 0.66, 0.14, 0.1, 1.0, HALL_TILE, 0.06, HF, 3, 4)


## 2 双层传功阁：两层楼阁 + 两侧连廊通小亭；中阶加廊灯；高阶顶层出平座。
static func _k_chuangong2(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.1, 0.8, HALL_STONE, true)
	var c := Vector3(0, 0.1, -0.2)
	box(c, 0.44, 0.4, 0.34, HALL_WALL)
	for i in 4:
		cyl(c + Vector3(lerpf(-0.42, 0.42, i / 3.0), 0, 0.35), 0.026, 0.4, HALL_COL, 6)
	box(c + Vector3(0, 0.05, 0.345), 0.28, 0.3, 0.008, C_LATTICE)
	roof(c + Vector3(0, 0.4, 0), 0.56, 0.46, 0.16, 0.5, HALL_TILE, 0.12, HF, 3, 4)
	box(c + Vector3(0, 0.52, 0), 0.34, 0.3, 0.26, C_WOOD_L)
	roof(c + Vector3(0, 0.82, 0), 0.48, 0.4, 0.26, 0.4, HALL_TILE, 0.16, HF, 4, 5)
	for sx in [-1.0, 1.0]:
		for i in 3:
			cyl(Vector3(sx * (0.5 + i * 0.12), 0.1, 0.05), 0.016, 0.28, HALL_COL, 5)
		box(Vector3(sx * 0.62, 0.38, 0.05), 0.16, 0.02, 0.06, HALL_TILE)
		_pav(Vector3(sx * 0.74, 0.1, 0.45), 0.12, 0.3)
	if tier >= 1:
		lanterns(Vector3(0, 0.1, 0.05), 0.62, 0.0, 0.3, 2)
	if tier >= 2:
		box(c + Vector3(0, 0.52, 0), 0.4, 0.02, 0.32, C_WOOD)
		for i in 7:
			cyl(c + Vector3(lerpf(-0.38, 0.38, i / 6.0), 0.54, 0.31), 0.006, 0.07, C_WOOD.darkened(0.2), 4)


# ---------- 功德堂 ----------
## 0 功德堂 + 前院两排功德碑；中阶碑加碑亭；高阶堂加重檐。
static func _k_merit0(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.06, 0.86, HALL_STONE, false)
	_hb(Vector3(0, 0.06, -0.48), 0.56, 0.28, 0.4, HALL_WALL, 0.5, HALL_TILE, 5, 0.26)
	for i in 3:
		for sx in [-1.0, 1.0]:
			_stele(Vector3(sx * 0.42, 0.06, 0.0 + i * 0.26), 1.0)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			_pav(Vector3(sx * 0.7, 0.06, 0.55), 0.1, 0.3)
			_stele(Vector3(sx * 0.7, 0.06, 0.55), 0.8)
	if tier >= 2:
		box(Vector3(0, 0.6, -0.48), 0.42, 0.14, 0.2, HALL_WALL)
		roof(Vector3(0, 0.74, -0.48), 0.56, 0.34, 0.2, 0.4, HALL_TILE, 0.14, HF, 3, 4)


## 1 牌楼小殿：前立三间牌楼，后为小殿；中阶加功德箱与香炉；高阶牌楼加两重楼顶。
static func _k_merit1(tier: int) -> void:
	platform(Vector3.ZERO, 0.86, 0.06, 0.86, HALL_STONE, false)
	_hb(Vector3(0, 0.06, -0.45), 0.5, 0.3, 0.38, RED_WALL, 0.44, HALL_TILE, 4, 0.24)
	var g := Vector3(0, 0.06, 0.62)
	for x in [-0.42, -0.14, 0.14, 0.42]:
		cyl(g + Vector3(x, 0, 0), 0.028, 0.5, HALL_COL, 6)
	box(g + Vector3(0, 0.42, 0), 0.46, 0.05, 0.03, C_WOOD.darkened(0.2))
	box(g + Vector3(0, 0.44, 0.032), 0.1, 0.03, 0.006, C_GOLD)
	roof(g + Vector3(0, 0.5, 0), 0.22, 0.08, 0.1, 0.2, HALL_TILE, 0.08, HF, 3, 4)
	for sx in [-1.0, 1.0]:
		roof(g + Vector3(sx * 0.32, 0.4, 0), 0.14, 0.07, 0.08, 0.1, HALL_TILE, 0.06, HF, 3, 4)
	if tier >= 1:
		box(Vector3(0, 0.06, 0.0), 0.1, 0.08, 0.06, C_WOOD)
		cyl(Vector3(0, 0.06, 0.2), 0.07, 0.1, C_BRONZE, 8, 0.09)
	if tier >= 2:
		roof(g + Vector3(0, 0.62, 0), 0.16, 0.07, 0.08, 0.14, HALL_TILE, 0.06, HF, 3, 4)


## 2 碑林：四面围墙内整齐碑阵，正中大碑亭；中阶围墙加瓦；高阶碑亭重檐。
static func _k_merit2(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.05, 0.88, HALL_STONE_D, false)
	for r in 3:
		for i in 5:
			var x := lerpf(-0.6, 0.6, i / 4.0)
			var z := -0.55 + r * 0.55
			if absf(x) < 0.1 and r == 1:
				continue
			_stele(Vector3(x, 0.05, z), 1.35)
	_pav(Vector3(0, 0.05, 0.0), 0.2, 0.5)
	_stele(Vector3(0, 0.05, 0.0), 1.6)
	box(Vector3(0, 0.05, -0.86), 0.86, 0.18, 0.02, HALL_WALL)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.86, 0.05, 0), 0.02, 0.18, 0.86, HALL_WALL)
	if tier >= 1:
		box(Vector3(0, 0.23, -0.86), 0.88, 0.02, 0.04, HALL_TILE)
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.86, 0.23, 0), 0.04, 0.02, 0.88, HALL_TILE)
	if tier >= 2:
		roof(Vector3(0, 0.62, 0), 0.16, 0.16, 0.12, 0.0, HALL_TILE, 0.08, HF, 3, 4)


# ---------- 执法堂 ----------
## 0 森严大堂：深色墙、高门槛、门前两列戒尺石柱；中阶加院门；高阶加两侧望楼。
static func _k_law0(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.1, 0.84, HALL_STONE_D, true)
	_hb(Vector3(0, 0.1, -0.3), 0.62, 0.36, 0.46, DARK_WALL, 0.56, C_TILE_B, 5, 0.28)
	for i in 3:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.36, 0.1, 0.2 + i * 0.18), 0.03, 0.3, 0.03, HALL_STONE)
	if tier >= 1:
		var g := Vector3(0, 0.1, 0.78)
		for sx in [-1.0, 1.0]:
			box(g + Vector3(sx * 0.2, 0, 0), 0.04, 0.4, 0.04, DARK_WALL)
		box(g + Vector3(0, 0.4, 0), 0.26, 0.05, 0.06, C_TILE_B)
	if tier >= 2:
		for sx in [-1.0, 1.0]:
			var t := Vector3(sx * 0.74, 0.1, 0.55)
			box(t, 0.1, 0.6, 0.1, DARK_WALL)
			_pav(t + Vector3(0, 0.6, 0), 0.08, 0.18, C_TILE_B)


## 1 刑台：广场中央方台立四根铁柱，后为黑瓦堂；中阶台挂铁链；高阶堂前加鼓。
static func _k_law1(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.05, 0.88, HALL_STONE_D, false)
	_hb(Vector3(0, 0.05, -0.6), 0.6, 0.2, 0.4, DARK_WALL, 0.6, C_TILE_B, 5, 0.22)
	platform(Vector3(0, 0.05, 0.25), 0.36, 0.1, 0.36, HALL_STONE, true)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(Vector3(sx * 0.28, 0.15, 0.25 + sz * 0.28), 0.025, 0.5, Color(0.22, 0.22, 0.25), 6)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			for k in 5:
				box(Vector3(sx * 0.28, 0.62 - k * 0.04, 0.25 + lerpf(-0.24, 0.24, k / 4.0)), 0.006, 0.012, 0.02, Color(0.3, 0.3, 0.33))
	if tier >= 2:
		var d := Vector3(0.7, 0.05, 0.3)
		cyl(d, 0.012, 0.24, C_WOOD, 4)
		cyl(d + Vector3(0, 0.24, 0), 0.1, 0.12, RED_WALL.darkened(0.3), 10)


## 2 戒律塔：方形四层黑塔，底层围以回廊；中阶五层；高阶加塔刹。
static func _k_law2(tier: int) -> void:
	platform(Vector3.ZERO, 0.76, 0.1, 0.76, HALL_STONE_D, true)
	for i in 4:
		var x := lerpf(-0.56, 0.56, i / 3.0)
		cyl(Vector3(x, 0.1, 0.56), 0.02, 0.28, HALL_COL, 5)
		cyl(Vector3(x, 0.1, -0.56), 0.02, 0.28, HALL_COL, 5)
	box(Vector3(0, 0.38, 0), 0.62, 0.03, 0.62, C_TILE_B)
	var y := 0.1
	var s := 0.4
	for f in 4 + mini(tier, 1):
		var h := 0.34 - f * 0.03
		box(Vector3(0, y, 0), s, h, s, DARK_WALL if f % 2 == 0 else Color(0.36, 0.34, 0.32))
		box(Vector3(0, y + h * 0.25, s + 0.005), 0.06, h * 0.5, 0.005, C_FIRE, true)
		roof(Vector3(0, y + h, 0), s + 0.12, s + 0.12, 0.1, 0.0 if f < 3 + mini(tier, 1) else 0.0, C_TILE_B, 0.12, HF, 3, 4)
		y += h + 0.1
		s *= 0.84
	if tier >= 2:
		cyl(Vector3(0, y, 0), 0.014, 0.3, HALL_GOLD, 5)


# ---------- 祖师堂 ----------
## 0 祖师堂：庑殿顶正堂（金边）+ 门前大香炉 + 两侧古柏位；中阶加月台；高阶重檐。
static func _k_ancestor0(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.14, 0.82, HALL_STONE, true)
	var c := Vector3(0, 0.14, -0.2)
	box(c, 0.6, 0.46, 0.36, RED_WALL)
	for i in 6:
		cyl(c + Vector3(lerpf(-0.58, 0.58, i / 5.0), 0, 0.37), 0.028, 0.46, HALL_COL, 6)
	box(c + Vector3(0, 0.06, 0.365), 0.36, 0.34, 0.008, C_LATTICE)
	roof(c + Vector3(0, 0.46, 0), 0.78, 0.54, 0.3, 0.6, HALL_TILE, 0.16, HF, 5, 6, true)
	cyl(Vector3(0, 0.14, 0.5), 0.1, 0.14, C_BRONZE, 8, 0.12)
	cyl(Vector3(0, 0.28, 0.5), 0.12, 0.03, C_BRONZE.darkened(0.2), 8)
	for k in 3:
		cyl(Vector3(-0.03 + k * 0.03, 0.31, 0.5), 0.004, 0.08, Color(0.6, 0.3, 0.2), 3)
	if tier >= 1:
		platform(Vector3(0, 0.14, 0.36), 0.5, 0.04, 0.14, HALL_STONE_D, false)
	if tier >= 2:
		box(c + Vector3(0, 0.62, 0), 0.46, 0.16, 0.24, RED_WALL)
		roof(c + Vector3(0, 0.78, 0), 0.62, 0.4, 0.24, 0.46, HALL_TILE, 0.14, HF, 4, 5, true)


## 1 祖师塔院：七级密檐砖塔居中，前设供台；中阶塔前两碑；高阶塔基加围栏和塔刹。
static func _k_ancestor1(tier: int) -> void:
	platform(Vector3.ZERO, 0.8, 0.08, 0.8, HALL_STONE, true)
	cyl(Vector3(0, 0.08, -0.1), 0.42, 0.1, HALL_STONE_D, 8)
	var y := 0.18
	cyl(Vector3(0, y, -0.1), 0.3, 0.32, C_WALL, 8)
	box(Vector3(0, y + 0.04, 0.19), 0.06, 0.16, 0.01, C_WOOD.darkened(0.3))
	y += 0.32
	var r := 0.34
	for f in 7:
		cyl(Vector3(0, y, -0.1), r, 0.03, HALL_TILE, 8)
		cyl(Vector3(0, y + 0.03, -0.1), r * 0.82, 0.07, C_WALL.darkened(0.05), 8)
		y += 0.1
		r *= 0.9
	cyl(Vector3(0, y, -0.1), r, 0.12, HALL_TILE, 8, 0.02)
	box(Vector3(0, 0.08, 0.5), 0.2, 0.12, 0.08, HALL_STONE_D)
	cyl(Vector3(0, 0.2, 0.5), 0.05, 0.06, C_BRONZE, 8)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			_stele(Vector3(sx * 0.5, 0.08, 0.4), 1.0)
	if tier >= 2:
		for i in 16:
			var a := TAU * i / 16.0
			cyl(Vector3(cos(a) * 0.46, 0.18, -0.1 + sin(a) * 0.46), 0.008, 0.08, HALL_STONE, 4)
		cyl(Vector3(0, y + 0.1, -0.1), 0.012, 0.28, HALL_GOLD, 5)


## 2 崖前祠：依石台的深檐祠堂，两侧石阙；中阶加长明灯；高阶祠后加镇山石与松。
static func _k_ancestor2(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.06, 0.86, HALL_STONE_D, false)
	platform(Vector3(0, 0.06, -0.3), 0.66, 0.16, 0.5, HALL_STONE, true)
	_hb(Vector3(0, 0.22, -0.4), 0.48, 0.3, 0.42, RED_WALL, 0.46, HALL_TILE, 5, 0.3)
	for sx in [-1.0, 1.0]:
		var q := Vector3(sx * 0.62, 0.06, 0.5)
		box(q, 0.09, 0.5, 0.09, HALL_STONE)
		roof(q + Vector3(0, 0.5, 0), 0.15, 0.15, 0.08, 0.0, HALL_TILE, 0.06, HF, 3, 4)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.3, 0.22, 0.12), 0.04, 0.2, 0.04, HALL_STONE)
			box(Vector3(sx * 0.3, 0.42, 0.12), 0.035, 0.05, 0.035, C_FIRE, true)
	if tier >= 2:
		rock(Vector3(-0.66, 0.06, -0.7), 0.16, 0.4, 3.0, C_ROCK)
		cyl(Vector3(0.68, 0.06, -0.7), 0.025, 0.5, C_WOOD, 5)
		sphere(Vector3(0.68, 0.6, -0.7), 0.16, Color(0.22, 0.36, 0.26), Vector3(1, 0.6, 1), 4, 7)


# ---------- 灵兽园 ----------
## 0 栏舍：木栅围场 + 草顶兽棚 + 食槽水槽；中阶加料仓；高阶加瞭望台。
static func _k_beast0(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.03, 0.9, Color(0.42, 0.44, 0.3), false)
	for i in 10:
		var t := lerpf(-0.86, 0.86, i / 9.0)
		for v in [Vector3(t, 0.03, 0.86), Vector3(t, 0.03, -0.86), Vector3(-0.86, 0.03, t), Vector3(0.86, 0.03, t)]:
			cyl(v, 0.016, 0.24, C_WOOD, 4)
	for v in [[Vector3(0, 0.2, 0.86), 0.86, 0.01], [Vector3(0, 0.2, -0.86), 0.86, 0.01]]:
		box(v[0], v[1], 0.015, v[2], C_WOOD)
	box(Vector3(-0.86, 0.2, 0), 0.01, 0.015, 0.86, C_WOOD)
	box(Vector3(0.86, 0.2, 0), 0.01, 0.015, 0.86, C_WOOD)
	var s := Vector3(0, 0.03, -0.58)
	for i in 4:
		cyl(s + Vector3(lerpf(-0.5, 0.5, i / 3.0), 0, 0.16), 0.022, 0.32, C_WOOD, 5)
	box(s + Vector3(0, 0, -0.14), 0.52, 0.32, 0.02, C_WOOD_L)
	roof(s + Vector3(0, 0.32, 0), 0.62, 0.26, 0.16, 0.9, Color(0.62, 0.5, 0.3), 0.04, C_WOOD, 3, 4)
	box(Vector3(0.4, 0.03, 0.2), 0.2, 0.06, 0.06, C_WOOD)
	box(Vector3(0.4, 0.09, 0.2), 0.18, 0.004, 0.05, Color(0.55, 0.6, 0.35))
	box(Vector3(-0.4, 0.03, 0.2), 0.16, 0.06, 0.06, HALL_STONE)
	box(Vector3(-0.4, 0.09, 0.2), 0.14, 0.004, 0.05, Color(0.25, 0.38, 0.45))
	if tier >= 1:
		cyl(Vector3(0.68, 0.03, -0.6), 0.12, 0.3, C_WOOD_L, 8)
		cyl(Vector3(0.68, 0.33, -0.6), 0.15, 0.14, Color(0.62, 0.5, 0.3), 8, 0.01)
	if tier >= 2:
		var t2 := Vector3(-0.7, 0.03, 0.66)
		for sx in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				cyl(t2 + Vector3(sx * 0.08, 0, sz * 0.08), 0.014, 0.6, C_WOOD, 4)
		box(t2 + Vector3(0, 0.6, 0), 0.12, 0.02, 0.12, C_WOOD)
		roof(t2 + Vector3(0, 0.7, 0), 0.15, 0.15, 0.1, 0.0, Color(0.62, 0.5, 0.3), 0.04, C_WOOD, 3, 4)


## 1 灵泉石窟：假山石窟 + 洞前一汪灵泉 + 石桥；中阶泉边加灵晶；高阶山顶加小亭。
static func _k_beast1(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.03, 0.88, Color(0.4, 0.44, 0.32), false)
	rock(Vector3(-0.3, 0.03, -0.45), 0.42, 0.62, 1.0, C_ROCK)
	rock(Vector3(0.35, 0.03, -0.55), 0.32, 0.44, 2.0, C_ROCK.darkened(0.1))
	box(Vector3(-0.25, 0.03, -0.05), 0.12, 0.18, 0.01, Color(0.08, 0.07, 0.06))
	cyl(Vector3(0.2, 0.03, 0.35), 0.36, 0.012, Color(0.2, 0.4, 0.42), 16)
	ring(Vector3(0.2, 0.03, 0.35), 0.36, 0.05, HALL_STONE_D, 18, false, 0.03)
	box(Vector3(0.2, 0.07, 0.35), 0.05, 0.02, 0.42, HALL_STONE)
	if tier >= 1:
		_crystals(Vector3(-0.3, 0.03, 0.5), 1.0, 5)
		_crystals(Vector3(0.62, 0.03, 0.1), 0.8, 4)
	if tier >= 2:
		_pav(Vector3(-0.3, 0.62, -0.45), 0.1, 0.24)


## 2 鹤苑：圆形鸟笼架（竹篾穹顶）+ 栖木 + 池塘；中阶加水榭；高阶穹顶加金顶。
static func _k_beast2(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.04, 0.88, HALL_STONE, false)
	var c := Vector3(-0.15, 0.04, -0.15)
	for i in 12:
		var a := TAU * i / 12.0
		cyl(c + Vector3(cos(a) * 0.52, 0, sin(a) * 0.52), 0.012, 0.5, C_WOOD_L, 4)
	ring(c + Vector3(0, 0.5, 0), 0.52, 0.02, C_WOOD, 24, false, 0.02)
	for k in 3:
		var rr := 0.52 * cos((k + 1) * 0.4)
		ring(c + Vector3(0, 0.5 + sin((k + 1) * 0.4) * 0.3, 0), rr, 0.012, C_WOOD_L, 20, false, 0.012)
	for i in 3:
		box(c + Vector3(-0.2 + i * 0.2, 0.2 + i * 0.06, 0), 0.12, 0.012, 0.012, C_WOOD)
	cyl(Vector3(0.55, 0.04, 0.55), 0.26, 0.01, Color(0.2, 0.4, 0.42), 14)
	if tier >= 1:
		_pav(Vector3(0.6, 0.04, 0.6), 0.12, 0.28)
	if tier >= 2:
		sphere(c + Vector3(0, 0.82, 0), 0.06, HALL_GOLD, Vector3(1, 1.3, 1), 4, 6)


# ---------- 洞府 ----------
## 0 石洞府：山石堆叠，正面凿门，门前石阶与石灯；中阶门楣加瓦檐；高阶山顶加松。
static func _k_cave0(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.03, 0.88, HALL_STONE_D, false)
	rock(Vector3(0, 0.03, -0.25), 0.66, 0.8, 4.0, C_ROCK)
	rock(Vector3(-0.55, 0.03, -0.55), 0.3, 0.46, 5.0, C_ROCK.darkened(0.08))
	box(Vector3(0, 0.03, 0.3), 0.14, 0.28, 0.02, Color(0.08, 0.07, 0.06))
	box(Vector3(0, 0.03, 0.31), 0.18, 0.04, 0.03, HALL_STONE)
	for k in 3:
		box(Vector3(0, 0.03, 0.42 + k * 0.08), 0.2, 0.04 - k * 0.012, 0.04, HALL_STONE)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.34, 0.03, 0.5), 0.035, 0.18, 0.035, HALL_STONE)
		box(Vector3(sx * 0.34, 0.21, 0.5), 0.03, 0.04, 0.03, C_FIRE, true)
	if tier >= 1:
		roof(Vector3(0, 0.33, 0.32), 0.24, 0.08, 0.07, 0.2, HALL_TILE, 0.06, HF, 3, 4)
		box(Vector3(0, 0.3, 0.33), 0.08, 0.03, 0.006, C_GOLD)
	if tier >= 2:
		cyl(Vector3(0.25, 0.7, -0.3), 0.02, 0.3, C_WOOD, 5)
		sphere(Vector3(0.25, 1.0, -0.3), 0.14, Color(0.22, 0.36, 0.26), Vector3(1.3, 0.5, 1), 4, 7)


## 1 崖壁洞府：直立石崖凿出廊柱门面；中阶崖下加清池；高阶崖上加小阁。
static func _k_cave1(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.04, 0.88, HALL_STONE_D, false)
	box(Vector3(0, 0.04, -0.55), 0.8, 0.9, 0.3, C_ROCK)
	rock(Vector3(-0.6, 0.04, -0.6), 0.32, 1.05, 6.0, C_ROCK.darkened(0.06))
	rock(Vector3(0.6, 0.04, -0.62), 0.3, 0.98, 7.0, C_ROCK.darkened(0.12))
	box(Vector3(0, 0.04, -0.25), 0.36, 0.46, 0.01, Color(0.36, 0.34, 0.32))
	for i in 4:
		cyl(Vector3(lerpf(-0.3, 0.3, i / 3.0), 0.04, -0.22), 0.026, 0.42, HALL_STONE, 6)
	box(Vector3(0, 0.46, -0.22), 0.36, 0.05, 0.04, HALL_STONE)
	box(Vector3(0, 0.04, -0.245), 0.1, 0.3, 0.008, Color(0.08, 0.07, 0.06))
	if tier >= 1:
		cyl(Vector3(0.45, 0.04, 0.4), 0.24, 0.01, Color(0.2, 0.4, 0.42), 14)
		ring(Vector3(0.45, 0.04, 0.4), 0.24, 0.03, HALL_STONE, 16, false, 0.02)
	if tier >= 2:
		_hb(Vector3(0, 0.94, -0.55), 0.24, 0.16, 0.2, C_WOOD_L, 0.2, HALL_TILE, 3, 0.14)


## 2 石上庐：巨石台上筑小庐，石阶盘上；中阶加竹丛；高阶巨石边挂瀑。
static func _k_cave2(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.03, 0.88, HALL_STONE_D, false)
	rock(Vector3(0, 0.03, -0.15), 0.62, 0.42, 8.0, C_ROCK)
	box(Vector3(0, 0.36, -0.18), 0.46, 0.06, 0.38, HALL_STONE)
	_hb(Vector3(0, 0.42, -0.24), 0.32, 0.22, 0.28, HALL_WALL, 0.28, HALL_TILE, 4, 0.18)
	for k in 5:
		box(Vector3(0.5 - k * 0.04, 0.03 + k * 0.07, 0.42 - k * 0.1), 0.1, 0.06, 0.05, HALL_STONE)
	if tier >= 1:
		for i in 6:
			cyl(Vector3(-0.66 + (i % 3) * 0.05, 0.03, 0.5 + (i / 3) * 0.06), 0.01, 0.4 + 0.08 * (i % 2), Color(0.4, 0.55, 0.3), 4)
	if tier >= 2:
		box(Vector3(-0.55, 0.06, -0.4), 0.06, 0.34, 0.004, Color(0.7, 0.85, 0.9), true)
		cyl(Vector3(-0.55, 0.03, -0.28), 0.12, 0.01, Color(0.2, 0.4, 0.42), 10)


# ---------- 灵石矿 ----------
## 0 矿洞口：山石中木框矿门 + 铁轨矿车 + 灵晶露头；中阶加卷扬架；高阶加工棚。
static func _k_mine0(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.03, 0.88, HALL_STONE_D, false)
	rock(Vector3(0, 0.03, -0.42), 0.6, 0.66, 9.0, C_ROCK)
	box(Vector3(0, 0.03, -0.02), 0.16, 0.3, 0.02, Color(0.07, 0.06, 0.05))
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.17, 0.03, 0.0), 0.025, 0.32, 0.025, C_WOOD)
	box(Vector3(0, 0.33, 0.0), 0.21, 0.03, 0.03, C_WOOD)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.07, 0.035, 0.4), 0.006, 0.006, 0.42, Color(0.3, 0.3, 0.32))
	for k in 6:
		box(Vector3(0, 0.03, 0.05 + k * 0.14), 0.1, 0.006, 0.014, C_WOOD)
	box(Vector3(0, 0.05, 0.55), 0.08, 0.07, 0.1, C_WOOD.darkened(0.1))
	_crystals(Vector3(0, 0.11, 0.55), 0.5, 4)
	_crystals(Vector3(-0.5, 0.03, 0.1), 1.0, 5)
	_crystals(Vector3(0.55, 0.03, -0.05), 0.8, 4)
	if tier >= 1:
		var f := Vector3(0.55, 0.03, 0.5)
		for sx in [-1.0, 1.0]:
			box(f + Vector3(sx * 0.1, 0, 0), 0.015, 0.4, 0.015, C_WOOD)
		box(f + Vector3(0, 0.4, 0), 0.12, 0.02, 0.02, C_WOOD)
		cyl(f + Vector3(0, 0.3, 0), 0.004, 0.1, Color(0.6, 0.55, 0.4), 3)
	if tier >= 2:
		var s := Vector3(-0.55, 0.03, 0.6)
		for sx in [-1.0, 1.0]:
			cyl(s + Vector3(sx * 0.2, 0, 0.1), 0.016, 0.3, C_WOOD, 4)
		box(s + Vector3(0, 0, -0.1), 0.2, 0.3, 0.02, C_WOOD_L)
		roof(s + Vector3(0, 0.3, 0), 0.26, 0.16, 0.1, 0.3, C_TILE_B, 0.04, C_WOOD, 3, 4)


## 1 露天矿坑：四周堆土石埂、两级台阶状坑壁、坑底灵晶 + 木吊杆；中阶加栈道；高阶加第二吊杆和灯。
static func _k_mine1(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.03, 0.9, HALL_STONE_D, false)
	cyl(Vector3(0, 0.03, 0), 0.34, 0.004, Color(0.24, 0.22, 0.2), 16)
	for k in 2:
		var o := 0.86 - k * 0.2
		var w := 0.12
		var h := 0.26 - k * 0.12
		var col := C_ROCK.darkened(0.06 * k)
		box(Vector3(0, 0.03, -o + w), o, h, w, col)
		box(Vector3(0, 0.03, o - w), o, h, w, col)
		box(Vector3(-o + w, 0.03, 0), w, h, o - 2.0 * w, col)
		box(Vector3(o - w, 0.03, 0), w, h, o - 2.0 * w, col)
	_crystals(Vector3(0, 0.03, 0), 1.4, 6)
	_crystals(Vector3(-0.3, 0.03, 0.25), 0.8, 4)
	var d := Vector3(0.66, 0.29, -0.66)
	cyl(d, 0.025, 0.6, C_WOOD, 5)
	set_xf(Transform3D(Basis(Vector3.FORWARD, 0.9).rotated(Vector3.UP, 0.8), d + Vector3(0, 0.5, 0)))
	box(Vector3.ZERO, 0.012, 0.7, 0.012, C_WOOD)
	set_xf(Transform3D.IDENTITY)
	box(Vector3(-0.66, 0.29, 0.66), 0.1, 0.06, 0.08, C_WOOD)
	if tier >= 1:
		for k in 5:
			box(Vector3(-0.3 + k * 0.08, 0.06 + k * 0.045, 0.62 - k * 0.0), 0.05, 0.012, 0.04, C_WOOD_L)
	if tier >= 2:
		cyl(Vector3(-0.66, 0.29, -0.66), 0.025, 0.5, C_WOOD, 5)
		box(Vector3(-0.66, 0.79, -0.66), 0.03, 0.04, 0.03, C_FIRE, true)
		box(Vector3(0.66, 0.29, 0.66), 0.03, 0.25, 0.03, HALL_STONE)
		box(Vector3(0.66, 0.54, 0.66), 0.03, 0.04, 0.03, C_FIRE, true)


## 2 晶脉工棚：巨大灵晶露头旁的瓦顶工棚 + 碎晶堆 + 筛台；中阶加货架；高阶晶脉更高并加灵光。
static func _k_mine2(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.05, 0.86, HALL_STONE, false)
	rock(Vector3(-0.4, 0.05, -0.4), 0.42, 0.5, 11.0, C_ROCK)
	_crystals(Vector3(-0.4, 0.4, -0.4), 1.6 + 0.4 * tier, 6)
	var s := Vector3(0.38, 0.05, -0.1)
	for sx in [-1.0, 1.0]:
		for sz in [-1.0, 1.0]:
			cyl(s + Vector3(sx * 0.3, 0, sz * 0.24), 0.022, 0.36, C_WOOD, 5)
	roof(s + Vector3(0, 0.36, 0), 0.4, 0.34, 0.16, 0.5, C_TILE_B, 0.06, C_WOOD, 3, 4)
	box(s + Vector3(0, 0.05, 0), 0.2, 0.12, 0.1, C_WOOD_L)
	for i in 5:
		box(Vector3(-0.2 + i * 0.1, 0.05, 0.55), 0.04, 0.03 + 0.01 * (i % 3), 0.04, C_QI.darkened(0.3), true)
	if tier >= 1:
		var r := Vector3(0.66, 0.05, 0.5)
		box(r, 0.03, 0.34, 0.16, C_WOOD)
		for k in 3:
			box(r + Vector3(-0.03, 0.06 + k * 0.1, 0), 0.004, 0.02, 0.12, C_QI.darkened(0.2), true)
	if tier >= 2:
		ring(Vector3(-0.4, 0.06, -0.4), 0.48, 0.02, C_QI, 24, true, 0.004)


# ---------- 山门 ----------
## 0 三间石牌坊：四柱三间三楼；中阶柱前石狮基座；高阶五楼加夹杆石。
static func _k_shanmen0(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.04, 0.3, HALL_STONE, false)
	for x in [-0.72, -0.26, 0.26, 0.72]:
		box(Vector3(x, 0.04, 0), 0.04, 0.8 if absf(x) < 0.5 else 0.62, 0.04, HALL_STONE)
		if tier >= 2:
			box(Vector3(x, 0.04, 0), 0.07, 0.16, 0.08, HALL_STONE_D)
	box(Vector3(0, 0.68, 0), 0.3, 0.1, 0.035, HALL_STONE_D)
	box(Vector3(0, 0.7, 0.036), 0.14, 0.06, 0.006, C_GOLD)
	roof(Vector3(0, 0.84, 0), 0.38, 0.1, 0.12, 0.34, HALL_TILE, 0.1, HF, 3, 4)
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.49, 0.52, 0), 0.24, 0.07, 0.03, HALL_STONE_D)
		roof(Vector3(sx * 0.49, 0.62, 0), 0.3, 0.09, 0.1, 0.26, HALL_TILE, 0.08, HF, 3, 4)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			box(Vector3(sx * 0.26, 0.04, 0.22), 0.07, 0.08, 0.07, HALL_STONE_D)
	if tier >= 2:
		box(Vector3(0, 0.96, 0), 0.14, 0.06, 0.03, HALL_STONE_D)
		roof(Vector3(0, 1.02, 0), 0.2, 0.08, 0.08, 0.16, HALL_TILE, 0.08, HF, 3, 4)


## 1 门楼：砖台开拱门，台上歇山门楼，两翼矮墙；中阶门钉朱门与灯；高阶门楼重檐。
static func _k_shanmen1(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.04, 0.36, HALL_STONE, false)
	box(Vector3(0, 0.04, 0), 0.42, 0.44, 0.26, HALL_STONE)
	box(Vector3(0, 0.04, 0.262), 0.13, 0.3, 0.006, Color(0.1, 0.08, 0.06))
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.68, 0.04, 0), 0.24, 0.26, 0.05, RED_WALL)
		box(Vector3(sx * 0.68, 0.3, 0), 0.26, 0.03, 0.08, HALL_TILE)
	_hb(Vector3(0, 0.48, 0), 0.34, 0.2, 0.22, RED_WALL, 0.3, HALL_TILE, 4, 0.2)
	if tier >= 1:
		box(Vector3(0, 0.04, 0.266), 0.12, 0.28, 0.004, RED_WALL.darkened(0.1))
		lanterns(Vector3(0, 0.04, 0), 0.2, 0.3, 0.38, 2)
	if tier >= 2:
		box(Vector3(0, 0.9, 0), 0.24, 0.12, 0.14, RED_WALL)
		roof(Vector3(0, 1.02, 0), 0.36, 0.24, 0.16, 0.26, HALL_TILE, 0.12, HF, 3, 4)


## 2 双楼门：左右两座方楼，中间木牌门；中阶方楼加腰檐；高阶两楼间加飞廊。
static func _k_shanmen2(tier: int) -> void:
	platform(Vector3.ZERO, 0.9, 0.04, 0.34, HALL_STONE, false)
	for sx in [-1.0, 1.0]:
		var q := Vector3(sx * 0.62, 0.04, 0)
		box(q, 0.18, 0.62, 0.18, HALL_STONE)
		box(q + Vector3(0, 0.62, 0), 0.14, 0.2, 0.14, RED_WALL)
		roof(q + Vector3(0, 0.82, 0), 0.24, 0.24, 0.16, 0.0, HALL_TILE, 0.12, HF, 3, 4)
		if tier >= 1:
			roof(q + Vector3(0, 0.44, 0), 0.24, 0.24, 0.06, 0.2, HALL_TILE, 0.06, HF, 3, 4)
	for sx in [-1.0, 1.0]:
		cyl(Vector3(sx * 0.24, 0.04, 0), 0.03, 0.58, HALL_COL, 6)
	box(Vector3(0, 0.5, 0), 0.28, 0.05, 0.03, C_WOOD.darkened(0.2))
	box(Vector3(0, 0.51, 0.031), 0.12, 0.03, 0.005, C_GOLD)
	roof(Vector3(0, 0.62, 0), 0.34, 0.08, 0.1, 0.3, HALL_TILE, 0.08, HF, 3, 4)
	if tier >= 2:
		box(Vector3(0, 0.8, 0), 0.44, 0.03, 0.08, C_WOOD)
		for i in 9:
			cyl(Vector3(lerpf(-0.42, 0.42, i / 8.0), 0.83, 0.07), 0.006, 0.07, C_WOOD.darkened(0.2), 4)


## 灵官殿（2 格）：前出抱厦的红墙大殿
static func _k_lingguan(tier: int) -> void:
	platform(Vector3.ZERO, 1.65, 0.24, 1.3)
	walls(Vector3(0, 0.24, -0.25), 1.2, 0.95, 0.72, C_RED, C_RED)
	roof(Vector3(0, 1.19, -0.25), 1.52, 1.02, 0.78, 1.7, C_TILE_G, 0.28)
	walls(Vector3(0, 0.24, 0.72), 0.62, 0.7, 0.32, C_RED, C_RED, false)
	roof(Vector3(0, 0.94, 0.72), 0.82, 0.48, 0.36, 0.9, C_TILE_G, 0.2)
	box(Vector3(0, 0.62, 1.05), 0.2, 0.14, 0.01, C_GOLD)
	for s in [-1.0, 1.0]:
		cyl(Vector3(s * 1.3, 0.24, 1.0), 0.06, 0.5, C_STONE, 6)
		cyl(Vector3(s * 1.3, 0.74, 1.0), 0.1, 0.12, C_STONE, 4, 0.0)
	if tier >= 1:
		lanterns(Vector3(0, 0.24, 0.72), 0.6, 0.35, 0.94, 2)


## 传功殿：四面开敞的攒尖讲经亭 + 蒲团
static func _k_chuangong(tier: int) -> void:
	platform(Vector3.ZERO, 0.82, 0.2, 0.82)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		cyl(Vector3(cos(a) * 0.72, 0.2, sin(a) * 0.72), 0.05, 0.75, C_RED, 6)
	box(Vector3(0, 0.88, 0), 0.6, 0.08, 0.6, C_BAND)
	roof(Vector3(0, 0.96, 0), 0.86, 0.86, 0.72, 0.0, C_TILE, 0.3)
	box(Vector3(0, 0.2, -0.25), 0.22, 0.12, 0.16, C_WOOD)
	for i in 5:
		var a := PI * (0.15 + 0.7 * i / 4.0)
		cyl(Vector3(cos(a) * 0.4, 0.2, 0.05 + sin(a) * 0.3), 0.07, 0.03, Color(0.75, 0.62, 0.3), 8)
	if tier >= 1:
		ring(Vector3(0, 0.205, 0), 0.62, 0.03, C_QI, 24)


## 祖师堂：五层宝塔、金顶
static func _k_ancestor(tier: int) -> void:
	platform(Vector3.ZERO, 0.8, 0.2, 0.8)
	var y := 0.2
	var sx := 0.55
	var floors := 5 if tier < 2 else 6
	for f in floors:
		var h := 0.42 - f * 0.03
		walls(Vector3(0, y, 0), sx, h, sx, C_RED if f > 0 else C_WALL, C_RED, true)
		roof(Vector3(0, y + h, 0), sx + 0.2, sx + 0.2, 0.2 if f < floors - 1 else 0.5, 0.0, C_TILE_Y if f == floors - 1 else C_TILE, 0.2)
		y += h + 0.12
		sx *= 0.84
	cyl(Vector3(0, y + 0.3, 0), 0.03, 0.4, C_GOLD, 6)
	for k in 3:
		cyl(Vector3(0, y + 0.36 + k * 0.1, 0), 0.07 - k * 0.015, 0.03, C_GOLD, 8)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		cyl(Vector3(cos(a) * 0.68, 0.2, sin(a) * 0.68), 0.04, 0.18, C_STONE, 6, 0.06)
		cyl(Vector3(cos(a) * 0.68, 0.38, sin(a) * 0.68), 0.025, 0.06, C_FIRE, 5, -1.0, true)


## 钟鼓楼：石砌墩台（券门）+ 攒尖楼亭 + 铜钟
static func _k_bell(tier: int) -> void:
	box(Vector3.ZERO, 0.7, 0.7, 0.7, C_STONE_D)
	box(Vector3(0, 0.7, 0), 0.74, 0.05, 0.74, C_STONE)
	box(Vector3(0, 0, 0.7), 0.18, 0.42, 0.02, Color(0.15, 0.12, 0.1))
	cyl(Vector3(0, 0.42, 0.71), 0.18, 0.0, Color(0.15, 0.12, 0.1), 8)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		cyl(Vector3(cos(a) * 0.52, 0.75, sin(a) * 0.52), 0.045, 0.6, C_RED, 6)
	box(Vector3(0, 1.3, 0), 0.42, 0.07, 0.42, C_BAND)
	roof(Vector3(0, 1.37, 0), 0.72, 0.72, 0.62, 0.0, C_TILE, 0.3)
	cyl(Vector3(0, 0.88, 0), 0.16, 0.36, C_BRONZE, 10, 0.1)
	cyl(Vector3(0, 1.24, 0), 0.02, 0.08, C_BRONZE, 4)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		box(Vector3(cos(a) * 0.52, 0.75, sin(a) * 0.52), 0.12, 0.14, 0.012, C_RED)
	if tier >= 1:
		lanterns(Vector3(0, 0, 0), 0.5, 0.55, 1.3, 2)


## 山门牌坊（2 格）：四柱三间三楼
static func _k_shanmen(tier: int) -> void:
	for x in [-1.3, -0.45, 0.45, 1.3]:
		box(Vector3(x, 0, 0), 0.13, 0.18, 0.18, C_STONE_D)
		cyl(Vector3(x, 0.18, 0), 0.075, 1.5 if absf(x) < 1.0 else 1.15, C_RED, 8)
		box(Vector3(x, 0.18, 0.12), 0.03, 0.3, 0.05, C_STONE)
		box(Vector3(x, 0.18, -0.12), 0.03, 0.3, 0.05, C_STONE)
	box(Vector3(0, 1.36, 0), 0.62, 0.14, 0.08, C_BAND)
	box(Vector3(0, 1.2, 0), 0.5, 0.06, 0.07, C_RED)
	box(Vector3(0, 1.4, 0.08), 0.26, 0.09, 0.01, C_GOLD)
	roof(Vector3(0, 1.62, 0), 0.75, 0.24, 0.3, 1.0, C_TILE_G, 0.24)
	for s in [-1.0, 1.0]:
		box(Vector3(s * 0.88, 1.05, 0), 0.48, 0.12, 0.07, C_BAND)
		roof(Vector3(s * 0.88, 1.24, 0), 0.6, 0.22, 0.24, 0.7, C_TILE_G, 0.2)
	if tier >= 1:
		lanterns(Vector3(0, 0, 0), 0.4, 0.1, 1.2, 2)


## 飞升台：三层圆坛 + 通天光柱
static func _k_gate(tier: int) -> void:
	cyl(Vector3.ZERO, 0.92, 0.2, C_STONE, 16)
	cyl(Vector3(0, 0.2, 0), 0.72, 0.18, C_STONE.lightened(0.05), 16)
	cyl(Vector3(0, 0.38, 0), 0.52, 0.16, Color(0.85, 0.82, 0.74), 16)
	ring(Vector3(0, 0.54, 0), 0.46, 0.05, C_GOLD, 24, false)
	ring(Vector3(0, 0.38, 0), 0.68, 0.03, C_QI, 28)
	cyl(Vector3(0, 0.54, 0), 0.12, 1.6, Color(0.8, 1.0, 1.0), 8, 0.02, true, false)
	for i in 8:
		var a := TAU * i / 8.0
		cyl(Vector3(cos(a) * 0.82, 0.2, sin(a) * 0.82), 0.04, 0.3, C_STONE_D, 6)
		box(Vector3(cos(a) * 0.82, 0.5, sin(a) * 0.82), 0.04, 0.04, 0.04, C_QI, true)


## 护山大阵（2 格）：八方阵盘 + 八根阵旗柱 + 阵眼灵珠
static func _k_shield(tier: int) -> void:
	cyl(Vector3.ZERO, 1.7, 0.14, C_STONE, 8)
	cyl(Vector3(0, 0.14, 0), 1.3, 0.06, C_STONE_D, 8)
	ring(Vector3(0, 0.2, 0), 1.2, 0.05, C_QI, 8)
	ring(Vector3(0, 0.2, 0), 0.8, 0.04, C_QI, 8)
	ring(Vector3(0, 0.2, 0), 0.4, 0.04, C_QI, 24)
	for i in 8:
		var a := TAU * (i + 0.5) / 8.0
		var p := Vector3(cos(a) * 1.0, 0.2, sin(a) * 1.0)
		for k in 3:
			var broken := (i + k) % 3 == 0
			var w := 0.12
			var off := Vector3(cos(a), 0, sin(a)) * (k * 0.07 - 0.07)
			var side := Vector3(-sin(a), 0, cos(a))
			if broken:
				box(p + off + side * 0.08, 0.04, 0.012, 0.012, C_QI, true)
				box(p + off - side * 0.08, 0.04, 0.012, 0.012, C_QI, true)
			else:
				box(p + off, w * 0.9, 0.012, 0.012, C_QI, true)
		var q := Vector3(cos(a) * 1.55, 0.14, sin(a) * 1.55)
		cyl(q, 0.06, 0.6, C_STONE_D, 6)
		flag(q + Vector3(0, 0.6, 0), 0.5, Color(0.2, 0.4, 0.75))
	cyl(Vector3(0, 0.2, 0), 0.16, 0.25, C_STONE_D, 8, 0.1)
	cyl(Vector3(0, 0.5, 0), 0.14, 0.24, C_QI, 8, 0.0, true)
	cyl(Vector3(0, 0.5, 0), 0.14, -0.14, C_QI, 8, 0.0, true)


## 护山阵柱：方尖石柱、顶端灵晶
static func _k_pillar(tier: int) -> void:
	box(Vector3.ZERO, 0.32, 0.16, 0.32, C_STONE_D)
	cyl(Vector3(0, 0.16, 0), 0.2, 1.3, C_STONE, 4, 0.12)
	for k in 3:
		box(Vector3(0, 0.45 + k * 0.32, 0.12 - k * 0.012), 0.05, 0.12, 0.01, C_QI, true)
	cyl(Vector3(0, 1.46, 0), 0.12, 0.25, C_QI, 6, 0.0, true)
	cyl(Vector3(0, 1.46, 0), 0.12, -0.12, C_QI, 6, 0.0, true)
	ring(Vector3(0, 0.16, 0), 0.3, 0.025, C_QI, 4)


## 聚灵阵：圆形阵台 + 八边阵纹 + 四根小柱 + 悬浮灵晶
static func _k_array(tier: int) -> void:
	cyl(Vector3.ZERO, 0.88, 0.12, C_STONE, 16)
	ring(Vector3(0, 0.12, 0), 0.78, 0.04, C_QI, 8)
	ring(Vector3(0, 0.12, 0), 0.52, 0.03, C_QI, 24)
	ring(Vector3(0, 0.12, 0), 0.25, 0.03, C_QI, 6)
	for i in 4:
		var a := TAU * (i + 0.5) / 4.0
		cyl(Vector3(cos(a) * 0.72, 0.12, sin(a) * 0.72), 0.06, 0.45, C_STONE_D, 6)
		cyl(Vector3(cos(a) * 0.72, 0.57, sin(a) * 0.72), 0.05, 0.1, C_QI, 6, 0.0, true)
	cyl(Vector3(0, 0.5, 0), 0.12, 0.28, C_QI, 6, 0.0, true)
	cyl(Vector3(0, 0.5, 0), 0.12, -0.16, C_QI, 6, 0.0, true)
	if tier >= 1:
		hoop(Vector3(0, 0.5, 0), 0.3, 0.012, Basis(Vector3.RIGHT, 1.2), C_GOLD, 16)


## 练功场：木地台、木人桩、兵器架、矮栏
static func _k_train(tier: int) -> void:
	box(Vector3.ZERO, 0.9, 0.1, 0.9, C_WOOD_L)
	for i in 6:
		box(Vector3(lerpf(-0.75, 0.75, i / 5.0), 0.1, 0), 0.005, 0.002, 0.88, C_WOOD)
	for p in [Vector3(-0.45, 0.1, -0.3), Vector3(0.0, 0.1, -0.45), Vector3(0.45, 0.1, -0.3)]:
		cyl(p, 0.06, 0.6, C_WOOD, 6)
		box(p + Vector3(0, 0.35, 0.06), 0.14, 0.03, 0.02, C_WOOD)
		box(p + Vector3(0, 0.2, 0.06), 0.1, 0.03, 0.02, C_WOOD)
	var r := Vector3(0, 0.1, 0.55)
	box(r + Vector3(-0.35, 0, 0), 0.02, 0.5, 0.04, C_WOOD)
	box(r + Vector3(0.35, 0, 0), 0.02, 0.5, 0.04, C_WOOD)
	box(r + Vector3(0, 0.42, 0), 0.38, 0.03, 0.03, C_WOOD)
	for k in 5:
		box(r + Vector3(-0.24 + k * 0.12, 0.05, 0.03), 0.008, 0.48, 0.008, Color(0.75, 0.75, 0.78))
	for i in 9:
		var x := lerpf(-0.88, 0.88, i / 8.0)
		cyl(Vector3(x, 0.1, -0.88), 0.02, 0.2, C_WOOD, 4)
		cyl(Vector3(-0.88, 0.1, x), 0.02, 0.2, C_WOOD, 4)
		cyl(Vector3(0.88, 0.1, x), 0.02, 0.2, C_WOOD, 4)
	box(Vector3(0, 0.27, -0.88), 0.88, 0.02, 0.02, C_WOOD)
	box(Vector3(-0.88, 0.27, 0), 0.02, 0.02, 0.88, C_WOOD)
	box(Vector3(0.88, 0.27, 0), 0.02, 0.02, 0.88, C_WOOD)
	if tier >= 1:
		flag(Vector3(0.8, 0.1, 0.8), 1.0)


## 演武场（2 格）：四面踏步的大石台、汉白玉栏杆、四角旗杆
static func _k_arena(tier: int) -> void:
	box(Vector3.ZERO, 1.7, 0.3, 1.7, C_STONE)
	box(Vector3(0, 0.3, 0), 1.72, 0.04, 1.72, C_STONE.lightened(0.08))
	for d in [Vector3(0, 0, 1), Vector3(0, 0, -1), Vector3(1, 0, 0), Vector3(-1, 0, 0)]:
		for i in 3:
			var c: Vector3 = d * (1.75 + 0.08 * (2 - i))
			if d.x == 0:
				box(c, 0.38, 0.3 * (1.0 - i / 3.0), 0.04, C_STONE.darkened(0.05))
			else:
				box(c, 0.04, 0.3 * (1.0 - i / 3.0), 0.38, C_STONE.darkened(0.05))
	ring(Vector3(0, 0.34, 0), 0.9, 0.06, Color(0.6, 0.18, 0.14), 32, false)
	ring(Vector3(0, 0.34, 0), 0.35, 0.05, Color(0.6, 0.18, 0.14), 24, false)
	for i in 13:
		var t := lerpf(-1.6, 1.6, i / 12.0)
		if absf(t) < 0.45:
			continue
		for p in [Vector3(t, 0.34, 1.62), Vector3(t, 0.34, -1.62), Vector3(1.62, 0.34, t), Vector3(-1.62, 0.34, t)]:
			box(p, 0.035, 0.22, 0.035, Color(0.92, 0.9, 0.85))
	for s in [Vector3(1, 0, 1), Vector3(-1, 0, 1), Vector3(1, 0, -1), Vector3(-1, 0, -1)]:
		flag(s * 1.5 + Vector3(0, 0.34, 0), 1.4)
	if tier >= 1:
		box(Vector3(0, 0.34, -1.3), 0.4, 0.2, 0.2, C_WOOD)
		roof(Vector3(0, 0.95, -1.3), 0.55, 0.35, 0.25, 0.5, C_TILE_G, 0.2)
		for s in [-1.0, 1.0]:
			cyl(Vector3(s * 0.38, 0.34, -1.12), 0.03, 0.61, C_RED, 5)


## 传送阵：六角石台 + 发光阵环 + 双柱拱门
static func _k_tele(tier: int) -> void:
	cyl(Vector3.ZERO, 0.88, 0.16, C_STONE, 6)
	cyl(Vector3(0, 0.16, 0), 0.7, 0.05, C_STONE_D, 6)
	ring(Vector3(0, 0.21, 0), 0.6, 0.05, C_QI, 6)
	ring(Vector3(0, 0.21, 0), 0.35, 0.04, C_QI, 24)
	for s in [-1.0, 1.0]:
		cyl(Vector3(s * 0.62, 0.16, 0), 0.07, 1.05, C_STONE_D, 6)
		cyl(Vector3(s * 0.62, 1.21, 0), 0.07, 0.1, C_QI, 6, 0.0, true)
	hoop(Vector3(0, 0.95, 0), 0.62, 0.035, Basis.IDENTITY, C_STONE_D, 18)
	hoop(Vector3(0, 0.95, 0), 0.5, 0.02, Basis.IDENTITY, C_QI, 18, true)
	_quad(true, Vector3(-0.35, 0.5, 0), Vector3(0.35, 0.5, 0), Vector3(0.35, 1.3, 0), Vector3(-0.35, 1.3, 0), Vector3.BACK, Color(0.45, 0.85, 1.0))


## 灵石矿：山石堆、木框矿洞、矿车轨道、灵石闪光
static func _k_mine(tier: int) -> void:
	rock(Vector3(-0.2, 0, -0.25), 0.75, 0.95, 3.0, C_ROCK)
	rock(Vector3(0.45, 0, -0.35), 0.5, 0.65, 7.0, C_ROCK.darkened(0.05))
	rock(Vector3(-0.6, 0, 0.3), 0.35, 0.4, 11.0, C_ROCK.lightened(0.04))
	box(Vector3(0.05, 0, 0.32), 0.24, 0.42, 0.04, Color(0.08, 0.07, 0.07))
	for s in [-1.0, 1.0]:
		box(Vector3(0.05 + s * 0.26, 0, 0.36), 0.04, 0.5, 0.04, C_WOOD)
	box(Vector3(0.05, 0.48, 0.36), 0.34, 0.05, 0.05, C_WOOD)
	for s in [-1.0, 1.0]:
		box(Vector3(0.05 + s * 0.1, 0, 0.7), 0.012, 0.02, 0.35, Color(0.4, 0.4, 0.42))
	for k in 5:
		box(Vector3(0.05, 0, 0.42 + k * 0.13), 0.15, 0.015, 0.025, C_WOOD)
	box(Vector3(0.05, 0.03, 0.78), 0.14, 0.14, 0.1, C_WOOD_L)
	for p in [Vector3(-0.35, 0.55, 0.15), Vector3(0.5, 0.42, -0.05), Vector3(-0.7, 0.25, 0.45), Vector3(0.12, 0.85, -0.2)]:
		cyl(p, 0.05, 0.14, C_QI, 5, 0.0, true)


## 炼丹房：攒尖小殿 + 门前三足大鼎（炉火发光）
static func _k_alchemy(tier: int) -> void:
	var ry := hall_unit(Vector3(0, 0, -0.3), 0.52, 0.38, 0.6, C_TILE, 0.15, C_WALL, C_RED, true, 0.26)
	var f := Vector3(0, 0, 0.5)
	for i in 3:
		var a := TAU * i / 3.0
		cyl(f + Vector3(cos(a) * 0.17, 0, sin(a) * 0.17), 0.03, 0.15, C_BRONZE, 5)
	cyl(f + Vector3(0, 0.15, 0), 0.16, 0.22, C_BRONZE, 10, 0.22)
	cyl(f + Vector3(0, 0.37, 0), 0.22, 0.04, C_BRONZE.darkened(0.2), 10)
	cyl(f + Vector3(0, 0.38, 0), 0.18, 0.02, C_FIRE, 10, -1.0, true)
	for s in [-1.0, 1.0]:
		box(f + Vector3(s * 0.2, 0.37, 0), 0.02, 0.1, 0.05, C_BRONZE)
	cyl(Vector3(0.55, 0, -0.4), 0.06, 0.95, Color(0.45, 0.4, 0.38), 6)
	if tier >= 1:
		lanterns(Vector3(0, 0.15, -0.3), 0.5, 0.42, ry, 2)


## 重制 M2 共用：三足丹炉（c 为炉底中心，k 为大小）
static func _furnace(c: Vector3, k: float, fire := true) -> void:
	for i in 3:
		var a := TAU * i / 3.0 + 0.5
		cyl(c + Vector3(cos(a) * 0.15 * k, 0, sin(a) * 0.15 * k), 0.028 * k, 0.14 * k, C_BRONZE.darkened(0.15), 5)
	cyl(c + Vector3(0, 0.14 * k, 0), 0.12 * k, 0.08 * k, C_BRONZE, 10, 0.17 * k)
	cyl(c + Vector3(0, 0.22 * k, 0), 0.17 * k, 0.12 * k, C_BRONZE, 10, 0.14 * k)
	cyl(c + Vector3(0, 0.34 * k, 0), 0.15 * k, 0.03 * k, C_BRONZE.darkened(0.25), 10)
	cyl(c + Vector3(0, 0.37 * k, 0), 0.13 * k, 0.07 * k, C_BRONZE, 10, 0.04 * k)
	sphere(c + Vector3(0, 0.46 * k, 0), 0.035 * k, HALL_GOLD, Vector3.ONE, 4, 6)
	for s in [-1.0, 1.0]:
		box(c + Vector3(s * 0.19 * k, 0.3 * k, 0), 0.018 * k, 0.1 * k, 0.04 * k, C_BRONZE)
	if fire:
		box(c + Vector3(0, 0.02 * k, 0), 0.08 * k, 0.05 * k, 0.08 * k, C_FIRE, true)


## 0 丹房小院：歇山丹房 + 院中三足大炉 + 药柜架；中阶加药圃；高阶后起二层丹阁。
static func _k_alchemy0(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.06, 0.86, HALL_STONE, false)
	var c := Vector3(0, 0.06, -0.38)
	box(c, 0.62, 0.42, 0.3, HALL_WALL)
	for i in 4:
		cyl(c + Vector3(lerpf(-0.6, 0.6, i / 3.0), 0, 0.31), 0.03, 0.42, HALL_COL, 6)
	box(c + Vector3(0, 0, 0.305), 0.16, 0.32, 0.01, C_LATTICE)
	for sx in [-1.0, 1.0]:
		box(c + Vector3(sx * 0.38, 0.14, 0.305), 0.12, 0.14, 0.01, C_LATTICE)
	roof(c + Vector3(0, 0.42, 0), 0.76, 0.44, 0.24, 0.7, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)
	_furnace(Vector3(0, 0.06, 0.32), 1.25)
	for k in 3:
		box(Vector3(-0.7, 0.06, 0.1 + k * 0.22), 0.07, 0.22, 0.08, C_WOOD)
		box(Vector3(-0.7, 0.28, 0.1 + k * 0.22), 0.08, 0.02, 0.09, C_WOOD_L)
	if tier >= 1:
		for i in 6:
			var p := Vector3(0.52 + 0.12 * (i % 2), 0.06, 0.2 + 0.18 * (i / 2))
			box(p, 0.05, 0.03, 0.07, Color(0.32, 0.24, 0.16))
			sphere(p + Vector3(0, 0.07, 0), 0.05, Color(0.34, 0.52, 0.3), Vector3(1, 0.8, 1), 3, 5)
		lanterns(c, 0.62, 0.32, 0.4, 2)
	if tier >= 2:
		box(c + Vector3(0, 0.54, -0.04), 0.4, 0.26, 0.2, HALL_WALL)
		roof(c + Vector3(0, 0.8, -0.04), 0.54, 0.32, 0.2, 0.5, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)


## 1 六角丹亭：六柱攒尖亭罩一口大炉，旁立石烟道；中阶加围栏；高阶亭顶加宝顶与二层檐。
static func _k_alchemy1(tier: int) -> void:
	platform(Vector3.ZERO, 0.8, 0.08, 0.8, HALL_STONE, true)
	cyl(Vector3(0, 0.08, 0), 0.62, 0.06, HALL_STONE_D, 6)
	for i in 6:
		var a := TAU * i / 6.0
		cyl(Vector3(cos(a) * 0.52, 0.14, sin(a) * 0.52), 0.03, 0.5, HALL_COL, 6)
	cyl(Vector3(0, 0.64, 0), 0.62, 0.05, C_WOOD, 6)
	cyl(Vector3(0, 0.69, 0), 0.72, 0.32, HALL_TILE, 6, 0.06)
	cyl(Vector3(0, 0.66, 0), 0.74, 0.03, Color(0.14, 0.26, 0.27), 6)
	_furnace(Vector3(0, 0.14, 0), 1.35)
	box(Vector3(0.66, 0.08, -0.6), 0.09, 0.9, 0.09, HALL_STONE_D)
	box(Vector3(0.66, 0.98, -0.6), 0.11, 0.04, 0.11, HALL_STONE)
	if tier >= 1:
		for i in 6:
			var a := TAU * (i + 0.5) / 6.0
			if i == 1:
				continue
			box(Vector3(cos(a) * 0.5, 0.14, sin(a) * 0.5), 0.12, 0.1, 0.015, C_WOOD_L)
		lanterns(Vector3(0, 0.14, 0), 0.52, 0.0, 0.5, 2)
	if tier >= 2:
		cyl(Vector3(0, 1.0, 0), 0.3, 0.12, C_WOOD, 6)
		cyl(Vector3(0, 1.12, 0), 0.4, 0.2, HALL_TILE, 6, 0.04)
		sphere(Vector3(0, 1.36, 0), 0.06, HALL_GOLD, Vector3(1, 1.4, 1), 4, 6)
	else:
		sphere(Vector3(0, 1.04, 0), 0.05, HALL_GOLD, Vector3(1, 1.3, 1), 4, 6)


## 2 崖下丹窟：石砌窑屋（拱门透火光）+ 双炉 + 药碾；中阶加晒药架；高阶加石烟囱和上层木廊。
static func _k_alchemy2(tier: int) -> void:
	platform(Vector3.ZERO, 0.86, 0.05, 0.84, HALL_STONE_D, false)
	var c := Vector3(0, 0.05, -0.35)
	for i in 5:
		var w := 0.66 - i * 0.07
		box(c + Vector3(0, i * 0.11, 0), w, 0.11, 0.34, HALL_STONE if i % 2 == 0 else HALL_STONE_D)
	box(c + Vector3(0, 0.55, 0), 0.34, 0.05, 0.36, Color(0.3, 0.38, 0.26))
	box(c + Vector3(0, 0, 0.342), 0.14, 0.28, 0.01, Color(0.1, 0.07, 0.05))
	box(c + Vector3(0, 0.02, 0.35), 0.1, 0.08, 0.01, C_FIRE, true)
	_furnace(Vector3(-0.4, 0.05, 0.36), 1.0)
	_furnace(Vector3(0.4, 0.05, 0.36), 0.85)
	cyl(Vector3(0, 0.05, 0.62), 0.1, 0.05, HALL_STONE, 10)
	cyl(Vector3(0, 0.1, 0.62), 0.07, 0.04, HALL_STONE_D, 10)
	if tier >= 1:
		for sx in [-1.0, 1.0]:
			cyl(Vector3(sx * 0.78, 0.05, 0.1), 0.014, 0.42, C_WOOD, 4)
		for k in 3:
			box(Vector3(0.78, 0.2 + k * 0.1, 0.1), 0.02, 0.012, 0.16, Color(0.4, 0.5, 0.3).darkened(0.1 * k))
			box(Vector3(-0.78, 0.2 + k * 0.1, 0.1), 0.02, 0.012, 0.16, Color(0.6, 0.45, 0.28).darkened(0.1 * k))
		lanterns(c, 0.3, 0.35, 0.32, 2)
	if tier >= 2:
		box(Vector3(0.48, 0.6, -0.5), 0.08, 0.6, 0.08, HALL_STONE_D)
		box(Vector3(0, 0.6, -0.08), 0.42, 0.03, 0.1, C_WOOD)
		for i in 5:
			cyl(Vector3(lerpf(-0.4, 0.4, i / 4.0), 0.63, 0.0), 0.008, 0.1, C_WOOD.darkened(0.2), 4)


## 重制 M2 共用：铁砧
static func _anvil(c: Vector3) -> void:
	box(c, 0.06, 0.14, 0.06, C_WOOD)
	box(c + Vector3(0, 0.14, 0), 0.04, 0.04, 0.035, Color(0.22, 0.22, 0.25))
	box(c + Vector3(0, 0.18, 0), 0.12, 0.04, 0.05, Color(0.3, 0.3, 0.33))


## 0 锻坊：砖墙作坊开敞前檐 + 红炉 + 砖烟囱 + 铁砧水槽；中阶加兵器架；高阶加鼓风棚。
static func _k_forge0(tier: int) -> void:
	platform(Vector3.ZERO, 0.86, 0.06, 0.84, HALL_STONE_D, false)
	var c := Vector3(-0.08, 0.06, -0.36)
	box(c, 0.6, 0.46, 0.3, Color(0.5, 0.38, 0.32))
	box(c, 0.61, 0.1, 0.31, HALL_STONE_D)
	box(c + Vector3(0, 0, 0.305), 0.24, 0.34, 0.01, Color(0.1, 0.07, 0.05))
	box(c + Vector3(0, 0.03, 0.31), 0.16, 0.1, 0.01, C_FIRE, true)
	roof(c + Vector3(0, 0.46, 0), 0.74, 0.42, 0.22, 1.0, C_TILE_B, 0.06, C_WOOD.darkened(0.2), 4, 5)
	for i in 3:
		cyl(c + Vector3(lerpf(-0.56, 0.56, i / 2.0), 0, 0.52), 0.025, 0.36, C_WOOD, 5)
	box(c + Vector3(0, 0.36, 0.42), 0.6, 0.014, 0.14, C_TILE_B)
	var ch := Vector3(0.66, 0.06, -0.6)
	box(ch, 0.12, 1.25, 0.12, Color(0.48, 0.32, 0.25))
	box(ch + Vector3(0, 1.25, 0), 0.15, 0.05, 0.15, Color(0.38, 0.26, 0.2))
	box(ch + Vector3(0, 1.3, 0), 0.07, 0.02, 0.07, C_FIRE, true)
	_anvil(Vector3(0.3, 0.06, 0.45))
	box(Vector3(-0.45, 0.06, 0.48), 0.2, 0.1, 0.08, C_WOOD)
	box(Vector3(-0.45, 0.16, 0.48), 0.18, 0.005, 0.06, Color(0.25, 0.38, 0.45))
	if tier >= 1:
		var r := Vector3(0.74, 0.06, 0.3)
		box(r, 0.02, 0.4, 0.16, C_WOOD)
		for k in 4:
			box(r + Vector3(-0.03, 0.1, -0.12 + k * 0.08), 0.006, 0.34, 0.008, Color(0.62, 0.64, 0.68))
		lanterns(c, 0.6, 0.32, 0.42, 2)
	if tier >= 2:
		var b := Vector3(-0.72, 0.06, -0.1)
		for sz in [-1.0, 1.0]:
			cyl(b + Vector3(0.0, 0, sz * 0.18), 0.02, 0.42, C_WOOD, 5)
		roof(b + Vector3(0, 0.42, 0), 0.16, 0.26, 0.1, 0.4, C_TILE_B, 0.04, C_WOOD, 3, 4)
		box(b + Vector3(0, 0, 0), 0.09, 0.12, 0.12, Color(0.32, 0.22, 0.14))


## 1 铸剑台：露天石台中央立炉 + 四角铁柱挂链 + 淬火池；中阶台边插剑；高阶后加剑阁。
static func _k_forge1(tier: int) -> void:
	platform(Vector3.ZERO, 0.84, 0.1, 0.84, HALL_STONE, true)
	cyl(Vector3(0, 0.1, -0.05), 0.48, 0.06, HALL_STONE_D, 8)
	var f := Vector3(0, 0.16, -0.05)
	cyl(f, 0.24, 0.3, Color(0.4, 0.3, 0.26), 8, 0.18)
	cyl(f + Vector3(0, 0.3, 0), 0.19, 0.04, Color(0.3, 0.22, 0.2), 8)
	cyl(f + Vector3(0, 0.31, 0), 0.14, 0.02, C_FIRE, 8, -1.0, true)
	for i in 4:
		var a := TAU * i / 4.0 + PI / 4.0
		var p := Vector3(cos(a) * 0.62, 0.1, sin(a) * 0.62)
		cyl(p, 0.035, 0.7, Color(0.26, 0.26, 0.29), 6)
		sphere(p + Vector3(0, 0.72, 0), 0.05, C_FIRE, Vector3.ONE, 3, 6, true)
	box(Vector3(0, 0.1, 0.6), 0.32, 0.05, 0.12, HALL_STONE_D)
	box(Vector3(0, 0.15, 0.6), 0.28, 0.004, 0.09, Color(0.22, 0.36, 0.44))
	_anvil(Vector3(0.36, 0.16, 0.25))
	if tier >= 1:
		for i in 5:
			var x := lerpf(-0.55, -0.2, i / 4.0)
			box(Vector3(x, 0.1, 0.4 + 0.05 * (i % 2)), 0.008, 0.3, 0.018, Color(0.7, 0.72, 0.76))
			box(Vector3(x, 0.4, 0.4 + 0.05 * (i % 2)), 0.03, 0.012, 0.01, HALL_GOLD)
	if tier >= 2:
		var h := Vector3(0, 0.1, -0.7)
		box(h, 0.42, 0.34, 0.12, HALL_WALL)
		roof(h + Vector3(0, 0.34, 0), 0.54, 0.22, 0.16, 0.6, HALL_TILE, 0.12, Color(0.14, 0.26, 0.27), 4, 5)


## 2 山壁炉坊：依山两级台，下层炉口 + 上层工棚，旁有水车鼓风；中阶加柴垛；高阶加第二座烟囱。
static func _k_forge2(tier: int) -> void:
	platform(Vector3.ZERO, 0.88, 0.05, 0.86, HALL_STONE_D, false)
	box(Vector3(0, 0.05, -0.5), 0.8, 0.34, 0.32, HALL_STONE)
	box(Vector3(0, 0.39, -0.5), 0.82, 0.03, 0.34, HALL_STONE_D)
	for sx in [-0.4, 0.2]:
		box(Vector3(sx, 0.05, -0.17), 0.1, 0.18, 0.01, Color(0.1, 0.07, 0.05))
		box(Vector3(sx, 0.07, -0.16), 0.07, 0.06, 0.01, C_FIRE, true)
	var u := Vector3(-0.1, 0.42, -0.55)
	box(u, 0.46, 0.3, 0.22, C_WOOD_L)
	roof(u + Vector3(0, 0.3, 0), 0.58, 0.32, 0.18, 0.9, C_TILE_B, 0.06, C_WOOD.darkened(0.2), 4, 5)
	box(Vector3(0.62, 0.42, -0.62), 0.1, 0.8, 0.1, Color(0.48, 0.32, 0.25))
	var w := Vector3(0.72, 0.05, 0.25)
	hoop(w + Vector3(0, 0.3, 0), 0.26, 0.02, Basis(Vector3.FORWARD, PI / 2.0).rotated(Vector3.UP, PI / 2.0), C_WOOD, 14)
	for i in 6:
		var a := TAU * i / 6.0
		box(w + Vector3(0, 0.3 + sin(a) * 0.15, cos(a) * 0.15), 0.01, 0.012, 0.012, C_WOOD)
	box(w + Vector3(0, 0, 0), 0.03, 0.3, 0.03, C_WOOD.darkened(0.2))
	_anvil(Vector3(-0.2, 0.05, 0.35))
	_anvil(Vector3(0.15, 0.05, 0.45))
	if tier >= 1:
		for k in 3:
			for j in 3 - k:
				box(Vector3(-0.7 + j * 0.08 + k * 0.04, 0.05 + k * 0.07, 0.5), 0.035, 0.065, 0.16, C_WOOD_L if (j + k) % 2 == 0 else C_WOOD)
		lanterns(Vector3(0, 0.05, -0.5), 0.6, 0.34, 0.3, 2)
	if tier >= 2:
		box(Vector3(-0.66, 0.42, -0.62), 0.09, 0.9, 0.09, Color(0.48, 0.32, 0.25))
		box(Vector3(-0.66, 1.32, -0.62), 0.05, 0.02, 0.05, C_FIRE, true)


## 炼器房：作坊 + 砖砌高烟囱 + 铁砧
static func _k_forge(tier: int) -> void:
	platform(Vector3(0, 0, -0.2), 0.75, 0.1, 0.55, C_STONE_D, false)
	box(Vector3(-0.1, 0.1, -0.25), 0.55, 0.5, 0.42, Color(0.55, 0.45, 0.38))
	box(Vector3(-0.1, 0.1, 0.17), 0.18, 0.36, 0.01, Color(0.12, 0.08, 0.06))
	box(Vector3(-0.1, 0.12, 0.175), 0.14, 0.1, 0.01, C_FIRE, true)
	roof(Vector3(-0.1, 0.6, -0.25), 0.72, 0.58, 0.36, 0.6, C_TILE_B, 0.15)
	box(Vector3(0.52, 0.1, -0.45), 0.13, 1.3, 0.13, Color(0.5, 0.33, 0.26))
	box(Vector3(0.52, 1.4, -0.45), 0.16, 0.06, 0.16, Color(0.42, 0.28, 0.22))
	box(Vector3(0.52, 1.46, -0.45), 0.08, 0.02, 0.08, C_FIRE, true)
	var a := Vector3(0.35, 0.1, 0.45)
	box(a, 0.06, 0.16, 0.06, C_WOOD)
	box(a + Vector3(0, 0.16, 0), 0.15, 0.06, 0.07, Color(0.3, 0.3, 0.33))
	box(Vector3(-0.5, 0.1, 0.5), 0.12, 0.2, 0.12, C_WOOD_L)
	if tier >= 1:
		lanterns(Vector3(-0.1, 0.1, -0.25), 0.5, 0.45, 0.6, 2)


## 秘境：山石环抱的石拱门，门内灵光旋涡
static func _k_mystic(tier: int) -> void:
	rock(Vector3(-0.65, 0, -0.1), 0.38, 0.9, 5.0, C_ROCK)
	rock(Vector3(0.65, 0, -0.1), 0.38, 0.95, 9.0, C_ROCK)
	rock(Vector3(0.0, 0, -0.55), 0.55, 0.7, 13.0, C_ROCK.darkened(0.06))
	for s in [-1.0, 1.0]:
		box(Vector3(s * 0.42, 0, 0.1), 0.08, 0.95, 0.1, C_STONE_D)
	hoop(Vector3(0, 0.95, 0.1), 0.42, 0.07, Basis.IDENTITY, C_STONE_D, 12)
	for k in 3:
		hoop(Vector3(0, 0.62, 0.1 + k * 0.01), 0.32 - k * 0.09, 0.03, Basis(Vector3.BACK, k * 0.7), Color(0.6, 0.5, 1.0).lerp(C_QI, k / 2.0), 14, true)
	_quad(true, Vector3(-0.34, 0.0, 0.08), Vector3(0.34, 0.0, 0.08), Vector3(0.34, 0.95, 0.08), Vector3(-0.34, 0.95, 0.08), Vector3.BACK, Color(0.35, 0.3, 0.7))
	rock(Vector3(0.55, 0, 0.6), 0.15, 0.2, 17.0, C_ROCK)


## 天衍台：三层圆坛 + 浑天仪
static func _k_resonance(tier: int) -> void:
	cyl(Vector3.ZERO, 0.9, 0.16, C_STONE, 16)
	cyl(Vector3(0, 0.16, 0), 0.68, 0.14, C_STONE.lightened(0.05), 16)
	cyl(Vector3(0, 0.3, 0), 0.45, 0.12, Color(0.86, 0.84, 0.78), 16)
	cyl(Vector3(0, 0.42, 0), 0.06, 0.38, C_BRONZE, 6)
	var c := Vector3(0, 0.95, 0)
	hoop(c, 0.42, 0.018, Basis.IDENTITY, C_GOLD, 22)
	hoop(c, 0.42, 0.018, Basis(Vector3.UP, PI * 0.5), C_GOLD, 22)
	hoop(c, 0.36, 0.015, Basis(Vector3.RIGHT, PI * 0.5) * Basis(Vector3.UP, 0.4), C_BRONZE, 22)
	hoop(c, 0.3, 0.012, Basis(Vector3.BACK, 0.41), C_QI, 20, true)
	cyl(c + Vector3(0, -0.07, 0), 0.08, 0.14, C_QI, 6, 0.0, true)
	for i in 8:
		var a := TAU * i / 8.0
		box(Vector3(cos(a) * 0.8, 0.16, sin(a) * 0.8), 0.03, 0.002, 0.03, C_QI, true)


## 真传洞府：山石洞窟 + 门脸小屋边 + 门前松
static func _k_cave(tier: int) -> void:
	rock(Vector3(0, 0, -0.25), 0.85, 1.05, 21.0, C_ROCK)
	rock(Vector3(-0.55, 0, 0.1), 0.42, 0.6, 23.0, C_ROCK.darkened(0.05))
	rock(Vector3(0.6, 0, 0.05), 0.38, 0.5, 29.0, C_ROCK.lightened(0.03))
	box(Vector3(0, 0, 0.4), 0.3, 0.06, 0.15, C_STONE)
	box(Vector3(0, 0.06, 0.42), 0.22, 0.48, 0.03, C_RED_D)
	box(Vector3(0, 0.06, 0.455), 0.005, 0.48, 0.005, C_GOLD)
	for s in [-1.0, 1.0]:
		cyl(Vector3(s * 0.26, 0.06, 0.46), 0.03, 0.55, C_RED, 5)
	roof(Vector3(0, 0.62, 0.42), 0.38, 0.16, 0.16, 0.35, C_TILE, 0.18)
	box(Vector3(0, 0.45, 0.47), 0.12, 0.06, 0.01, C_GOLD)
	var t := Vector3(0.62, 0.48, 0.45)
	cyl(t + Vector3(0, -0.48, 0), 0.04, 0.5, C_WOOD, 5)
	for k in 3:
		cyl(t + Vector3(0, k * 0.16, 0), 0.24 - k * 0.06, 0.18, Color(0.18, 0.36, 0.22).lightened(k * 0.05), 7, 0.02)
	if tier >= 1:
		lanterns(Vector3(0, 0.06, 0.42), 0.22, 0.06, 0.62, 2)


## 灵晶簇：一丛六棱尖晶
static func _k_crystal(tier: int) -> void:
	rock(Vector3.ZERO, 0.5, 0.18, 31.0, C_ROCK)
	var n := 6 + tier * 2
	for i in n:
		var a := TAU * i / n + _h(float(i), 1.0)
		var r := 0.08 + 0.3 * _h(float(i), 2.0)
		var h := 0.4 + 0.55 * _h(float(i), 3.0)
		var tilt := Basis(Vector3(-sin(a), 0, cos(a)), 0.25 + 0.3 * r)
		_xf = Transform3D(tilt, Vector3(cos(a) * r, 0.1, sin(a) * r))
		var col := Color(0.55, 0.95, 1.0).lerp(Color(0.75, 0.6, 1.0), _h(float(i), 4.0))
		cyl(Vector3.ZERO, 0.06 + 0.03 * _h(float(i), 5.0), h, col, 6, 0.05, true, false)
		cyl(Vector3(0, h, 0), 0.05, 0.14, col.lightened(0.2), 6, 0.0, true)
	_xf = Transform3D.IDENTITY
	cyl(Vector3(0, 0.1, 0), 0.09, 0.85, Color(0.7, 1.0, 1.0), 6, 0.06, true, false)
	cyl(Vector3(0, 0.95, 0), 0.06, 0.2, Color(0.85, 1.0, 1.0), 6, 0.0, true)


## v60 灵兽园：低石台 + 草坪 + 石栏杆（正面留口）+ 食槽 + 灵玉台；二阶起后角加小亭，三阶加灯笼与阵纹
static func _k_beast(tier: int) -> void:
	platform(Vector3.ZERO, 0.92, 0.08, 0.92, C_STONE, false)
	var posts := 6
	for side in 4:
		var b := Basis(Vector3.UP, side * PI * 0.5)
		for i in posts + 1:
			var x := lerpf(-0.84, 0.84, float(i) / posts)
			if side == 0 and absf(x) < 0.3:
				continue
			var p := b * Vector3(x, 0.08, 0.84)
			box(p, 0.035, 0.26, 0.035, C_STONE_D)
			box(p + Vector3(0, 0.26, 0), 0.045, 0.03, 0.045, C_STONE)
		for seg in [[-0.84, -0.3], [0.3, 0.84]] if side == 0 else [[-0.84, 0.84]]:
			var a := float(seg[0])
			var e := float(seg[1])
			var c := b * Vector3((a + e) * 0.5, 0.0, 0.84)
			var w := (e - a) * 0.5
			var sx := w if side % 2 == 0 else 0.02
			var sz := 0.02 if side % 2 == 0 else w
			box(c + Vector3(0, 0.27, 0), sx, 0.025, sz, C_RED_D)
			box(c + Vector3(0, 0.16, 0), sx, 0.018, sz, C_RED_D)
	# 门口两根望柱
	for sx in [-1.0, 1.0]:
		box(Vector3(sx * 0.32, 0.08, 0.84), 0.05, 0.4, 0.05, C_RED)
		sphere(Vector3(sx * 0.32, 0.53, 0.84), 0.05, C_GOLD)
	# 食槽与灵玉台
	box(Vector3(-0.55, 0.08, -0.45), 0.2, 0.08, 0.08, C_STONE_D)
	box(Vector3(-0.55, 0.15, -0.45), 0.16, 0.012, 0.05, Color(0.55, 0.72, 0.35))
	cyl(Vector3(0.0, 0.08, 0.0), 0.32, 0.03, C_STONE.lightened(0.06), 18)
	ring(Vector3(0.0, 0.115, 0.0), 0.26, 0.02, C_QI, 24)
	if tier >= 1:
		var pc := Vector3(0.55, 0.08, -0.55)
		for dx in [-0.16, 0.16]:
			for dz in [-0.16, 0.16]:
				cyl(pc + Vector3(dx, 0, dz), 0.025, 0.5, C_RED, 6)
		roof(pc + Vector3(0, 0.5, 0), 0.25, 0.25, 0.26, 0.0, C_TILE_G, 0.14)
		sphere(pc + Vector3(0, 0.78, 0), 0.03, C_GOLD)
	if tier >= 2:
		box(Vector3(0, 0.5, 0.84), 0.36, 0.04, 0.04, C_RED)
		box(Vector3(0, 0.54, 0.84), 0.4, 0.02, 0.06, C_TILE_G)
		lanterns(Vector3(0, 0.08, 0.84), 0.22, 0.0, 0.42, 2)
		ring(Vector3(0.0, 0.12, 0.0), 0.36, 0.015, C_GOLD, 28)
