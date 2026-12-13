class_name ErrorLog
extends RefCounted
## 4d 本地错误环形日志：内存 ring buffer（上限200条），一键复制。
## 覆盖：动作执行失败、HTTP 失败、存档写入/导入失败（引擎底层 stderr 不在此列，见报告）。

const CAP := 200
static var _items: Array = []


static func push(source: String, msg: String) -> void:
	_items.append("[%s] [%s] %s" % [Time.get_time_string_from_system(), source, msg])
	while _items.size() > CAP:
		_items.pop_front()


static func size() -> int:
	return _items.size()


static func entries() -> Array:
	return _items.duplicate()


static func tail(n: int) -> String:
	var start := maxi(0, _items.size() - n)
	return "\n".join(_items.slice(start))


static func text() -> String:
	return "\n".join(_items)


## v49：再附上引擎自己的日志（user://logs/godot.log，开启了文件日志）里的报错行，能看到日志装好之前的脚本编译错误。
static func full_text() -> String:
	var out := text()
	var f := FileAccess.open("user://logs/godot.log", FileAccess.READ)
	if f == null:
		return out + "\n--- godot.log 不存在 ---"
	var lines: Array = []
	var take_next := false
	while not f.eof_reached() and lines.size() < 120:
		var l := f.get_line()
		var hit := l.contains("ERROR") or l.contains("SCRIPT") or l.contains("Parse")
		if hit or take_next:
			lines.append(l.substr(0, 220))
		take_next = hit
	return out + "\n--- godot.log ---\n" + "\n".join(lines)


## v50：去重后的摘要（去掉时间戳，同样的报错合成一行带次数），自检和引擎日志行排前面，直接显示在设置里。
static func summary(max_lines := 30) -> String:
	var order: Array = []
	var cnt := {}
	var src: Array = full_text().split("\n")
	for raw in src:
		var l: String = str(raw)
		if l.begins_with("["):
			var k := l.find("] ")
			if k > 0 and k < 12:
				l = l.substr(k + 2)
		l = l.strip_edges()
		if l == "" or l.begins_with("at:"):
			continue
		if not cnt.has(l):
			cnt[l] = 0
			order.append(l)
		cnt[l] = int(cnt[l]) + 1
	var pri: Array = []
	var rest: Array = []
	for l in order:
		var ls: String = str(l)
		var line := ls if int(cnt[ls]) == 1 else "%s ×%d" % [ls, int(cnt[ls])]
		if ls.contains("probe") or ls.contains("SCRIPT") or ls.contains("Parse") or ls.contains(".gd"):
			pri.append(line)
		else:
			rest.append(line)
	var all: Array = pri + rest
	return "\n".join(all.slice(0, max_lines))


static func clear() -> void:
	_items.clear()
