extends RefCounted

func shot(game,id):
	for i in 5: await game.get_tree().process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var image=game.get_viewport().get_texture().get_image()
		var folder="user://qa/" if OS.has_feature("template") else "res://.local/"
		image.save_png(ProjectSettings.globalize_path(folder+id+".png"))

func pick(game,id):
	game.ui.action(id)
	while game.pending!="":
		await game.get_tree().process_frame
	if game.mounted!=id or game.core.vehicle()!=id:
		push_error("vehicle selection ",id)
		game.get_tree().quit(5)
		return
	for motor in game.bay.get_children():
		var top=game.bay.position.y+motor.get_aabb().end.y
		var height=game.panels[4].position.y
		if top>height or top<height-.4:
			push_error("Engine outside bay ",id," ",motor.name," ",top)
			game.get_tree().quit(12)
			return
	print("QA model ",game.mounted," engine ",game.core.engine_id()," paint ",game.color_index)

func run(game):
	var prefix="phone-" if game.ui.mobile else "pc-"
	var ui=game.ui
	if game.core.enabled("language"): ui.action("language")
	if game.core.enabled("motion"):ui.action("motion")
	await pick(game,"muscle68")
	await shot(game,prefix+"home")
	ui.action("garage")
	await pick(game,"saloon68")
	if not ui.mobile:
		ui.filter_cars("Volna")
		if ui.model_buttons["muscle68"].visible or not ui.model_buttons["saloon68"].visible:
			game.get_tree().quit(6)
			return
		ui.filter_cars("")
		if ui.empty_label.visible or ui.model_buttons.values().any(func(b):return not b.visible):
			game.get_tree().quit(10)
			return
	ui.action("paint")
	var paint=game.color_index
	await shot(game,prefix+"garage")
	ui.action("plates")
	ui.action("plate-ru")
	print("QA plate layout ",ui.w," x ",ui.h," region ",ui.region_input.get_global_rect()," apply ",ui.apply_button.get_global_rect())
	if ui.w<480 or ui.h<240 or ui.apply_button.get_global_rect().intersects(ui.region_input.get_global_rect()):
		game.get_tree().quit(18)
		return
	ui.serial_input.text="A777AA"
	ui.region_input.text="716"
	ui.refresh_plate()
	await game.get_tree().create_timer(.5).timeout
	await shot(game,prefix+"plate-ru")
	ui.serial_input.text="B000OP"
	ui.refresh_plate()
	if not ui.apply_button.disabled:
		game.get_tree().quit(13)
		return
	ui.action("plate-jp")
	ui.action("region-code")
	await shot(game,prefix+"plate-jp")
	ui.action("equip")
	if game.core.registration()[2]!="横浜":
		game.get_tree().quit(14)
		return
	ui.action("plates")
	ui.action("plate-gold")
	ui.back()
	if game.core.registration()[0]!="1":
		game.get_tree().quit(15)
		return
	ui.action("inspect")
	ui.action("panel-1")
	await game.get_tree().process_frame
	await game.get_tree().process_frame
	print("QA hinge ",game.panels[1].rotation.y)
	ui.action("panel-3")
	await game.get_tree().create_timer(.4).timeout
	if game.panels[1].rotation.y<.95 or game.panels[3].rotation.y<.95 or game.panels[0].rotation.y!=0.:
		game.get_tree().quit(7)
		return
	await shot(game,prefix+"inspect")
	ui.action("panel-5")
	await game.get_tree().create_timer(.35).timeout
	if game.panels[5].rotation.x>-.95:
		game.get_tree().quit(11)
		return
	ui.action("panel-5")
	ui.action("panel-4")
	ui.action("six")
	var mass=game.core.specs().z
	ui.action("v8")
	game.core.revving(true)
	await game.get_tree().create_timer(.65).timeout
	await shot(game,prefix+"engine")
	if game.core.specs().z==mass or not game.motor.visible or game.motor.name!="v8" or game.panels[4].rotation.x<1.:
		game.get_tree().quit(8)
		return
	ui.back()
	ui.back()
	await pick(game,"roadster66")
	await shot(game,prefix+"roadster")
	ui.action("engine")
	ui.action("sport")
	await game.get_tree().create_timer(.5).timeout
	await shot(game,prefix+"sport")
	ui.back()
	ui.back()
	await pick(game,"saloon68")
	if game.color_index!=paint or game.core.engine_id()!="v8" or game.core.registration()[2]!="横浜":
		game.get_tree().quit(9)
		return
	ui.back()
	ui.action("settings")
	ui.action("handling")
	var assist=game.core.enabled("abs")
	ui.action("abs")
	if game.core.enabled("abs")==assist:
		game.get_tree().quit(16)
		return
	ui.action("abs")
	await shot(game,prefix+"handling")
	ui.action("system")
	await shot(game,prefix+"system")
	ui.action("graphics")
	ui.action("language")
	await shot(game,prefix+"settings")
	ui.back()
	for japan in [false,true]:
		ui.action("drive")
		ui.action("tokyo" if japan else "kama")
		if japan: ui.action("night")
		await shot(game,prefix+"world")
		ui.action("drive")
		if ui.mobile:
			ui.touch("reverse",true)
			await game.get_tree().create_timer(.38).timeout
			if ui.gear.text!=game.core.label("gear-r"):
				game.get_tree().quit(17)
				return
			ui.touch("reverse",false)
			game.core.recover()
		game.core.control(0.,1.,false)
		await game.get_tree().create_timer(.75).timeout
		await shot(game,prefix+("tokyo" if japan else "kama"))
		print("QA speed ",ui.speed.text," street ",ui.street.text," lines ",ui.roads.roads.size())
		if int(ui.speed.text)<=0 or ui.street.text.is_empty() or ui.roads.roads.size()<2:
			game.get_tree().quit(2)
			return
		ui.action("pause")
		ui.action("back")
		if not game.core.has_save(japan):
			game.get_tree().quit(3)
			return
	ui.action("garage")
	await pick(game,"roadster66")
	ui.back()
	ui.action("drive")
	ui.action("resume")
	await game.get_tree().process_frame
	if not game.driving or game.mounted!="saloon68" or not game.core.enabled("night"):
		game.get_tree().quit(4)
		return
	ui.action("pause")
	ui.action("back")
	await game.get_tree().create_timer(.35).timeout
	print("QA OK")
	game.get_tree().quit()
