class_name Prof
extends RefCounted
## v56 卡顿定位：各模块每帧耗时（微秒）累加，一帧慢于 SLOW_MS 时记下最耗时的几项。
## 只在性能浮窗打开（或环境变量 FUKONG_PROF=1）时计时，平时 add() 直接返回。

const SLOW_MS := 45.0
static var on := false
static var cur: Dictionary = {}
static var last_slow := ""
static var slow_n := 0
static var totals: Dictionary = {}   # 名字 -> 累计微秒（测试 / 统计用）
static var frames := 0
static var maxes: Dictionary = {}   # 名字 -> 单帧最大微秒
static var _logged := 0
static var _last_us := 0


static func t0() -> int:
	return Time.get_ticks_usec() if on else 0


static func add(n: String, start: int) -> void:
	if not on or start == 0:
		return
	var us := Time.get_ticks_usec() - start
	cur[n] = int(cur.get(n, 0)) + us
	totals[n] = int(totals.get(n, 0)) + us


static func top(d: Dictionary, k: int) -> Array:
	var ks: Array = d.keys()
	ks.sort_custom(func(a, b): return int(d[a]) > int(d[b]))
	return ks.slice(0, k)


## 每帧末尾由 PerfHud 调用
## 帧长取两次 end_frame 之间的真实时间（= 上一帧的渲染 + 这一帧的脚本），比 delta 更贴近卡在哪
static func end_frame(_delta_ms: float) -> void:
	var now := Time.get_ticks_usec()
	var frame_ms := float(now - _last_us) / 1000.0 if _last_us > 0 else 0.0
	_last_us = now
	if not on:
		cur.clear()
		return
	frames += 1
	for n in cur:
		maxes[n] = maxi(int(maxes.get(n, 0)), int(cur[n]))
	if frame_ms > SLOW_MS:
		slow_n += 1
		var script_ms := 0.0
		for n in cur:
			script_ms += float(cur[n]) / 1000.0
		var parts: Array = []
		for n in top(cur, 3):
			parts.append("%s %.0f" % [n, float(cur[n]) / 1000.0])
		var rest := frame_ms - script_ms
		if rest > script_ms:
			parts.push_front("渲染/编译 %.0f" % rest)
		last_slow = "%.0f ms：%s" % [frame_ms, "，".join(parts)]
		if _logged < 40:
			_logged += 1
			ErrorLog.push("卡顿", last_slow)
	cur.clear()
