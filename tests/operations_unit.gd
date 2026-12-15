extends SceneTree
var good := 0
var bad := 0
var s: Dictionary
var sim: SectSim
var act: SectActions
func ok(label: String, value: bool) -> void:
	if value:
		good += 1
		print("PASS ", label)
	else:
		bad += 1
		push_error("FAIL " + label)
func fresh() -> void:
	s = SaveData.new_state()
	s["level"] = 5
	s["res"] = {"stone": 50000.0, "wood": 50000.0, "qi": 50000.0, "herb": 50000.0, "pill": 50000.0}
	s["owned"] = [true, true, false, true, true]
	for seed in [0.1, 0.2, 0.3, 0.4]:
		var d := SaveData.make_disciple(seed)
		d["rank"] = 2
		s["disciples"].append(d)
	s["_tide"] = {"on": 0, "t": 0, "next": 150}
	s["_tideMul"] = 1.0
	s["_orbs"] = 0
	sim = SectSim.new(s, 7, SectSim.load_data())
	act = SectActions.new(s, sim.rnd)
	act.bind_simulator(sim)
func untouched(before: Dictionary) -> bool:
	return s == before and sim.rng_n == 0
func _init() -> void:
	WorldExtended.JS_COMPAT = true  # v64：对拍 three.js 用旧规则
	fresh()
	var before := s.duplicate(true)
	ok("lord_invalid_index", not act.assign_lord(-1, 0) and untouched(before))
	ok("lord_invalid_island", not act.assign_lord(0, 99) and untouched(before))
	ok("lord_unowned", not act.assign_lord(0, 2) and untouched(before))
	ok("lord_assign", act.assign_lord(0, 1) and s["disciples"][0]["peak"] == 1)
	ok("lord_replace", act.assign_lord(1, 1) and s["disciples"][0]["peak"] == -1 and s["disciples"][1]["peak"] == 1)
	ok("lord_resign", act.assign_lord(1, -1) and s["disciples"][1]["peak"] == -1)
	fresh()
	before = s.duplicate(true)
	for team in [[], [-1], [99], [0, 0], [0, 1, 2, 3]]:
		ok("explore_invalid_" + str(team), not act.explore(team) and untouched(before))
	s["disciples"][0]["secl"] = 1
	before = s.duplicate(true)
	ok("explore_secluded", not act.explore([0]) and untouched(before))
	s["disciples"][0]["secl"] = 0
	s["disciples"][0]["away"] = true
	before = s.duplicate(true)
	ok("explore_away", not act.explore([0]) and untouched(before))
	fresh()
	ok("explore_start", act.explore([0, 1, 2]) and s["exp"]["t"] == 60 and s["disciples"][0]["job"] == "away")
	before = s.duplicate(true)
	ok("explore_busy", not act.explore([3]) and untouched(before))
	for i in 59:
		sim.exploration_tick()
	ok("explore_not_early", s["exp"] != null and s["exp"]["t"] == 1 and s["stats"]["exp"] == 0)
	sim.exploration_tick()
	ok("explore_exactly_sixty", s["exp"] == null and s["stats"]["exp"] == 1 and not s["disciples"][0]["away"])
	before = s.duplicate(true)
	sim.exploration_tick()
	ok("explore_no_double_reward", s == before)
	fresh()
	before = s.duplicate(true)
	ok("place_unknown", act.place("not_a_building", 0, 0).is_empty() and untouched(before))
	ok("place_outside", act.place("field", 999, 999).is_empty() and untouched(before))
	var p: Vector2i = sim.isl_tiles[0][0]
	var b := act.place("field", p.x, p.y)
	ok("place_success", not b.is_empty() and s["stats"]["built"] == 1 and s["nextId"] == 2)
	before = s.duplicate(true)
	ok("place_occupied", act.place("field", p.x, p.y).is_empty() and untouched(before))
	ok("upgrade_levels", act.upgrade_building(1) == "" and s["buildings"][0]["lvl"] == 2)
	var resources: Dictionary = s["res"].duplicate(true)
	ok("demo_refund_base_not_upgrade", act.demolish(1) and s["res"]["stone"] == resources["stone"] + 15)
	before = s.duplicate(true)
	ok("demo_twice", not act.demolish(1) and s == before)
	fresh()
	ok("commission_without_merit", act.commissions().is_empty())
	ok("commission_invalid_delivery", not act.complete_commission(-1))
	p = sim.isl_tiles[0][0]
	b = act.place("merit", p.x, p.y)
	var list := act.commissions()
	ok("commission_three", list.size() == 3)
	var first := list.duplicate(true)
	ok("commission_same_day_stable", act.commissions() == first)
	var q: Dictionary = list[0]
	s["res"][q["k"]] = q["a"] - 1
	before = s.duplicate(true)
	ok("commission_insufficient_atomic", not act.complete_commission(0) and s == before)
	s["res"][q["k"]] = q["a"]
	ok("commission_exact_pay", act.complete_commission(0) and q["done"] and s["stats"]["comm"] == 1)
	before = s.duplicate(true)
	ok("commission_no_double_pay", not act.complete_commission(0) and s == before)
	s["day"] += 2
	ok("commission_before_refresh", act.commissions() == list)
	s["day"] += 1
	act.commissions()
	ok("commission_day3_refresh", s["sc"]["comm"]["day"] == s["day"] and not s["sc"]["comm"]["list"][0]["done"])
	fresh()
	for d in s["disciples"]:
		d["realm"] = 0
		d["xp"] = 0
		d["comp"] = 0
		d["bone"] = 0
		d["rank"] = 0
	act.random_source = func(): return 0.5
	ok("big_stable_tie_winner", act.competition() and s["disciples"][0]["rank"] == 1 and s["disciples"][1]["rank"] == 0)
	before = s.duplicate(true)
	ok("big_cooldown_atomic", not act.competition() and s == before)
	ok("big_top3_and_consolation", is_equal_approx(s["disciples"][0]["xp"], 4.8) and is_equal_approx(s["disciples"][3]["xp"], 0.6))
	ok("big_rep", s["rep"] == 265)
	print("OPERATIONS_UNIT_SUMMARY ", good, "/", good + bad)
	quit(1 if bad else 0)
