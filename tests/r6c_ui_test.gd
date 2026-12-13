extends SceneTree
## R6c：事务 / 九州 / 任务 / 坊市 页的数据格、卡片图标、头像选人、标题云纹
var fails := 0


func ok(c: bool, m: String) -> void:
	if c:
		print("OK ", m)
	else:
		fails += 1
		print("FAIL ", m)


func _init() -> void:
	run.call_deferred()


func _find(n: Node, nm: String) -> Node:
	return n.find_child(nm, true, false)


func run() -> void:
	SaveData.dir = "/tmp/r6c-ui/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	ok(UiTheme.tex("res://art/ui/frames/head_cloud.png") != null, "head cloud texture")
	for n in ["market", "alchemy", "war", "ally", "auction", "territory", "black", "contract", "explore", "mission", "compete", "siege"]:
		ok(UiTheme.icon(n) != null, "icon " + n)
	var main: Node = load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	await process_frame
	var ui: GameUI = main.ui
	var pages := {"operations": ["OpsStats", "AlchemyCard", "ExploreCard", "TeamGrid", "EdictBar"],
		"world": ["WorldStats", "RegionCard"],
		"missions": ["MissionStats", "DispatchCard", "DispatchWho"],
		"market": ["MarketStats", "TradeCard", "AuctionCard", "BlackCard"],
		"war": ["WarStats", "war_fold"],
		"expedition": ["ExpTeamCard", "TeamGrid"],
		"records": ["RecStats", "TourCard", "ScriptCard", "CodexBuildings", "SectAch"],
		"save": ["SaveNowCard", "SaveJsonCard", "Slot_1", "export_json", "slot_save1"]}
	for p in pages:
		ui.open_page(p)
		await process_frame
		var hd := _find(ui.content, "Heading")
		ok(hd != null and hd.get_node_or_null("CloudL") != null and hd.get_node_or_null("CloudR") != null, p + " heading has clouds")
		for k in pages[p]:
			ok(_find(ui.content, k) != null, p + " has " + k)
		var icons := ui.content.find_children("HeadIcon", "TextureRect", true, false)
		ok(icons.size() >= 1 or p == "war", p + " card head icons %d" % icons.size())
		for ic in icons:
			if (ic as TextureRect).texture == null:
				ok(false, p + " icon texture null")
	# 数据格内容
	ui.open_page("operations")
	await process_frame
	var st := ui.operations_stats()
	ok(st.size() == 6 and str(st[0][2]) != "", "operations stats rows")
	var ws := ui.world_stats()
	ok(ws.size() == 6, "world stats rows")
	# 探险头像卡：点勾选加入队伍
	var tg := _find(ui.content, "TeamGrid")
	var cb: CheckButton = null
	if tg != null:
		for c in tg.find_children("*", "CheckButton", true, false):
			if not (c as CheckButton).disabled:
				cb = c
				break
	ok(cb != null, "team checkbutton")
	if cb != null:
		cb.button_pressed = true
		await process_frame
		await process_frame
		ok(not ui.team.is_empty(), "team selected via portrait card")
	ok(_find(ui.content, "Portrait") != null, "team portraits shown")
	# 典籍不再用字体里没有的勾圈符号
	ui.open_page("records")
	await process_frame
	var bad := 0
	for l in ui.content.find_children("*", "Label", true, false):
		var t := (l as Label).text
		for g in ["✓", "○", "🕯", "🗡", "⚔"]:
			if t.find(g) >= 0:
				bad += 1
				print("GLYPH ", t)
	ok(bad == 0, "records has no missing glyphs (%d)" % bad)
	ui.open_page("war")
	await process_frame
	var bad2 := 0
	for l in ui.content.find_children("*", "Label", true, false):
		if (l as Label).text.find("⚔") >= 0: bad2 += 1
	ok(bad2 == 0, "war page has no sword glyph")
	ui.open_page("events")
	await process_frame
	ok(_find(ui.content, "Heading") != null, "events heading clouds")
	# 本版更新
	ok(GameUI.WHATS_NEW.find("四页换新") >= 0, "whats new text")
	main.queue_free()
	await process_frame
	if fails == 0:
		print("R6C_UI_ALL_PASS")
	else:
		print("R6C_UI_FAILS ", fails)
	quit(1 if fails else 0)
