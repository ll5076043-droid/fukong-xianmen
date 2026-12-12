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


static func clear() -> void:
	_items.clear()
