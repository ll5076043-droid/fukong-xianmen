class_name DayClock
extends RefCounted
## v75：玩家看到的「一天」= 6 分钟（宗主 2026-12-18 定：方案 A）。
## 内部模拟仍按 90 秒一个「模拟日」推进（与 three.js 对照一致，所有规则、产出、节奏不变），
## 显示层把 K 个模拟日折成 1 个可见日：太阳、时辰、第几日、各种「N 日」时长都按可见日来写。
## 1 个模拟日 = 1/4 可见日 = 3 个时辰。JS_COMPAT（三.js 对照测试）下 K = 1，文字与旧版逐字相同。

const SIM_DAY_SEC := 90.0
const DAY_SEC := 360.0
const START := 1.3          # 开局：宗门第 1 日 + t 0.30（午后），九州 W.d 同起点


static func k() -> int:
	return 1 if WorldExtended.JS_COMPAT else int(DAY_SEC / SIM_DAY_SEC)


## 模拟日（浮点，宗门 day + t 或九州 W.d）→ 可见日坐标 x：整数部分是第几日，小数部分是一天里的进度。
static func vx(sim_d: float) -> float:
	return (sim_d - START) / float(k()) + START


static func vday_f(sim_d: float) -> int:
	return int(floor(vx(sim_d)))


## 一天中的进度 0..1（0 = 卯时初 6 点，0.30 = 午后），给天空、时辰用。
static func frac(sim_d: float) -> float:
	var x := vx(sim_d)
	return x - floor(x)


## 宗门：day（整数）+ t（0..1）
static func sect_frac(S: Dictionary) -> float:
	return frac(float(S.get("day", 1)) + float(S.get("t", 0.3)))


static func sect_day(S: Dictionary) -> int:
	return vday_f(float(S.get("day", 1)) + float(S.get("t", 0.3)))


## 存下来的整数模拟日戳（编年史、历史、战事起始等）→ 可见第几日
static func vd(sim_day: Variant) -> int:
	var d := float(sim_day)
	if k() == 1:
		return int(d)
	return maxi(1, int(floor(vx(d + 0.5))))


## 一段模拟日时长 → 文字。K=1 时原样「N 日」/「N日」。
## 可见日：整日写「N 日」，半日写「N 日半」，不到一天写「N 个时辰」，其余「N 日 M 时辰」。
static func dur(sim_days: float, sp := " ") -> String:
	var kk := k()
	if kk == 1:
		return _num(sim_days) + sp + "日"
	var shi := int(round(sim_days * 12.0 / float(kk)))   # 总时辰数
	var dd := shi / 12
	var rem := shi % 12
	if dd == 0:
		return str(maxi(1, rem)) + sp + "个时辰"
	if rem == 0:
		return str(dd) + sp + "日"
	if rem == 6:
		return str(dd) + sp + "日半"
	return str(dd) + sp + "日" + sp + str(rem) + sp + "时辰"


## 中文数字版（「三日」「二十日」）：K=1 原样，否则同 dur 但用中文数字、无空格。
const CN := ["零", "一", "二", "三", "四", "五", "六", "七", "八", "九", "十", "十一", "十二"]


static func dur_cn(sim_days: float, orig: String) -> String:
	var kk := k()
	if kk == 1:
		return orig
	var shi := int(round(sim_days * 12.0 / float(kk)))
	var dd := shi / 12
	var rem := shi % 12
	if dd == 0:
		return _cn(maxi(1, rem)) + "个时辰"
	if rem == 0:
		return _cn(dd) + "日"
	if rem == 6:
		return _cn(dd) + "日半"
	return _cn(dd) + "日" + _cn(rem) + "个时辰"


static func _cn(n: int) -> String:
	if n >= 0 and n < CN.size():
		return ("两" if n == 2 else CN[n])
	if n < 100:
		var t := n / 10
		var o := n % 10
		return ("" if t == 1 else CN[t]) + "十" + ("" if o == 0 else CN[o])
	return str(n)


static func _num(v: float) -> String:
	return str(int(v)) if v == floor(v) else str(v)


## 按模拟日计数的「每日」上限，可见日里按比例放大（每日一次 → 每日 K 次），总节奏不变。
static func per_day(n: int) -> int:
	return n * k()


## 数据表里的「持续 6 日」「每 3 日」「20 日」这类时长（阿拉伯数字 + 日，前面不是「第」）→ 可见时长。
static var _re: RegEx


static func fix_text(s: String) -> String:
	if k() == 1 or s.find("日") < 0:
		return s
	if _re == null:
		_re = RegEx.new()
		_re.compile("(?<!第)(?<![0-9])(?<![0-9] )([0-9]+(?:\\.[0-9]+)?) ?日")
	var out := ""
	var last := 0
	for m in _re.search_all(s):
		var st := m.get_start()
		# 「第 12 日」带空格的情况
		if st >= 2 and s.substr(st - 2, 2) == "第 ":
			continue
		out += s.substr(last, st - last)
		var sp := " " if s.substr(m.get_end(1), 1) == " " else ""
		out += dur(float(m.get_string(1)), sp)
		last = m.get_end()
	return out + s.substr(last)
