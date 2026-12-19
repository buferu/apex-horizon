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
	if key=="engine":
		b.button_down.connect(game.core.revving.bind(true))
		b.button_up.connect(game.core.revving.bind(false))
	elif key in ["steer-left","steer-right","gas","brake"]:
		keys[key]=b
		b.button_down.connect(touch.bind(key,true))
		b.button_up.connect(touch.bind(key,false))
	else:
		b.pressed.connect(action.bind(key))
	if not focus and key!="language": focus=b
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
		"home":return
		_:game.home()

func action(key):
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
		"garage","settings":show_page(key)
		"kama","tokyo":
			region=key=="tokyo"
			rebuild()
		"doors":core.toggle("doors")
		"paint":
			game.color_index=(game.color_index+1)%game.colors.size()
			game.paint()
		"lights":
			lamps=not lamps
			game.set_lights(lamps)
		"camera":game.cockpit=not game.cockpit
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
	if page!="pause":
		var logo=TextureRect.new()
		logo.texture=preload("res://assets/svg/apex.svg")
		logo.expand_mode=TextureRect.EXPAND_IGNORE_SIZE
		place(logo,pad,16 if mobile else 38,44 if mobile else 56,44 if mobile else 56)
		caption("brand",pad+(52 if mobile else 68),16 if mobile else 38,240,44 if mobile else 56,16 if mobile else 21,heavy)
		button("language",w-pad-88,14 if mobile else 40,88,48)
	if page=="home":build_home()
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
		caption("car",pad,h-126,240,42,30,heavy)
		for i in 4:button(["drive","garage","settings","exit"][i],pad+(width+gap)*i,h-72,width,52,i==0)
	else:
		var top=h*.31
		caption("car",pad,top,400,60,48,heavy)
		caption("series",pad+2,top+63,350,24,14,mono,SILVER)
		for i in 4:button(["drive","garage","settings","exit"][i],pad,top+120+i*64,255,54,i==0)
		text(core.build_id(),pad,h-62,300,30,13,mono,DIM)
		caption("orbit",w-pad-520,h-62,520,30,14,font,SILVER,2)

func desktop_menu():
	var top=minf(h*.20,h-610.)
	caption("car" if page=="garage" else page,pad,top,460,60,40,heavy)
	var y=top+74
	var items=[]
	match page:
		"world":
			items=["kama","tokyo","night","rain","drive"]
			if core.has_save(region):items.append("resume")
		"garage":
			var stats=core.specs()
			for i in 3:
				caption(["power","torque","weight"][i],pad,y,175,36,12,heavy,DIM)
				text(str(stats[i])+" "+core.label(["ps","nm","kg"][i]),pad+160,y,140,36,16,mono,SILVER,2)
				y+=38
			y+=24
			items=["doors","paint","lights","engine","drive"]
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
		"garage":rows=[["doors","paint","lights","engine"],["back","drive"]]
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
	gauge.queue_redraw()
	roads.rotation=f[4]
	roads.scale=Vector2.ONE*(.46 if mobile else .64)/(1.+f[10]*.004)
	roads.position=map_box.size*.5-Vector2(f[0],f[2]).rotated(roads.rotation)*roads.scale
	if Time.get_ticks_msec()>=elapsed:
		var road_name=core.road_name()
		street.text=road_name if road_name!="" else region_title
		elapsed=Time.get_ticks_msec()+300
