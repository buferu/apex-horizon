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
const STYLES=["plate-ru","plate-jp","plate-kei","plate-commercial","plate-steel","plate-gold"]
const DISTRICTS=["品川","横浜","大阪","群馬"]
const GROUPS=["graphics","handling","system"]
var group:=0
var show_perf:=false
var style_id:=0
var serial:=""
var district:=""
var serial_input:LineEdit
var region_input:LineEdit
var stamp_error:Label
var apply_button:Button
var odometer:Label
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
	if page=="plates":
		core.edit_plate(false)
		game.restore_plate()
	if next=="plates":
		var data=core.registration()
		style_id=int(data[0])
		serial=data[1]
		district=data[2]
		core.edit_plate(true)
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
	if key in ["fps","resolution","volume","fov"]:
		var value=core.setting(key)
		var unit="%" if key in ["volume","resolution"] else ("°" if key=="fov" else "")
		b.text+="   ·   "+(core.label("unlimited") if value==0 and key=="fps" else str(value)+unit)
	if key in ["motion","sound","units","assist","rain","night","overlay","reflections","haptics","vsync","abs","esc"]:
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
	elif key in ["steer-left","steer-right","gas","brake","reverse"]:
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
	core.control(int(touches.has("steer-left"))-int(touches.has("steer-right")),int(touches.has("gas"))-int(touches.has("reverse")),touches.has("brake"))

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
		"plates":show_page("garage")
		"home":return
		_:game.home()

func action(key):
	if key in GROUPS:
		group=GROUPS.find(key)
		rebuild()
		return
	if key in STYLES:
		var old=style_id
		style_id=STYLES.find(key)
		if style_id==0 and old!=0:
			serial="A777AA"
			district="116"
		elif style_id in [1,2,3] and old not in [1,2,3]:
			serial="1968"
			district=DISTRICTS[0]
		elif style_id>=4 and old<4:
			serial="APEX"
			district=""
		rebuild()
		return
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
		if mobile and OS.has_feature("android") and core.enabled("haptics"):Input.vibrate_handheld(18)
		if i==6:action("camera")
		else:
			core.panel(i)
			if i==4:rebuild()
		return
	match key:
		"language","motion","sound","units","assist","rain","night","fps","resolution","volume","fov","abs","esc","vsync","haptics","reflections","overlay":
			if not core.toggle(key):game.fault=true
			audio=core.enabled("sound")
			game.apply_preferences()
			game.stage.weather(core.enabled("night"),core.enabled("rain"))
			rebuild()
		"drive":
			if page=="world":game.load_world(region,false)
			else: show_page("world")
		"resume":
			if page=="pause":game.set_pause(false)
			else:game.load_world(region,true)
		"garage","settings","inspect","plates":show_page(key)
		"region-code":
			district=DISTRICTS[(DISTRICTS.find(district)+1)%4]
			rebuild()
		"equip":
			if not apply_button.disabled:
				if not core.register_plate(style_id,serial,district):game.fault=true
				show_page("garage")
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
	show_perf=core.enabled("overlay")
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
	elif page!="pause" and not (page in ["garage","plates","settings"] and mobile):
		var logo=TextureRect.new()
		logo.texture=preload("res://assets/svg/apex.svg")
		logo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		place(logo,pad,16 if mobile else 38,44 if mobile else 56,44 if mobile else 56)
		caption("brand",pad+(52 if mobile else 68),16 if mobile else 38,240,44 if mobile else 56,16 if mobile else 21,heavy)
		button("language",w-pad-88,14 if mobile else 40,88,48)
	if page in ["garage","plates","settings"] and mobile:
		button("language",w-pad-88,14,88,48)
	if page=="home":build_home()
	elif page=="garage":build_catalog()
	elif page=="plates":build_plates()
	elif page=="settings":build_settings()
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
		button("plates",pad+120,14,52,48,false,true)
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
		button(["paint","plates","engine","inspect"][i],pad+i%2*(half+8.),base+121+floori(i/2.)*58,half,50)
	button("back",pad,h-68,half,48)
	button("drive",pad+half+8.,h-68,half,48,true)
	button("lights",w-pad-56,h-78,56,50,false,true)
	caption("orbit",w-pad-626,h-66,546,30,14,font,SILVER,2)

func plate_input(value,x,y,width,key,limit):
	var field=LineEdit.new()
	field.text=value
	field.max_length=limit
	field.accessibility_name=core.label(key)
	field.add_theme_font_override("font",mono)
	field.add_theme_font_size_override("font_size",19)
	field.add_theme_stylebox_override("normal",box(Color("15181d")))
	field.add_theme_stylebox_override("focus",box(Color("15181d"),8,SILVER))
	place(field,x,y,width,50)
	field.mouse_filter=MOUSE_FILTER_STOP
	field.text_changed.connect(refresh_plate)
	field.text_submitted.connect(func(_value):action("equip"))
	return field

func refresh_plate(_new=""):
	serial=serial_input.text
	if style_id==0:district=region_input.text
	var ok=game.render_plate(style_id,serial,district)
	stamp_error.visible=not ok
	apply_button.disabled=not ok

func build_plates():
	var width=w-2*pad if mobile else clampf(w*.245,310.,380.)
	var top=h-134 if mobile else h*.21
	if mobile:
		button("back",pad,14,52,48,false,true)
		var title=caption("plate-editor",pad+66,14,260,48,20,heavy)
		title.add_theme_stylebox_override("normal",box(Color("07080adb")))
	else:
		caption("plate-editor",pad,top-62,width,52,28,heavy)
	var cols=6 if mobile else 2
	var cell=(width+8.)/cols-8.
	for i in STYLES.size():
		var b=button(STYLES[i],pad+(cell+8)*(i%cols),top+floori(i/float(cols))*58,cell,50,false,false,i==style_id)
		if mobile:b.add_theme_font_size_override("font_size",13 if cell>=118 else 11)
		if i==style_id:b.add_theme_stylebox_override("normal",box(Color("1e222a"),8,SILVER))
	var y=top+(60 if mobile else 222)
	var fields=width*.66 if mobile else width
	var code_w=fields if style_id>=4 else fields*.56
	if not mobile:
		caption("series-code",pad,y-30,code_w,26,14,font,SILVER)
		if style_id<4:caption("region-code",pad+code_w+8,y-30,width-code_w-8,26,14,font,SILVER)
	serial_input=plate_input(serial,pad,y,code_w,"series-code",6 if style_id==0 else (4 if style_id<4 else 7))
	if style_id==0:
		region_input=plate_input(district,pad+code_w+8,y,fields-code_w-8,"region-code",3)
		region_input.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER
	elif style_id<4:
		serial_input.virtual_keyboard_type=LineEdit.KEYBOARD_TYPE_NUMBER
		var b=button("region-code",pad+code_w+8,y,fields-code_w-8,50)
		b.text=core.label("jp"+str(DISTRICTS.find(district)))
		b.add_theme_font_size_override("font_size",14)
	var hint="example-ru" if style_id==0 else ("example-jp" if style_id<4 else "example-custom")
	if not mobile:caption(hint,pad,y+56,width,31,15,mono,DIM)
	stamp_error=caption("invalid-plate",pad,h-177 if mobile else y+94,width,33,16,heavy,Color("f59e0b"))
	if mobile:
		apply_button=button("equip",pad+fields+8,y,width-fields-8,50,true)
	else:
		button("back",pad,y+146,width*.44,50)
		apply_button=button("equip",pad+width*.44+8,y+146,width*.56-8,50,true)
	refresh_plate()

func build_settings():
	var area=w-pad*2 if mobile else clampf(w*.28,384.,450.)
	var tabs=(area+8.)/3.-8.
	var top=18. if mobile else h*.21
	var row_width=(area-8.)*.5 if mobile else area
	if mobile:
		button("back",pad,14,52,48,false,true)
		caption("settings",pad+68,14,220,48,21,heavy)
		top=h-197.
	else:caption("settings",pad,top-64,area,54,34,heavy)
	for i in 3:
		var tab=button(GROUPS[i],pad+(tabs+8)*i,top,tabs,50,false,false,i==group)
		tab.add_theme_font_size_override("font_size",14)
		for state in ["normal","hover","focus","pressed"]:
			var style=tab.get_theme_stylebox(state).duplicate()
			style.content_margin_left=8
			style.content_margin_right=8
			tab.add_theme_stylebox_override(state,style)
		if i==group:tab.get_theme_stylebox("normal").border_color=SILVER
	var items=[["fps","resolution","vsync","overlay"],["assist","abs","esc","fov"],["sound","volume","motion","units"]][group].duplicate()
	if not mobile and group==0:items.append("reflections")
	if mobile and group==2:items[0]="haptics"
	for i in items.size():
		var x=pad+(row_width+8)*(i%2) if mobile else pad
		var y=top+62+(floori(i/2.) if mobile else i)*59
		var b=button(items[i],x,y,row_width,50)
		if i==0:focus=b
	if not mobile:
		button("back",pad,h-88,160,50)
		text(core.build_id(),pad+166,h-88,area-166,50,13,mono,DIM,2)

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
	odometer=text("",x-50,y+diameter+(1 if mobile else -3),diameter+100,23,12 if mobile else 14,mono,SILVER,1)
	var credit=caption("map-credit",margin,my+mh+30,218 if mobile else 300,22,10 if mobile else 12,font,SILVER)
	credit.add_theme_stylebox_override("normal",box(Color("07080adb"),5))
	button("pause",w*.5-26,14 if mobile else 34,52,50,false,true)
	if mobile:
		button("steer-left",margin,h-98,84,78,false,true)
		button("steer-right",margin+94,h-98,84,78,false,true)
		button("gas",w-margin-88,h-125,88,105,true,true)
		button("brake",w-margin-184,h-96,86,76,false,true)
		button("reverse",w-margin-180,h-160,78,56,false,true)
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
		var imperial=core.enabled("units")
		odometer.text=("%.2f " % (f[26]/(1609.344 if imperial else 1000.)))+core.label("miles" if imperial else "km")
		var road_name=core.road_name()
		street.text=road_name if road_name!="" else region_title
		elapsed=Time.get_ticks_msec()+300
