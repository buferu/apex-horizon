extends RefCounted

func shot(game,id):
	for i in 5: await game.get_tree().process_frame
	if DisplayServer.get_name()!="headless":
		await RenderingServer.frame_post_draw
		var image=game.get_viewport().get_texture().get_image()
		var folder="user://qa/" if OS.has_feature("template") else "res://.local/"
		image.save_png(ProjectSettings.globalize_path(folder+id+".png"))

func run(game):
	var prefix="phone-" if game.ui.mobile else "pc-"
	var ui=game.ui
	if game.core.enabled("language"): ui.action("language")
	await shot(game,prefix+"home")
	ui.action("garage")
	ui.action("doors")
	ui.action("paint")
	await shot(game,prefix+"garage")
	ui.back()
	ui.action("settings")
	ui.action("language")
	await shot(game,prefix+"settings")
	ui.back()
	for japan in [false,true]:
		ui.action("drive")
		ui.action("tokyo" if japan else "kama")
		if japan: ui.action("night")
		await shot(game,prefix+"world")
		ui.action("drive")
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
	ui.action("drive")
	ui.action("resume")
	await game.get_tree().process_frame
	if not game.driving:
		game.get_tree().quit(4)
		return
	ui.action("pause")
	ui.action("back")
	await game.get_tree().create_timer(.35).timeout
	print("QA OK")
	game.get_tree().quit()
