class_name WorldState
extends RefCounted
## 2d.1: pure world state construction/validation, mirrored from v6.9.6.
## Does not write save files or replace SaveData._world automatically.
var S: Dictionary
var data: Dictionary
var rng: Mulberry32
var rng_n := 0
func _init(state: Dictionary, seed: int, defs: Dictionary = {}) -> void:
	S = state
	data = defs if not defs.is_empty() else JSON.parse_string(FileAccess.get_file_as_string("res://data/world_data.json"))
	rng = Mulberry32.new(seed)
func rnd() -> float:
	rng_n += 1
	return rng.next()
func ri(a: int, b: int) -> int:
	return a + int(floor(rnd() * (b - a + 1)))
static func truth(v: Variant) -> bool:
	if v == null:
		return false
	if v is bool:
		return v
	if v is int or v is float:
		return v != 0 and not is_nan(float(v))
	if v is String:
		return not v.is_empty()
	return true
static func number(v: Variant) -> float:
	if v == null:
		return 0.0
	if v is bool:
		return 1.0 if v else 0.0
	if v is int or v is float:
		return float(v)
	if v is String:
		var t: String = v.strip_edges()
		return 0.0 if t.is_empty() else (t.to_float() if t.is_valid_float() else NAN)
	return NAN
static func jround(v: float) -> int:
	return int(floor(v + 0.5))
func eq_stock(region: int, good: String) -> float:
	var r: Dictionary = data["REG"][region]
	return 100.0 * (1.9 if good in r["prod"] else 1.0) * (0.5 if good in r["dem"] else 1.0)
static func new_ai(day: float) -> Dictionary:
	return {"persona": "wuqing", "td": {"last": floor(day), "n": 0, "fail": 0}, "reports": [], "npc": {}, "annals": [], "sg": {"last": floor(day), "n": 0, "ci": 0}}
func new_world() -> Dictionary:
	var d0: float = (S.get("day", 1) if truth(S.get("day")) else 1) + (S.get("t", 0) if truth(S.get("t")) else 0)
	var w := {"v": 1, "d": d0, "acc": 0, "tickN": 0, "regions": [], "fac": [], "wars": [], "treaties": [], "contracts": [], "missions": [], "evq": [], "chain": [], "karma": 0, "tension": 0,
		"nextEv": d0 + 2.5, "lastDay": floor(d0), "auc": {"next": floor(d0) + 6, "cur": null}, "chron": [], "alog": [], "inv": {}, "stats": {"trades": 0, "profit": 0, "events": 0, "auctions": 0, "missions": 0},
		"buffs": {"cult": 0, "def": 0, "tmp": []}, "nid": 1, "offers": [], "fortune": 0, "lastStone": S["res"]["stone"], "provider": "llm", "ai": new_ai(d0)}
	for g in data["GK"]:
		if not data["GOODS"][g].get("res", false):
			w["inv"][g] = 0
	for r in data["REG"]:
		var owner: Variant = "P" if r.get("home", false) else -1
		for f in data["FAC"]:
			if f["home"] == r["id"]:
				owner = f["id"]
		var stock := {}
		var shock := {}
		for g in data["GK"]:
			stock[g] = jround(eq_stock(int(r["id"]), g) * (0.85 + rnd() * 0.3))
			shock[g] = 1
		w["regions"].append({"id": r["id"], "own": owner, "pros": 50 + ri(-8, 8), "stock": stock, "shock": shock, "shockT": 0, "war": 0, "dis": "", "disT": 0})
	for f in data["FAC"]:
		var rel := {}
		for other in data["FAC"]:
			if other["id"] != f["id"]:
				rel[str(int(other["id"]))] = data["CAMP_REL"][f["camp"]][other["camp"]] + ri(-10, 10)
		rel["P"] = data["PREL0"][f["camp"]] + ri(-5, 5)
		w["fac"].append({"id": f["id"], "pow": f["pow"], "wealth": f["wealth"], "alive": true, "rel": rel, "weary": 0})
	return w

func sanitize(raw: Variant) -> Variant:
	if not raw is Dictionary:
		return null
	var version: Variant = raw.get("v")
	if not (version is int or version is float) or version != 1:
		return null
	if not raw.get("fac") is Array or raw["fac"].size() != data["FAC"].size() or not raw.get("regions") is Array or raw["regions"].size() != data["REG"].size():
		return null
	# Pure copy: failed validation must never partially mutate the caller's save.
	var w: Dictionary = raw.duplicate(true)
	var n := new_world()
	for k in n:
		if not w.has(k):
			w[k] = n[k]
	for k in ["wars", "treaties", "contracts", "missions", "evq", "chain", "chron", "alog", "offers"]:
		if not w[k] is Array:
			w[k] = []
	if not (w["d"] is int or w["d"] is float) or not is_finite(float(w["d"])):
		w["d"] = n["d"]
	for i in w["regions"].size():
		if not w["regions"][i] is Dictionary:
			return null
		var r: Dictionary = w["regions"][i]
		for k in ["stock", "shock"]:
			if not truth(r.get(k)):
				r[k] = n["regions"][i][k]
			if not r[k] is Dictionary:
				return null
		for g in data["GK"]:
			if not number(r["stock"].get(g, NAN)) > 0:
				r["stock"][g] = eq_stock(i, g)
			if not number(r["shock"].get(g, NAN)) > 0:
				r["shock"][g] = 1
	for i in w["fac"].size():
		if not w["fac"][i] is Dictionary:
			return null
		var f: Dictionary = w["fac"][i]
		if not truth(f.get("rel")):
			f["rel"] = n["fac"][i]["rel"]
		if not f["rel"] is Dictionary:
			return null
		if f["rel"].get("P") == null:
			f["rel"]["P"] = 0
		for k in ["pow", "wealth"]:
			if not number(f.get(k, NAN)) >= 0:
				f[k] = data["FAC"][i][k]
	for k in ["buffs", "inv"]:
		if not truth(w[k]) or not (w[k] is Dictionary or w[k] is Array):
			w[k] = n[k]
		if not w[k] is Dictionary:
			return null
	if not w["buffs"].get("tmp") is Array:
		w["buffs"]["tmp"] = []
	for k in ["auc", "stats"]:
		if not truth(w[k]):
			w[k] = n[k]
	w["provider"] = "llm"
	if not w["ai"] is Dictionary:
		w["ai"] = n["ai"]
	var a: Dictionary = w["ai"]
	if not a.get("persona") in ["wuqing", "jieshu", "cibei"]:
		a["persona"] = "wuqing"
	for k in ["td", "sg"]:
		if not truth(a.get(k)) or not (a[k] is Dictionary or a[k] is Array):
			a[k] = n["ai"][k]
	for k in ["reports", "annals"]:
		if not a.get(k) is Array:
			a[k] = []
	if not a.get("npc") is Dictionary:
		a["npc"] = {}
	a["reports"] = a["reports"].slice(maxi(0, a["reports"].size() - 12))
	a["annals"] = a["annals"].slice(maxi(0, a["annals"].size() - 24))
	return w
