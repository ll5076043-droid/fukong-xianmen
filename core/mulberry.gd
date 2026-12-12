class_name Mulberry32
extends RefCounted
## 与 game.js 的 mulberry32 逐位一致的随机数（32 位整数运算），供 JS/GDScript 数值对照。

var a: int


func _init(seed: int) -> void:
	a = seed & 0xFFFFFFFF


static func _imul(x: int, y: int) -> int:
	return ((x & 0xFFFFFFFF) * (y & 0xFFFFFFFF)) & 0xFFFFFFFF


func next() -> float:
	a = (a + 0x6D2B79F5) & 0xFFFFFFFF
	var t := _imul(a ^ (a >> 15), 1 | a)
	t = ((t + _imul(t ^ (t >> 7), 61 | t)) & 0xFFFFFFFF) ^ t
	return float((t ^ (t >> 14)) & 0xFFFFFFFF) / 4294967296.0
