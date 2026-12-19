extends Control
const SANS=preload("res://assets/fonts/Manrope.ttf")
const MONO=preload("res://assets/fonts/JetBrainsMono.ttf")
const INK=Color("f4f5f7")
const SILVER=Color("e2e8f0")
const DIM=Color("9ca3af")
const BASE=Color("0d0f12")
const RED=Color("e6392e")
var game
var core:DriveCore
var mobile:=false
var page:="home"
var reduced:=false
var hotspots:={}
var model_buttons:={}
var search_text:=""
var category:=""
var origin:=""
var empty_label:Label
var sheet:=false
var audio:=true
var region:=false
var focus:Button
var speed:Label
var gear:Label
var street:Label
var gauge
var roads
var map_box
var touches:={}
var keys:={}
var elapsed:=0
var neutral:String
var reverse:String
var region_title:String
var lamps:=true
var hud_scale:=1.
var pad:=40.
var w:float
var h:float
var font:=FontVariation.new()
var heavy:=FontVariation.new()
var mono:=FontVariation.new()

func initialize(owner_game,drive_core,is_mobile):
	game=owner_game
	core=drive_core
	mobile=is_mobile
	mouse_filter=MOUSE_FILTER_IGNORE
	font.base_font=SANS
	var weight=TextServerManager.get_primary_interface().name_to_tag("wght")
	font.variation_opentype={weight:550}
	heavy.base_font=SANS
	heavy.variation_opentype={weight:780}
	mono.base_font=MONO
	mono.variation_opentype={weight:650}
	mono.opentype_features={"tnum":1,"zero":1}
	audio=core.enabled("sound")
	rebuild()

func show_page(next:String):
	if page=="inspect" or next=="inspect":
		core.inspection(next=="inspect")
		game.cockpit=false
	if page=="garage" and next!="garage":game.pending=""
	page=next
	rebuild()

func box(color:Color,radius:=8,outline:=Color(1,1,1,.08)):
	var style=StyleBoxFlat.new()
	style.bg_color=color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(1)
	style.border_color=outline
	style.content_margin_left=14
	style.content_margin_right=14
	return style

func place(node:Control,x:float,y:float,width:float,height:float):
	add_child(node)
	node.position=Vector2(x,y)
	node.size=Vector2(width,height)
	node.mouse_filter=MOUSE_FILTER_IGNORE
	return node

func text(value:String,x:float,y:float,width:float,height:float,px:int,face:Font,color:=INK,align:=0):
	var node=Label.new()
	node.text=value
	node.add_theme_font_override("font",face)
	node.add_theme_font_size_override("font_size",px)
	node.add_theme_color_override("font_color",color)
	node.add_theme_color_override("font_shadow_color",Color(0,0,0,.72))
	node.add_theme_constant_override("shadow_offset_x",0)
	node.add_theme_constant_override("shadow_offset_y",1)
	node.horizontal_alignment=align
	node.vertical_alignment=VERTICAL_ALIGNMENT_CENTER
	place(node,x,y,width,height)
	return node

func caption(key,x,y,width,height,px,face,color:=INK,align:=0):
	return text(core.label(key),x,y,width,height,px,face,color,align)

func button(key:String,x:float,y:float,width:float,height:=52.,primary:=false,icon_only:=false,selected:=false):
	var b:=Button.new()
	b.flat=false
	var normal=Color("0d0f12ed")
	if primary: normal=SILVER
	if selected: normal=Color("282f38")
	var fg=BASE if primary else INK
	b.add_theme_stylebox_override("normal",box(normal))
	b.add_theme_stylebox_override("hover",box(Color.WHITE if primary else Color("1e222a"),8,Color(1,1,1,.3)))
	b.add_theme_stylebox_override("pressed",box(Color("cbd5e1") if primary else Color("30363e")))
	b.add_theme_stylebox_override("focus",box(Color.TRANSPARENT,8,RED if primary else Color(1,1,1,.52)))
	for state in ["","hover_","focus_","pressed_"]:
		b.add_theme_color_override("font_"+state+"color",fg)
		b.add_theme_color_override("icon_"+state+"color",fg)
	b.add_theme_color_override("icon_normal_color",fg)
	b.add_theme_font_override("font",heavy if primary else font)
	b.add_theme_font_size_override("font_size",15 if mobile else 17)
	b.add_theme_constant_override("h_separation",12)
	b.add_theme_constant_override("icon_max_width",22)
	var path="res://assets/svg/"+key+".svg"
	if ResourceLoader.exists(path) and (not mobile or width>=182 or icon_only or key=="language"): b.icon=load(path)
	b.alignment=HORIZONTAL_ALIGNMENT_CENTER if icon_only or mobile else HORIZONTAL_ALIGNMENT_LEFT
	b.icon_alignment=HORIZONTAL_ALIGNMENT_CENTER if icon_only else HORIZONTAL_ALIGNMENT_LEFT
	b.accessibility_name=core.label(key)
	if not icon_only: b.text=core.label(key)
	if key in ["motion","sound","units","assist","rain","night"]:
		var status=core.label("on" if core.enabled(key) else "off")
		b.text+="   ·   "+status
	place(b,x,y,width,height)
	b.mouse_filter=MOUSE_FILTER_STOP
	b.pivot_offset=b.size*.5
	b.button_down.connect(press_fx.bind(b,.965))
	b.button_up.connect(press_fx.bind(b,1.))
	if key=="rev":
		b.button_down.connect(game.core.revving.bind(true))
		b.button_up.connect(game.core.revving.bind(false))
	elif key in ["steer-left","steer-right","gas","brake"]:
		keys[key]=b
		b.button_down.connect(touch.bind(key,true))
		b.button_up.connect(touch.bind(key,false))
	else:
		b.pressed.connect(action.bind(key))
	if not focus and key!="language": focus=b
	if icon_only:b.tooltip_text=core.label(key)
	return b

func press_fx(b,amount):
	if core.enabled("motion"):return
	create_tween().bind_node(b).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT).tween_property(b,"scale",Vector2.ONE*amount,.14)

func touch(key,down):
	if down: touches[key]=true
	else: touches.erase(key)
	core.control(int(touches.has("steer-left"))-int(touches.has("steer-right")),int(touches.has("gas")),touches.has("brake"))

func _input(event):
	if not mobile or page!="hud" or not event is InputEventScreenTouch:return
	if event.pressed:
		for key in keys:
			if keys[key].get_global_rect().has_point(event.position):
				touches[event.index]=key
				touch(key,true)
				get_viewport().set_input_as_handled()
				return
	elif touches.has(event.index):
		touch(touches[event.index],false)
		touches.erase(event.index)
		get_viewport().set_input_as_handled()

func back():
	match page:
		"hud":game.set_pause(true)
		"pause":game.set_pause(false)
		"inspect":
			if core.enabled("hood"):action("close-hood")
			elif game.cockpit:action("camera")
			else:show_page("garage")
		"home":return
		_:game.home()

func action(key):
	if key in core.catalog():
		game.request_vehicle(key)
		return
	if key in core.engine_list():
		if core.customize("engine",key):game.select_engine()
		else:game.fault=true
		rebuild()
		return
	if key.begins_with("panel-"):
		var i=int(key.trim_prefix("panel-"))
		if mobile and OS.has_feature("android"):Input.vibrate_handheld(18)
		if i==6:action("camera")
		else:
			core.panel(i)
			if i==4:rebuild()
		return
	match key:
		"language","motion","sound","units","assist","rain","night":
			if not core.toggle(key):game.fault=true
			audio=core.enabled("sound")
			game.stage.weather(core.enabled("night"),core.enabled("rain"))
			rebuild()
		"drive":
			if page=="world":game.load_world(region,false)
			else: show_page("world")
		"resume":
			if page=="pause":game.set_pause(false)
			else:game.load_world(region,true)
		"garage","settings","inspect":show_page(key)
		"engine":
			show_page("inspect")
			action("panel-4")
		"close-hood":
			core.panel(4)
			rebuild()
		"specs":
			sheet=not sheet
			rebuild()
		"class","origin":
			var choices=[""]
			for id in core.catalog():
				var candidate=key+"-"+id
				if choices.all(func(other):return other=="" or core.label(candidate)!=core.label(other)):
					choices.append(candidate)
			if key=="class":category=choices[(choices.find(category)+1)%choices.size()]
			else:origin=choices[(choices.find(origin)+1)%choices.size()]
			rebuild()
		"kama","tokyo":
			region=key=="tokyo"
			rebuild()
		"paint":
			if not core.customize("paint",str((game.color_index+1)%game.colors.size())):game.fault=true
			game.paint()
		"lights":
			lamps=not lamps
			game.set_lights(lamps)
		"camera":
			game.cockpit=not game.cockpit
			if page=="inspect":rebuild()
		"back":
			if page=="pause":game.home()
			else:back()
		"pause":game.set_pause(true)
		"reset":core.recover()
		"exit":get_tree().quit()

func rebuild():
	if not core:return
	for child in get_children():
		remove_child(child)
		child.queue_free()
	focus=null
	reduced=core.enabled("motion")
	hotspots.clear()
	model_buttons.clear()
	game.core.revving(false)
	touches.clear()
	keys.clear()
	var screen=get_viewport().get_visible_rect().size
	var area=Rect2(Vector2.ZERO,screen)
	if OS.has_feature("mobile"):
		var safe=DisplayServer.get_display_safe_area()
		if safe.has_area():area=Rect2(safe)
	var dp=maxf(1.,DisplayServer.screen_get_dpi()/160.) if OS.has_feature("mobile") else 1.
	hud_scale=maxf(dp,area.size.y/444.) if mobile else clampf(screen.y/840.,.78,1.8)
	position=area.position
	scale=Vector2.ONE*hud_scale
	size=area.size/hud_scale
	w=size.x
	h=size.y
	pad=24. if mobile else clampf(w*.052,44.,96.)
	var scrim=ColorRect.new()
	scrim.material=ShaderMaterial.new()
	scrim.material.shader=preload("res://client/scrim.gdshader")
	scrim.material.set_shader_parameter("mobile",mobile)
	scrim.material.set_shader_parameter("hud",page=="hud")
	scrim.material.set_shader_parameter("panel",page not in ["hud","home"])
	place(scrim,-position.x/hud_scale,-position.y/hud_scale,screen.x/hud_scale,screen.y/hud_scale)
	if page=="hud":
		modulate.a=1.
		build_hud()
		return
	if page=="inspect":
		scrim.visible=core.enabled("hood")
		build_inspect()
	elif page!="pause" and not (page=="garage" and mobile):
		var logo=TextureRect.new()
		logo.texture=preload("res://assets/svg/apex.svg")
		logo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		place(logo,pad,16 if mobile else 38,44 if mobile else 56,44 if mobile else 56)
		caption("brand",pad+(52 if mobile else 68),16 if mobile else 38,240,44 if mobile else 56,16 if mobile else 21,heavy)
		button("language",w-pad-88,14 if mobile else 40,88,48)
	if page=="garage" and mobile:
		button("language",w-pad-88,14,88,48)
	if page=="home":build_home()
	elif page=="garage":build_catalog()
	elif page=="inspect":pass
	elif mobile:mobile_menu()
	else:desktop_menu()
	if game.fault:caption("save-error",w*.32,18,w*.36,42,15,font,SILVER,1)
	if focus and not mobile:focus.grab_focus()
	if not core.enabled("motion"):
		modulate.a=.3
		create_tween().set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT).tween_property(self,"modulate:a",1.,.24)
	else:modulate.a=1.

func build_home():
	if mobile:
		var gap=10.
		var width=(w-2*pad-3*gap)/4.
		caption(core.vehicle(),pad,h-126,240,42,30,heavy)
		for i in 4:button(["drive","garage","settings","exit"][i],pad+(width+gap)*i,h-72,width,52,i==0)
	else:
		var top=h*.31
		caption(core.vehicle(),pad,top,400,60,48,heavy)
		caption("series-"+core.vehicle(),pad+2,top+63,350,24,14,mono,SILVER)
		for i in 4:button(["drive","garage","settings","exit"][i],pad,top+120+i*64,255,54,i==0)
		text(core.build_id(),pad,h-62,300,30,13,mono,DIM)
		caption("orbit",w-pad-520,h-62,520,30,14,font,SILVER,2)

func filter_cars(query:String):
	search_text=query
	var slot=0
	for id in model_buttons:
		var b=model_buttons[id]
		b.visible=query.strip_edges().is_empty() or core.label(id).to_lower().contains(query.strip_edges().to_lower())
		if category!="":b.visible=b.visible and core.label("class-"+id)==core.label(category)
		if origin!="":b.visible=b.visible and core.label("origin-"+id)==core.label(origin)
		if b.visible:
			b.position.y=maxf(h*.31,h*.19+98.)+slot*66
			slot+=1
	empty_label.visible=slot==0

func stats_line():
	var stats=core.specs()
	return "   /   ".join([str(stats.x)+" "+core.label("ps"),str(stats.y)+" "+core.label("nm"),str(stats.z)+" "+core.label("kg")])

func model_button(id,x,y,width):
	var b=button(id,x,y,width,52 if mobile else 58,false,false,game.mounted==id)
	b.icon=load("res://assets/svg/"+id+".svg")
	b.add_theme_constant_override("icon_max_width",58 if mobile else 82)
	b.add_theme_constant_override("h_separation",8 if mobile else 18)
	if game.mounted==id:
		b.add_theme_stylebox_override("normal",box(Color("1e222a"),8,SILVER))
		focus=b
	return b

func build_catalog():
	var ids=core.catalog()
	if mobile:
		button("back",pad,14,52,48,false,true)
		button("specs",pad+60,14,52,48,false,true,sheet)
		if sheet:
			var bg=Panel.new()
			bg.add_theme_stylebox_override("panel",box(Color("07080aed")))
			place(bg,pad,h-202,w-2*pad,60)
			caption(core.vehicle(),pad+16,h-202,180,60,21,heavy)
			text(stats_line(),pad+190,h-202,w-2*pad-206,60,15,mono,SILVER,2)
		var strip=ScrollContainer.new()
		strip.vertical_scroll_mode=ScrollContainer.SCROLL_MODE_DISABLED
		strip.horizontal_scroll_mode=ScrollContainer.SCROLL_MODE_SHOW_NEVER
		place(strip,pad,h-134,w-2*pad,56)
		strip.mouse_filter=MOUSE_FILTER_STOP
		var row=HBoxContainer.new()
		row.add_theme_constant_override("separation",8)
		strip.add_child(row)
		for id in ids:
			var width=maxf(176.,(w-2*pad+8.)/ids.size()-8.)
			var b=model_button(id,0,0,width)
			b.custom_minimum_size=Vector2(width,52)
			b.reparent(row,false)
		var wide=(w-2*pad-24.)/4.
		for i in 4:
			button(["paint","engine","inspect","drive"][i],pad+(wide+8.)*i,h-72,wide,52,i==3)
		return
	var width=clampf(w*.242,285.,380.)
	caption("catalog",pad,h*.124,width,50,32,heavy)
	var search=LineEdit.new()
	search.text=search_text
	search.placeholder_text=core.label("search")
	search.accessibility_name=search.placeholder_text
	search.clear_button_enabled=true
	search.add_theme_font_override("font",font)
	search.add_theme_font_size_override("font_size",16)
	search.add_theme_stylebox_override("normal",box(Color("15181d")))
	search.add_theme_stylebox_override("focus",box(Color("15181d"),8,SILVER))
	place(search,pad,h*.19,width,42)
	search.mouse_filter=MOUSE_FILTER_STOP
	search.text_changed.connect(filter_cars)
	var half=(width-8.)*.5
	var tabs=[category,origin]
	for i in 2:
		var b=button(["class","origin"][i],pad+i*(half+8),h*.19+50,half,38,false,false,tabs[i]!="")
		b.add_theme_font_size_override("font_size",14)
		if tabs[i]!="":b.text=core.label(tabs[i])
	for id in ids:model_buttons[id]=model_button(id,pad,0,width)
	empty_label=caption("empty",pad,h*.31,width,42,16,font,DIM)
	filter_cars(search_text)
	var base=maxf(h-310,h*.19+288.)
	caption(core.vehicle(),pad,base,width,45,33,heavy)
	caption("series-"+core.vehicle(),pad,base+47,width,26,14,mono,SILVER)
	text(stats_line(),pad,base+81,width,26,14,mono)
	for i in 4:
		button(["paint","lights","engine","inspect"][i],pad+i%2*(half+8.),base+121+floori(i/2.)*58,half,50)
	button("back",pad,h-68,half,48)
	button("drive",pad+half+8.,h-68,half,48,true)
	caption("orbit",w-pad-520,h-62,520,30,14,font,SILVER,2)

func build_inspect():
	if core.enabled("hood"):
		build_engine()
		return
	button("back",pad,18,56 if mobile else 148,50,false,mobile)
	if game.cockpit:return
	button("lights",w-pad-54,18,54,50,false,true)
	for i in 7:
		if i<6 and not game.panels[i]:continue
		var b=button("panel-"+str(i),0,0,48,48,false,true)
		b.icon=preload("res://assets/svg/hotspot.svg")
		b.add_theme_constant_override("icon_max_width",24)
		for state in ["normal","hover","pressed"]:
			b.add_theme_stylebox_override(state,StyleBoxEmpty.new())
		b.add_theme_color_override("icon_hover_color",Color("f59e0b"))
		b.hide()
		hotspots[i]=b

func project_panels():
	for i in hotspots:
		var b=hotspots[i]
		var point=game.eye
		if i<6:
			var part=game.panels[i]
			point=part.to_global(part.get_aabb().get_center())
		var pos=(game.camera.unproject_position(point)-position)/hud_scale
		b.position=pos-Vector2(24,24)
		var side=game.camera.position.x
		var front=game.camera.position.z
		b.visible=Rect2(24,24,w-48,h-48).has_point(pos)
		if i<4:b.visible=b.visible and (side<-.4 if i%2==0 else side>.4)
		elif i==4:b.visible=b.visible and front<1.6
		elif i==5:b.visible=b.visible and front>-.8
		elif i==6:b.visible=b.visible and absf(side)>1.
		if not reduced:b.scale=Vector2.ONE*(1.+.055*sin(Time.get_ticks_msec()*.003+i))

func build_engine():
	var current=core.engine_id()
	var list=core.engine_list()
	var stats=core.specs()
	var width=clampf(w*.246,304.,360.)
	var top=minf(h*.245,h-530.)
	if mobile:
		var cell=(w-2*pad+8.)/list.size()-8.
		for i in list.size():
			button(list[i],pad+i*(cell+8),h-132,cell,50,false,false,list[i]==current)
		button("close-hood",pad,h-74,(w-2*pad-8)*.5,50)
		button("rev",w*.5+4,h-74,(w-2*pad-8)*.5,50,true)
		var badge=Panel.new()
		badge.add_theme_stylebox_override("panel",box(Color("07080acd")))
		place(badge,pad,12,minf(w-2*pad,494.),44)
		text(core.label(current)+"    "+stats_line(),pad+14,12,465,44,15,mono)
		return
	button("close-hood",pad,42,216,50)
	caption(current,pad,top,width,55,39,heavy)
	var chart=preload("res://client/dyno.gd").new()
	chart.points=core.dyno()
	place(chart,pad,top+84,width,104)
	text(str(stats.x)+" "+core.label("ps"),pad,top+199,125,34,17,mono,SILVER)
	text(str(stats.y)+" "+core.label("nm"),pad+width-156,top+199,156,34,17,mono,Color("f59e0b"),2)
	for i in list.size():
		var b=button(list[i],pad,top+258+i*57,width,49,false,false,list[i]==current)
		b.icon=preload("res://assets/svg/engine.svg")
	button("rev",pad,top+445,width,54,true)

func desktop_menu():
	var top=minf(h*.20,h-610.)
	caption(page,pad,top,460,60,40,heavy)
	var y=top+74
	var items=[]
	match page:
		"world":
			items=["kama","tokyo","night","rain","drive"]
			if core.has_save(region):items.append("resume")
		"settings":items=["motion","units","sound","assist"]
		"pause":items=["resume","reset","camera"]
	for key in items:
		button(key,pad,y,300,50,(key=="resume" or (key=="drive" and (page!="world" or not core.has_save(region)))),false,key==("tokyo" if region else "kama"))
		y+=60
	button("back",pad,h-100,150,50)
	if page=="world":caption("map-credit",w-pad-500,h-74,500,40,14,font,SILVER,2)

func mobile_menu():
	var rows=[]
	match page:
		"world":
			rows=[["kama","tokyo","night","rain"],["back","drive"]]
			if core.has_save(region):rows[1].append("resume")
		"settings":rows=[["motion","units"],["back","sound","assist"]]
		"pause":rows=[["back","reset","camera","resume"]]
	for i in rows.size():
		var length=rows[i].size()
		var width=(w-pad*2-8*(length-1))/length
		for j in length:
			var key=rows[i][j]
			button(key,pad+j*(width+8),h-16-(rows.size()-i)*58,width,50,(key=="resume" or (key=="drive" and (page!="world" or not core.has_save(region)))),false,key==("tokyo" if region else "kama"))
	if page=="world":caption("map-credit",pad,h-168,w-2*pad,30,12,font,SILVER,2)

func build_hud():
	neutral=core.label("gear-n")
	reverse=core.label("gear-r")
	region_title=core.label("tokyo" if game.japan else "kama")
	var margin=18 if mobile else 44
	var diameter=124 if mobile else 226
	var y=12 if mobile else h-diameter-28
	var x=w-margin-diameter
	gauge=preload("res://client/gauge.gd").new()
	place(gauge,x,y,diameter,diameter)
	speed=text("",x,y+diameter*.29,diameter,diameter*.39,38 if mobile else 64,mono,INK,1)
	gear=text("",x,y+diameter*.14,diameter,diameter*.20,16 if mobile else 26,mono,SILVER,1)
	caption("mph" if core.enabled("units") else "kmh",x,y+diameter*.67,diameter,diameter*.15,12 if mobile else 16,mono,SILVER,1)
	var mw=165 if mobile else 262
	var mh=95 if mobile else 155
	var my=margin if mobile else h-248
	map_box=Panel.new()
	map_box.add_theme_stylebox_override("panel",box(Color("07080acd"),12))
	map_box.clip_contents=true
	place(map_box,margin,my,mw,mh)
	roads=preload("res://client/map.gd").new()
	roads.roads=core.lines()
	map_box.add_child(roads)
	roads.queue_redraw()
	var marker=Polygon2D.new()
	marker.polygon=PackedVector2Array([Vector2(0,-10),Vector2(8,9),Vector2(0,5),Vector2(-8,9)])
	marker.color=Color("3b82f6")
	marker.position=map_box.size*.5
	map_box.add_child(marker)
	street=text("",margin,my+mh+2,350,26,13 if mobile else 17,heavy)
	caption("map-credit",margin,my+mh+30,430,22,10 if mobile else 12,font,SILVER)
	button("pause",w*.5-26,14 if mobile else 34,52,50,false,true)
	if mobile:
		button("steer-left",margin,h-98,84,78,false,true)
		button("steer-right",margin+94,h-98,84,78,false,true)
		button("gas",w-margin-88,h-125,88,105,true,true)
		button("brake",w-margin-184,h-96,86,76,false,true)
		button("reset",w*.5+36,14,52,50,false,true)
		button("camera",w*.5-88,14,52,50,false,true)
	else:caption("controls",w*.5-395,h-63,790,30,14,font,SILVER,1)

func telemetry(f):
	speed.text=str(roundi(f[10]))
	gear.text=str(int(f[12])) if f[12]>0 else (neutral if f[12]==0 else reverse)
	gauge.rev=f[11]
	gauge.limit=f[22]
	gauge.queue_redraw()
	roads.rotation=f[4]
	roads.scale=Vector2.ONE*(.46 if mobile else .64)/(1.+f[10]*.004)
	roads.position=map_box.size*.5-Vector2(f[0],f[2]).rotated(roads.rotation)*roads.scale
	if Time.get_ticks_msec()>=elapsed:
		var road_name=core.road_name()
		street.text=road_name if road_name!="" else region_title
		elapsed=Time.get_ticks_msec()+300
