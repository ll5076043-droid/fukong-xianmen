class_name SectIsleDecor
extends Node3D
## v101：各岛地貌点缀（owner 2026-12-26：每个浮岛可以有不同的地形地貌）。
## 沿各岛外沿摆一圈与地貌相配的景物：山岩岛多巨石，霜雪岛雪松，竹翠岛竹丛，花海岛樱树，湖泽岛莲池，丹霞 / 金秋岛松石相间。
## 只摆在外沿（建造格之外的崖肩上），不占地块；同一种景物一批 MultiMesh。

var counts: Dictionary = {}    # 景物名 -> 数量（测试用）


## rims: {岛序号: PackedVector3Array 外沿点}，cens: {岛序号: 岛心}
func setup(rims: Dictionary, cens: Dictionary) -> void:
	setup_theme(rims, cens, -1)


## theme_all >= 0 时所有岛都用这一种地貌（观摩他方浮岛用）
func setup_theme(rims: Dictionary, cens: Dictionary, theme_all: int) -> void:
	var batches: Dictionary = {}   # 名字 -> [mesh, [Transform3D]]
	for i in rims:
		var theme := SectSim.isle_theme(int(i)) if theme_all < 0 else theme_all
		if theme == 0:
			continue
		var rim: PackedVector3Array = rims[i]
		var c: Vector3 = cens[i]
		if rim.size() < 8:
			continue
		var step := maxi(2, rim.size() / _per_isle(theme))
		var k := 0
		for j in range(int(IslandGen.h2(float(i), 3.0, 5.0) * float(step)), rim.size(), step):
			var p: Vector3 = rim[j]
			var out := Vector3(p.x - c.x, 0, p.z - c.z).normalized()
			var q := p + out * 0.4
			var yaw := IslandGen.h2(float(j), float(i), 11.0) * TAU
			var sz := 0.8 + IslandGen.h2(float(i), float(j), 12.0) * 0.6
			var pick := _pick(theme, k)
			k += 1
			if pick.is_empty():
				continue
			var name: String = pick[0]
			var mesh: Mesh = pick[1]
			if mesh == null:
				continue
			if not batches.has(name):
				batches[name] = [mesh, []]
			(batches[name][1] as Array).append(Transform3D(Basis(Vector3.UP, yaw).scaled(Vector3.ONE * sz * float(pick[2])), q + Vector3(0, -0.15, 0)))
	for name in batches:
		var xs: Array = batches[name][1]
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = batches[name][0]
		mm.instance_count = xs.size()
		for j in xs.size():
			mm.set_instance_transform(j, xs[j])
		var mmi := MultiMeshInstance3D.new()
		mmi.name = "Decor_" + str(name)
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)
		counts[name] = xs.size()


static func _per_isle(theme: int) -> int:
	return [0, 16, 12, 12, 18, 8, 6, 12][theme]


## 第 k 个外沿点摆什么：[名字, 网格, 缩放]
static func _pick(theme: int, k: int) -> Array:
	var rocks := Flora.rock_variants()
	var rock: Array = [] if rocks.is_empty() else ["rock_%d" % (k % rocks.size()), rocks[k % rocks.size()], 1.6]
	match theme:
		1:   # 山岩：巨石林立，偶见供石
			if k % 5 == 4 and GlbKit.has("cz_scholars_stone"):
				return ["scholars_stone", GlbKit.mesh("cz_scholars_stone"), 2.2]
			if not rock.is_empty():
				rock[2] = 2.6
			return rock
		2, 7:   # 丹霞 / 金秋：松石相间
			if k % 2 == 0:
				return ["pine", Mainland.pine_mesh(1, 2), 0.7]
			return rock
		3:   # 霜雪：雪松
			if k % 3 == 2:
				return rock
			return ["pine", Mainland.pine_mesh(0, 2), 0.8]
		4:   # 竹翠：竹丛
			if GlbKit.has("cz_bamboo_clump"):
				return ["bamboo", GlbKit.mesh("cz_bamboo_clump"), 2.4]
			return rock
		5:   # 花海：樱树
			if k % 2 == 0:
				return ["blossom", Flora.tree_mesh(Flora.BLOSSOM, 0, 1), 0.9]
			return rock
		6:   # 湖泽：莲丛
			if GlbKit.has("cz_lotus_cluster") and k % 2 == 0:
				return ["lotus", GlbKit.mesh("cz_lotus_cluster"), 2.0]
			return rock
	return []
