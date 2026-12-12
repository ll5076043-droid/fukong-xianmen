extends SceneTree
var good:=0
var bad:=0
var main:Node
func check(label:String,condition:bool)->void:
	if condition:good+=1;print("PASS ",label)
	else:bad+=1;push_error("FAIL "+label)
func settle()->void:
	await process_frame
	await process_frame
func press(key:String)->void:
	var b:Button=main.ui.root.find_child(key,true,false)
	check("button_exists_"+key,b!=null and not b.disabled)
	if b!=null and not b.disabled:b.pressed.emit()
	await settle()
func _init()->void:
	call_deferred("run")
func run()->void:
	SaveData.dir="/tmp/ui-integration-2e/"
	DirAccess.make_dir_recursive_absolute(SaveData.dir)
	main=load("res://main.gd").new()
	root.add_child(main)
	await settle()
	main.runtime.running=false
	var r:GameRuntime=main.runtime
	var ui:GameUI=main.ui
	var s:Dictionary=r.state
	s["level"]=5;s["rep"]=6000
	s["res"]={"stone":50000.0,"wood":10000.0,"herb":3000.0,"pill":1000.0,"qi":1000.0}
	s["owned"]=[true,true,true,true,true]
	for seed in [.7,.8,.9]:s["disciples"].append(SaveData.make_disciple(seed))
	for page in GameUI.PAGES:
		ui.open_page(page)
		await settle()
		check("page_"+page,ui.content.get_child_count()>0 and ui.sheet.visible)
	ui.open_page("disciples")
	var count:int=s["disciples"].size()
	await press("cmd_recruit")
	check("recruit_mutates_state",s["disciples"].size()==count+1)
	var recruit_button:Button=ui.root.find_child("cmd_recruit",true,false)
	var point:=recruit_button.get_global_rect().get_center()
	var click:=InputEventMouseButton.new()
	click.position=point;click.global_position=point;click.button_index=MOUSE_BUTTON_LEFT;click.pressed=true
	root.push_input(click,true)
	var release:InputEventMouseButton=click.duplicate()
	release.pressed=false
	root.push_input(release,true)
	await settle()
	check("mouse_click_real_recruit",s["disciples"].size()==count+2)
	var placed:=ui.execute("place",{"kind":"field","x":-3,"z":0})
	await settle()
	check("place_real_action",placed["ok"])
	var field:Dictionary=s["buildings"][-1]
	ui.execute("upgrade",{"id":field["id"]})
	await settle()
	check("upgrade_real_action",field["lvl"]==2)
	main._cur.refresh_state()
	check("individual_building_mesh",main._cur.get_node_or_null("LiveSect/BuildingMesh_"+str(int(field["id"])))!=null)
	check("scene_building_count",main._cur.get_node("LiveSect").get_meta("building_count")==s["buildings"].size())
	ui.open_page("market")
	var quantity_box:SpinBox=ui.root.find_child("goods_quantity",true,false)
	quantity_box.value=11
	assert("当前数量 11" in ui.quote_label.text,"Quote updates on quantity change")
	quantity_box.value=10
	var herb:float=s["res"]["herb"]
	await press("trade_buy")
	check("market_buy",s["res"]["herb"]==herb+10)
	await press("trade_sell")
	check("market_sell",s["res"]["herb"]==herb)
	var ev:=r.world.queue_event("relic")
	ui.open_page("events")
	var gold:float=s["res"]["stone"]
	await press("cmd_event")
	check("event_choice_real",s["res"]["stone"]>gold and not r.world.W["evq"].has(ev))
	for id in ["ausp","wander","realm","merchant","beast"]:
		var payload:={"uid":900+good,"id":id,"gold":100,"n":s["disciples"].size()}
		r.sim.event_payloads.append(payload)
		ui.open_page("events")
		await press("cmd_sect_event")
		check("resolve_sect_"+id,not r.sim.event_payloads.has(payload))
	r.sim.spawn_orb()
	check("orb_payload",not r.sim.orb_payloads.is_empty())
	if not r.sim.orb_payloads.is_empty():
		var orb:Dictionary=r.sim.orb_payloads[0]
		var old_orbs:int=s["stats"]["orb"]
		ui.execute("orb",{"uid":orb["uid"]})
		check("orb_collect_real",s["stats"]["orb"]==old_orbs+1 and not r.sim.orb_payloads.has(orb))
	ui.team=[0,1]
	ui.open_page("expedition")
	await press("cmd_exp_start")
	check("expedition_started",r.world.exp_state()!=null)
	await press("cmd_exp_choose")
	check("expedition_progress",r.world.exp_state()["floor"]==2)
	ui.execute("exp_choose",{"mode":"retreat"})
	var dispatched:=ui.execute("dispatch",{"kind":"train","r":0,"options":{"seed":s["disciples"][0]["seed"]}})
	check("mission_dispatch",dispatched["ok"] and s["disciples"][0]["away"])
	main.go("map")
	await settle()
	main._cur.refresh_state()
	check("live_map_regions",main._cur.get_node("LiveWorld").get_node_or_null("Region_0")!=null)
	check("live_map_mission",main._cur.get_node("LiveWorld").get_meta("mission_count")==1)
	main._region_selected(2)
	check("map_region_selection",ui.page=="world" and ui.selected_region==2)
	main.go("sect")
	await settle()
	check("switch_keeps_runtime",is_same(r,main.runtime) and r.world.W["missions"].size()==1)
	main._building_selected(int(field["id"]))
	check("building_panel_selection",ui.page=="build" and ui.selected_kind=="field")
	ui.open_page("save")
	await press("export_json")
	var raw:String=ui.import_box.text
	check("export_button_json",SaveData.parse(raw)!=null)
	check("import_real",ui.execute("import",{"text":raw})["ok"])
	check("import_restores_departures",main.runtime.state["disciples"][0]["away"])
	var before: String = main.runtime.export_game()
	check("bad_import_rejected",not ui.execute("import",{"text":"not json"})["ok"] and main.runtime.export_game().length()==before.length())
	ui.open_page("build")
	await settle()
	var demolish:Button=ui.root.find_child("cmd_demolish",true,false)
	if demolish!=null:
		demolish.pressed.emit()
		check("destructive_confirmation",ui.confirmation.visible)
		ui.confirmation.hide()
	ui.close()
	check("sheet_close",not ui.sheet.visible)
	ui.open_page("overview")
	if "--capture" in OS.get_cmdline_user_args():
		for size in [Vector2i(720,1280),Vector2i(1280,720)]:
			root.size=size
			await settle()
			for page in ["overview","build","world","events"]:
				ui.open_page(page)
				await settle()
				await RenderingServer.frame_post_draw
				root.get_texture().get_image().save_png(OS.get_environment("HOME")+"/mcp_out/2e_"+page+"_"+str(size.x)+".png")
		for which in ["sect","map"]:
			main.go(which)
			ui.close()
			for i in 8:await process_frame
			await RenderingServer.frame_post_draw
			print("RENDER_STATS ",which," draw=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_DRAW_CALLS_IN_FRAME)," objects=",root.get_render_info(Viewport.RENDER_INFO_TYPE_VISIBLE,Viewport.RENDER_INFO_OBJECTS_IN_FRAME))
			root.get_texture().get_image().save_png(OS.get_environment("HOME")+"/mcp_out/2e_scene_"+which+".png")
	print("UI_INTEGRATION_SUMMARY ",good," PASS ",bad," FAIL")
	for file in DirAccess.get_files_at(SaveData.dir):DirAccess.remove_absolute(SaveData.dir+file)
	DirAccess.remove_absolute(SaveData.dir)
	AudioKit.quit_tree(self, 1 if bad else 0)
