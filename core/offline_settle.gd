class_name OfflineSettle
extends RefCounted
## 任务4-1：离线推进与「你不在时」摘要。
## 规则（交付书四-1）：按真实时长折算（≥1 小时 = 1 个游戏日，封顶 3 天）；用与在线
## 完全相同的 step/frame 循环推进——事件照常生成、留待玩家回来处理；全程本机规则，
## 不触碰云端。摘要从推进前后的真实差值生成，天然与实际变化一致。
## 结算后立即落盘（刷新 savedAt），杜绝同段离线时长被重复结算。

const HOUR_MSEC := 3600000
const MAX_DAYS := 3


## rt: GameRuntime（sim/world/state 已就绪）。saved_at_msec: 存档里的 savedAt。
## 返回 {} 表示无需结算（无 savedAt / 离线不足 1 小时）。
static func settle(rt, saved_at_msec: int) -> Dictionary:
	if saved_at_msec <= 0:
		return {}
	var away := Time.get_unix_time_from_system() * 1000.0 - float(saved_at_msec)
	if away < float(HOUR_MSEC):
		return {}
	var days: int = mini(MAX_DAYS, int(away / float(HOUR_MSEC)))
	if days <= 0:
		return {}
	# ---- 推进前快照 ----
	var res_before: Dictionary = rt.state["res"].duplicate()
	var rep_before: float = float(rt.state["rep"])
	var sect_day_before := int(rt.state["day"])
	var world_day_before: int = rt.world.day()
	var chron_len_before: int = rt.world.W["chron"].size()
	var missions_before: int = rt.world.W["missions"].size()
	# ---- 与在线相同的循环（速度1：90 次 step = 1 个宗门日；frame 同速率推进九州）----
	# 双目标推进：宗门日与九州日都恰好 +days（各自距目标 ≤ days×90 步）。
	var sect_target := sect_day_before + days
	var world_target := world_day_before + days
	var guard := days * 90 + 10
	while guard > 0 and (int(rt.state["day"]) < sect_target or rt.world.day() < world_target):
		guard -= 1
		rt.sim.step()
		rt.world.frame(1.0, 1.0)
	# ---- 摘要 = 真实差值 ----
	var chron_new: Array = []
	var chron_after: Array = rt.world.W["chron"]
	if chron_after.size() > chron_len_before:
		chron_new = chron_after.slice(chron_len_before)
	else:
		# 编年史封顶（150）裁掉了头部时，按天数回退兜底
		for e in chron_after:
			if int(e.get("d", 0)) > world_day_before:
				chron_new.append(e)
	var res_delta := {}
	for k in ["stone", "wood", "pill", "qi", "herb"]:
		var b: float = float(res_before.get(k, 0.0))
		var a: float = float(rt.state["res"].get(k, 0.0))
		if absf(a - b) >= 0.001:
			res_delta[k] = a - b
	var summary := {
		"days": days,
		"away_hours": int(away / float(HOUR_MSEC)),
		"res_delta": res_delta,
		"rep_delta": float(rt.state["rep"]) - rep_before,
		"sect_day_before": sect_day_before,
		"sect_day_after": int(rt.state["day"]),
		"world_day_before": world_day_before,
		"world_day_after": rt.world.day(),
		"chron_new": chron_new,
		"missions_before": missions_before,
		"missions_after": rt.world.W["missions"].size(),
	}
	# 立即落盘：刷新 savedAt，离线收益只结算一次
	rt.save_game()
	return summary
