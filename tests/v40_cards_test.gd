extends SceneTree
## v40：九州 / 任务 / 坊市 / 设置四页改为卡片
var fails := 0


func ok(c: bool, n: String) -> void:
	print(("PASS " if c else "FAIL ") + n)
	if not c:
		fails += 1


func find_all(n: Node, pat: String, out: Array) -> void:
	if n.name.begins_with(pat):
		out.append(n)
	for c in n.get_children():
		find_all(c, pat, out)


func count(n: Node, pat: String) -> int:
	var a: Array = []
	find_all(n, pat, a)
	return a.size()


func _initialize() -> void:
	call_deferred("run")


func run() -> void:
	SaveData.dir = "/tmp/v40-cards/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	var rt: GameRuntime = main.runtime
	ok(rt.import_game(FileAccess.get_file_as_string("res://tests/scen/s2_full.json")), "import")
	rt.running = false
	main.go("sect")
	for i in 3:
		await process_frame
	var ui: GameUI = main.ui
	var before: String = JSON.stringify(ui.runtime.state.get("res", {}))
	ui.open_page("world")
	await process_frame
	ok(count(ui.content, "RegionCard") == 1, "world_region_card")
	ok(count(ui.content, "Faction_") == ui.runtime.world.W["fac"].size(), "world_faction_cards")
	var grids: Array = []
	find_all(ui.content, "ChoiceGrid", grids)
	ok(ui.content is VBoxContainer, "content_restored_world")
	ui.open_page("missions")
	await process_frame
	ok(count(ui.content, "DispatchCard") == 1, "missions_dispatch_card")
	ok(ui.content is VBoxContainer, "content_restored_missions")
	ui.open_page("market")
	await process_frame
	ok(count(ui.content, "TradeCard") == 1, "market_trade_card")
	ok(count(ui.content, "AuctionCard") == 1, "market_auction_card")
	ok(count(ui.content, "BlackCard") == 1, "market_black_card")
	ok(ui.content.find_child("trade_buy", true, false) != null, "trade_buy_kept")
	ui.open_page("settings")
	await process_frame
	for k in ["SoundCard", "GfxCard", "ReadCard", "LogCard", "AboutCard"]:
		ok(count(ui.content, k) == 1, "settings_" + k)
	ok(ui.content.find_child("fps_cap", true, false) != null, "fps_cap_kept")
	ok(ui.content.find_child("copy_errlog", true, false) != null, "copy_errlog_kept")
	var cb := CheckBox.new()
	ui.content.add_child(cb)
	await process_frame
	ok(cb.get_theme_icon("unchecked") != null and cb.get_theme_icon("unchecked").get_width() == 24, "checkbox_icon_visible")
	cb.queue_free()
	ok(JSON.stringify(ui.runtime.state.get("res", {})) == before, "pages_dont_change_state")
	ui._content_stack.push_back(ui.content)
	ui.open_page("world")
	await process_frame
	ok(ui._content_stack.is_empty() and ui.content is VBoxContainer, "stack_reset_on_render")
	print("V40_CARDS_ALL_PASS" if fails == 0 else "V40_CARDS_FAIL %d" % fails)
	quit(0 if fails == 0 else 1)
