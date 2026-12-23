extends SceneTree
## 字体缺字测试：游戏源码和数据里的每个字符都要在 fonts/wenkai.ttf 里（emoji 交给系统字体，跳过）。
## godot --headless --path . --script res://tests/v27_font_test.gd
var fails := 0
var n := 0


func ok(name: String, c: bool, info := "") -> void:
	n += 1
	if c:
		print("PASS ", name)
	else:
		fails += 1
		print("FAIL ", name, " ", info)


static func is_emoji(c: int) -> bool:
	return c >= 0x1F000 or (c >= 0x2300 and c <= 0x23FF and c != 0x2312) or (c >= 0x2600 and c <= 0x27BF and not c in [0x26A0, 0x2713, 0x2717]) or c == 0xFE0F or c == 0x200D


func files_in(dir: String, ext: String) -> Array:
	var out: Array = []
	for f in DirAccess.get_files_at(dir):
		if f.ends_with(ext):
			out.append(dir.path_join(f))
	return out


## 注释不是运行时文案；跳过注释字符，保留字符串里的 #（例如 AI 提示词和编号）。
static func source_text(s: String) -> String:
	var out := ""
	var quoted := false
	var escaped := false
	var comment := false
	for i in s.length():
		var c := s[i]
		if comment:
			if c == "\\n":
				comment = false
				out += c
			continue
		if quoted:
			out += c
			if escaped:
				escaped = false
			elif c == "\\\\":
				escaped = true
			elif c == '"':
				quoted = false
			continue
		if c == '"':
			quoted = true
			out += c
		elif c == '#':
			comment = true
		else:
			out += c
	return out


func _init() -> void:
	var font: FontFile = load("res://fonts/wenkai.ttf")
	var files: Array = files_in("res://core", ".gd") + files_in("res://scenes", ".gd") + ["res://main.gd"] + files_in("res://data", ".json") + ["res://audio/CREDITS.txt"]
	var miss := {}
	var total := {}
	for f in files:
		var t := source_text(FileAccess.get_file_as_string(f))
		if f.ends_with(".json"):
			t = JSON.stringify(JSON.parse_string(t))
		for i in t.length():
			var c := t.unicode_at(i)
			if c <= 127 or is_emoji(c):
				continue
			total[c] = true
			if not font.has_char(c):
				miss[c] = f.get_file()
	var ms := ""
	for c in miss:
		ms += String.chr(c)
	ok("all_game_chars_in_font", miss.is_empty(), "%d 缺：%s" % [miss.size(), ms])
	# 过滤注释后统计可见运行文案（扫描是否生效的下限；WHATS_NEW 每版替换，字数会上下浮动，v91 为 995）。
	ok("checked_enough_chars", total.size() > 950, str(total.size()))
	for ch in "典籍颜脸睛眉嘴腹恨恐":
		ok("has_" + ch, font.has_char(ch.unicode_at(0)))
	var common := "的一是了我不人在他有这个上们来到时大地为子中你说生国年着就那和要她出也得里后自以会家可下而过天去能对小多然于心学么之都好看起发当没成只如事把还用第样道想作种开美总从无情己面最女但现前些所同日手又行意动方期它头经长儿回位分爱老因很给名法间斯知世什两次使身者被高已亲其进此话常与活正感"
	var cm := ""
	for ch in common:
		if not font.has_char(ch.unicode_at(0)):
			cm += ch
	ok("common_hanzi_for_ai_text", cm == "", cm)
	var nm: String = font.get_font_name()
	ok("renamed_per_ofl", not nm.contains("LXGW") and not nm.contains("霞鹜"), nm)
	print("V27_FONT_SUMMARY %d / %d" % [n - fails, n])
	if fails == 0:
		print("V27_FONT_ALL_PASS")
	quit(0 if fails == 0 else 1)
