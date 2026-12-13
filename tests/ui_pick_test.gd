extends SceneTree
var main:Node
func _init()->void:call_deferred("run")
func click(point:Vector2)->void:
	var down:=InputEventMouseButton.new()
	down.position=point;down.global_position=point;down.button_index=MOUSE_BUTTON_LEFT;down.pressed=true
	if main.ui.hud!=null:main.ui.hud.side.visible=false  # v48：无头窗口里侧栏落在画面中间，点击测的是 3D 拾取，先藏侧栏
	root.push_input(down,true)
	var up:InputEventMouseButton=down.duplicate()
	up.pressed=false
	root.push_input(up,true)
	await process_frame
	await process_frame
func run()->void:
	SaveData.dir="/tmp/ui-pick-2e/"
	main=load("res://main.gd").new()
	root.add_child(main)
	await process_frame
	main.runtime.running=false
	main.ui.close()
	var sect:Node=main._cur
	var id:int=int(main.runtime.state["buildings"][0]["id"])
	var camera:Camera3D=root.get_camera_3d()
	await click(camera.unproject_position(sect._points[id]))
	# R1：点建筑先弹场景菜单，“详情”再进建造页
	assert(sect.interact.selected_id==id and sect.interact.menu.visible,"Building screen hit")
	sect.interact._menu_action("detail")
	assert(main.ui.page=="build" and main.ui.focused_building==id,"Building detail")
	print("PASS building_screen_hit")
	main.ui.close()
	main.runtime.sim.spawn_orb()
	sect.refresh_state()
	await process_frame
	var orb_id:int=int(sect._orb_points.keys()[0])
	var before:int=main.runtime.state["stats"]["orb"]
	await click(camera.unproject_position(sect._orb_points[orb_id]))
	assert(main.runtime.state["stats"]["orb"]==before+1,"Orb screen hit")
	print("PASS orb_screen_hit")
	main.go("map")
	await process_frame
	await process_frame
	main.ui.close()
	camera=root.get_camera_3d()
	await click(camera.unproject_position(main._cur._tags[0][1]))
	assert(main.ui.page=="world" and main.ui.selected_region==4,"Region screen hit")
	print("PASS region_screen_hit")
	main._notification(Node.NOTIFICATION_WM_GO_BACK_REQUEST)
	assert(not main.ui.sheet.visible,"Back closes panel")
	print("PASS native_back_closes_panel")
	print("UI_PICK_ALL_PASS 4")
	AudioKit.quit_tree(self)
