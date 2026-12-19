extends Node3D
const Menu = preload("res://client/menu.gd")
const Stage = preload("res://client/stage.gd")
const ENGINES = preload("res://assets/vehicles/engines.glb")
var core := DriveCore.new()
var stage := Stage.new()
var camera := Camera3D.new()
var car: Node3D
var mounted := ""
var pending := ""
var loading:={}
var plate_materials:=[]
var plate_texture:ImageTexture
var screen_scale:=1.
var performance:Label
var last_sample:=0
var bay: Node3D
var motor: Node3D
var eye: Vector3
var steering: Node3D
var panels := []
var calipers := []
var vibration := 0.
var sounds := {}
var ui := Menu.new()
var city := Node3D.new()
var chassis: Node3D
var driving := false
var paused := false
var japan := false
var cockpit := false
var color_index := 0
var lamps := []
var tails := []
var brake_state:=-1
var dragging := false
var sound := AudioStreamPlayer.new()
var colors := [Color("c82c12"),Color("c7d0d5"),Color("163d55"),Color("e69627"),Color("16211d")]
var wheels := []
var steer := []
var qa := false
var fault := false

func _ready():
	qa = "--qa" in OS.get_cmdline_user_args()
	if qa:
		# Godot's dummy display starts at 64x64. Exercise the real minimum test viewports.
		if DisplayServer.get_name()=="headless":
			var viewport_size=Vector2i(1600,720) if "--mobile" in OS.get_cmdline_user_args() else Vector2i(1920,1080)
			get_window().size=viewport_size
			get_window().content_scale_size=viewport_size
			get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--size="):
				var dims=arg.trim_prefix("--size=").split("x")
				get_window().content_scale_size=Vector2i(int(dims[0]),int(dims[1]))
				get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	add_child(stage)
	add_child(city)
	add_child(camera)
	add_child(core)
	add_child(sound)
	camera.near = 0.045
	camera.far = 1160
	camera.fov = 34.
	var dir = OS.get_user_data_dir()
	if qa:
		dir += "/qa/"+core.build_id().get_slice("+",0)
		DirAccess.make_dir_recursive_absolute(dir)
	fault = not core.setup(dir)
	Input.joy_connection_changed.connect(sync_pad)
	sync_pad()
	core.toggle("rain")
	mount(core.vehicle())
	apply_preferences()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	performance=Label.new()
	layer.add_child(performance)
	performance.add_theme_font_override("font",Menu.MONO)
	performance.add_theme_font_size_override("font_size",16)
	performance.add_theme_color_override("font_color",Menu.SILVER)
	performance.add_theme_stylebox_override("normal",ui.box(Color("07080acd")))
	performance.mouse_filter=Control.MOUSE_FILTER_IGNORE
	performance.hide()
	ui.initialize(self, core, OS.has_feature("mobile") or "--mobile" in OS.get_cmdline_user_args())
	get_viewport().size_changed.connect(ui.rebuild)
	get_tree().auto_accept_quit = false
	if qa: run_qa()

func sync_pad(_device=-1,_connected=false):
	var ids=Input.get_connected_joypads()
	core.gamepad(-1 if ids.is_empty() else ids[0])

func request_vehicle(id:String):
	if id not in core.catalog():return
	if id==mounted:
		pending=""
		return
	var path="res://assets/vehicles/"+id+".glb"
	if loading.has(id) or ResourceLoader.load_threaded_request(path)==OK:
		loading[id]=path
		pending=id

func _process(_dt):
	if performance:
		performance.visible=ui.show_perf
		if ui.show_perf and Time.get_ticks_msec()>=last_sample:
			last_sample=Time.get_ticks_msec()+400
			var fps=maxi(1,Engine.get_frames_per_second())
			performance.text="%d FPS  ·  %.1f ms  ·  %d%%" % [fps,1000./fps,roundi(screen_scale*100.)]
			performance.position=Vector2((get_viewport().get_visible_rect().size.x-performance.size.x)*.5,4.)
	# Consume cancelled requests once the loader finishes to release their resource references.
	for id in loading.keys():
		if id!=pending:
			var state=ResourceLoader.load_threaded_get_status(loading[id])
			if state==ResourceLoader.THREAD_LOAD_IN_PROGRESS:continue
			if state==ResourceLoader.THREAD_LOAD_LOADED:ResourceLoader.load_threaded_get(loading[id])
			loading.erase(id)
	if pending.is_empty():return
	var path="res://assets/vehicles/"+pending+".glb"
	var status=ResourceLoader.load_threaded_get_status(path)
	if status==ResourceLoader.THREAD_LOAD_IN_PROGRESS:return
	var id=pending
	loading.erase(id)
	pending=""
	if status!=ResourceLoader.THREAD_LOAD_LOADED:
		push_error("Model unavailable ",id)
		return
	var scene=ResourceLoader.load_threaded_get(path)
	if not core.customize("vehicle",id):fault=true
	else:mount(id,scene)
	ui.rebuild()

func mount(id:String,scene=null):
	if mounted==id:return
	if not scene:scene=load("res://assets/vehicles/"+id+".glb")
	if car:car.free()
	mounted=id
	car=scene.instantiate()
	add_child(car)
	for list in [wheels,steer,panels,calipers,lamps,tails]:list.clear()
	brake_state=-1
	chassis = car.get_node("vehicle")
	steering=chassis.get_node("steering_wheel")
	eye=steering.position+Vector3(0,.27,.31)
	for part in ["door_fl","door_fr","door_rl","door_rr","hood","trunk"]:
		var panel=chassis.get_node_or_null(part)
		panels.append(panel)
		if panel and part in ["hood","trunk"]:
			# The inner surface must remain visible when the panel swings up.
			panel.material_override=stage.paint
	bay=ENGINES.instantiate()
	chassis.add_child(bay)
	var hood=panels[4]
	var bounds=hood.get_aabb()
	bay.position=hood.position+Vector3(0,-1.01,bounds.get_center().z)
	bay.scale=Vector3(clampf(bounds.size.x/1.05,.73,1.08),1.,clampf(bounds.size.z/1.28,.8,1.1))
	select_engine()
	for name_id in ["fl","fr","rl","rr"]:
		wheels.append(chassis.find_child("wheel_"+name_id,true,false))
	for name_id in ["fl","fr"]:
		steer.append(chassis.get_node("steer_"+name_id))
		calipers.append(chassis.get_node("caliper_"+name_id))
	for mesh in chassis.find_children("*","MeshInstance3D",true,false):
		for i in mesh.mesh.get_surface_count():
			var m = mesh.mesh.surface_get_material(i)
			if not m: continue
			if m.resource_name.contains("paint"):
				mesh.set_surface_override_material(i,stage.paint)
			elif m.resource_name.contains("glass"):
				m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
				m.albedo_color = Color(.07,.12,.17,.48)
				m.metallic = .72
				m.roughness = .13
			elif m.resource_name.contains("headlamp"):
				lamps.append(m)
			elif m.resource_name.contains("light.tail"):
				m.emission_enabled=true
				m.emission=Color("f02e12")
				m.emission_energy_multiplier=3.0
				tails.append(m)
	var nose=1.8 if id=="roadster66" else 2.46
	for side in [-1,1]:
		var tail := OmniLight3D.new()
		tail.position = Vector3(.53*side,.69,nose+.06)
		tail.omni_range=1.65
		tail.light_energy=1.1
		tail.light_color=Color("ff2b13")
		chassis.add_child(tail)
		tails.append(tail)
		var light := SpotLight3D.new()
		light.position = Vector3(.52*side,.68,-nose)
		light.rotation_degrees.x = -4
		light.spot_range = 42
		light.spot_angle = 24
		light.light_energy = 7
		light.light_color = Color("ffe6bc")
		chassis.add_child(light)
		lamps.append(light)
	var key := OmniLight3D.new()
	key.position = Vector3(3.6,3.8,-2.4)
	key.light_color=Color("e5eeff")
	key.light_energy=12
	key.omni_range=8.
	chassis.add_child(key)
	plate_materials.clear()
	for side in ["plate_front","plate_rear"]:
		var panel=chassis.get_node(side)
		# Clear the original chrome frame and the saloon's deeper rear bumper.
		if side=="plate_front":panel.position.z+=.072 if id=="roadster66" else -.008
		else:panel.position.z+=.06 if id=="saloon68" else .008
		var material=ShaderMaterial.new()
		material.shader=preload("res://client/plate.gdshader")
		material.set_shader_parameter("center",panel.get_aabb().get_center())
		material.set_shader_parameter("sign_x",-1. if side=="plate_front" else 1.)
		panel.material_override=material
		panel.extra_cull_margin=.14
		plate_materials.append(material)
	restore_plate()
	set_lights(ui.lamps)
	paint()

func restore_plate():
	var data=core.registration()
	render_plate(int(data[0]),data[1],data[2])

func render_plate(style:int,serial:String,region:String)->bool:
	var data=core.stamp(style,serial,region)
	if data.is_empty():return false
	var img=Image.create_from_data(768,384,false,Image.FORMAT_RGBA8,data)
	img.generate_mipmaps()
	plate_texture=ImageTexture.create_from_image(img)
	for mat in plate_materials:
		mat.set_shader_parameter("stamp",plate_texture)
		mat.set_shader_parameter("aspect",2.0 if style in [1,2,3] else 4.73)
		mat.set_shader_parameter("metallic_finish",style>=4)
	return true

func apply_preferences():
	if DisplayServer.get_name()!="headless":
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED if core.enabled("vsync") else DisplayServer.VSYNC_DISABLED)
	if RenderingServer.get_current_rendering_method()=="forward_plus":
		stage.env.ssr_enabled=core.enabled("reflections")

func select_engine():
	for id in core.engine_list():
		var part=bay.get_node(id)
		part.visible=id==core.engine_id()
		if part.visible:motor=part
	var cylinders=core.cylinders()
	if not sounds.has(cylinders):sounds[cylinders]=prepare_engine(cylinders)
	sound.stream=sounds[cylinders]

func prepare_engine(cylinders:int):
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = 22050
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = wav.mix_rate
	var pcm := PackedByteArray()
	pcm.resize(wav.mix_rate*2)
	for i in wav.mix_rate:
		var t = TAU*i/wav.mix_rate
		var cycle = 40*t
		var firing = .5*cylinders*cycle + .22*sin(cycle)+.12*sin(2*cycle)
		var sample = .38*sin(firing)+.24*sin(2*firing)+.12*sin(3*firing)+.06*sin(5*firing)+.12*sin(cycle)
		pcm.encode_s16(i*2,roundi(sample*27000))
	wav.data = pcm
	return wav

func set_lights(active:bool):
	for item in lamps:
		if item is Light3D:
			item.visible = active
		else:
			item.emission_enabled = active
			item.emission = Color("fff0d3")
			item.emission_energy_multiplier = 4.

func paint():
	color_index=core.paint_index()
	stage.paint.set_shader_parameter("pigment",colors[color_index])

func load_world(which:bool,resume:bool):
	if not core.start(which,resume):
		fault = true
		ui.rebuild()
		return
	mount(core.vehicle())
	japan = which
	driving = true
	paused = false
	dragging = false
	stage.on_road=true
	stage.weather(core.enabled("night"),core.enabled("rain"))
	stage.ground.hide()
	camera.fov = 61.
	var facade := ShaderMaterial.new()
	facade.shader = preload("res://client/facade.gdshader")
	facade.set_shader_parameter("night",core.enabled("night"))
	var terrain := stage.asphalt.duplicate()
	terrain.set_shader_parameter("wetness",0.)
	terrain.set_shader_parameter("verge",true)
	var mats = [terrain,stage.road,facade]
	for i in 3:
		var data = core.geometry(i)
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = data[0]
		arrays[Mesh.ARRAY_NORMAL] = data[1]
		arrays[Mesh.ARRAY_TEX_UV] = data[2]
		arrays[Mesh.ARRAY_TEX_UV2] = data[3]
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,arrays)
		var node := MeshInstance3D.new()
		node.mesh = mesh
		node.material_override = mats[i]
		if i<2: node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		city.add_child(node)
	ui.show_page("hud")

func home():
	if driving:
		if not core.save_world(): fault = true
		core.garage()
		for child in city.get_children(): child.queue_free()
	driving = false
	paused = false
	cockpit = false
	stage.on_road=false
	stage.weather(core.enabled("night"),core.enabled("rain"))
	stage.ground.show()
	camera.fov = 34.
	ui.show_page("home")

func set_pause(value:bool):
	paused = value
	core.pause_run(value)
	if value and not core.save_world(): fault = true
	ui.show_page("pause" if value else "hud")

func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		if driving: core.save_world()
		get_tree().quit()
	elif what in [NOTIFICATION_APPLICATION_PAUSED,NOTIFICATION_APPLICATION_FOCUS_OUT] and driving and not paused and not qa:
		set_pause(true)

func _input(event):
	if event.is_action_pressed("ui_cancel"):
		ui.back()
		get_viewport().set_input_as_handled()
	if event is InputEventJoypadButton and event.pressed and driving:
		if event.button_index==JOY_BUTTON_START:set_pause(not paused)
		elif not paused and event.button_index==JOY_BUTTON_Y:cockpit=not cockpit
		elif not paused and event.button_index==JOY_BUTTON_X:core.recover()
	if event is InputEventKey and event.pressed and not event.echo and driving and not paused:
		if event.physical_keycode==KEY_R: core.recover()
		if event.physical_keycode==KEY_C: cockpit = not cockpit
	if not driving and event is InputEventMouseButton and not event.pressed: dragging=false
	if event is InputEventKey and event.pressed and not event.echo and ui.page=="inspect" and event.physical_keycode==KEY_C:ui.action("camera")

func _unhandled_input(event):
	if driving or cockpit or core.enabled("hood") or ui.page=="plates": return
	if event is InputEventMouseButton and event.pressed:
		match event.button_index:
			MOUSE_BUTTON_LEFT: dragging=true
			MOUSE_BUTTON_WHEEL_UP: core.orbit(0,-.35)
			MOUSE_BUTTON_WHEEL_DOWN: core.orbit(0,.35)
	if event is InputEventMouseMotion and dragging:
		core.orbit(event.relative.x*.008,0)
	if event is InputEventScreenDrag:
		core.orbit(event.relative.x*.008,0)

# Presentation bridge. The native node owns simulation, camera and hinge dynamics.
func present(f:PackedFloat32Array):
	var at = Vector3(f[0],f[1],f[2])
	var requested=clampf(f[23],.5,1.5)
	if absf(requested-screen_scale)>.01:
		screen_scale=requested
		get_viewport().scaling_3d_scale=screen_scale
	if brake_state!=int(f[28]):
		brake_state=int(f[28])
		for lamp in tails:
			if lamp is OmniLight3D:lamp.light_energy=2.2 if brake_state else .35
			else:lamp.emission_energy_multiplier=4.5 if brake_state else 1.3
	car.position = at
	var floor_mat = stage.road if driving else stage.asphalt
	floor_mat.set_shader_parameter("vehicle",Vector3(f[0],f[2],f[3]))
	car.rotation = Vector3(f[13],f[3],0)
	for i in 4:
		if panels[i]:panels[i].rotation.y=(-1.13 if i%2==0 else 1.13)*f[16+i]
	panels[4].rotation.x=1.18*f[20]
	panels[5].rotation.x=-1.24*f[21]
	bay.visible=f[20]>.001
	if bay.visible:
		vibration=fmod(vibration+get_process_delta_time()*f[11]*TAU/60.,TAU)
		motor.position.y=0. if ui.reduced else sin(vibration)*minf(.005,f[11]*.000001)
	steering.rotation.z=(f[8]+f[9])*6.5
	for i in 2:calipers[i].rotation.y=f[8+i]
	wheels[0].rotation.x=f[7]
	wheels[1].rotation.x=f[7]
	wheels[2].rotation.x=f[7]
	wheels[3].rotation.x=f[7]
	steer[0].rotation.y=f[8]
	steer[1].rotation.y=f[9]
	var basis_y = Basis(Vector3.UP,f[4])
	if driving:
		camera.fov=f[25] if not cockpit else minf(90.,f[25]+14.)
		camera.h_offset=0.
		if cockpit:
			camera.global_transform=car.global_transform*Transform3D(Basis.IDENTITY,eye)
		else:
			camera.position=at+basis_y*Vector3(0,2.52-f[13]*5.6,6.65)
			camera.look_at(at+basis_y*Vector3(0,.83+f[13]*5.,-4.8))
		if not paused: ui.telemetry(f)
	else:
		var ratio=get_viewport().get_visible_rect().size.aspect()
		var framing=clampf(1.80/ratio,.95,1.65)
		var inspect=ui.page=="inspect"
		var dist=f[5]*framing*(1.14 if ui.mobile or inspect else 1.42)
		if ui.mobile and ui.page=="garage":dist*=1.09
		if mounted=="roadster66":dist*=.86
		var m=f[6]
		var angle=lerp_angle(f[4],-.34,m)
		var aim=at+Vector3.UP*(.38 if ui.mobile else .68)
		aim=aim.lerp(bay.position+Vector3.UP*(.53 if ui.mobile else .72),m)
		camera.fov=75. if cockpit else 34.
		camera.h_offset=0.0 if ui.mobile or (inspect and m<.001) else -1.08*framing*(1.-m if not inspect else .37*m)
		if cockpit:
			camera.global_transform=car.global_transform*Transform3D(Basis.IDENTITY,eye)
		else:
			var height=lerpf(1.94 if inspect else 1.58,2.48 if ui.mobile else 2.34,m)
			camera.position=Vector3(0,height,lerpf(-dist,-1.18,m)).rotated(Vector3.UP,angle)+Vector3(0,0,bay.position.z*m)
			camera.look_at(aim)
		if f[27]>.001:
			var t=f[27]
			var anchor=chassis.get_node("plate_front")
			var point=anchor.to_global(anchor.get_aabb().get_center())
			var offset=Vector3(.09,.19,-1.28 if ui.mobile else -1.05)
			camera.h_offset=lerpf(camera.h_offset,0. if ui.mobile else -.155,t)
			var view=Transform3D(Basis.IDENTITY,point+offset).looking_at(point+Vector3(0,-.045 if ui.mobile else 0.,0))
			camera.transform=camera.transform.interpolate_with(view,t)
		if inspect:ui.project_panels()
	var audible = ui.audio and not paused and (driving or f[11]>1000)
	if audible and not sound.playing: sound.play()
	if not audible and sound.playing: sound.stop()
	sound.pitch_scale=clampf(f[11]/2400.,.3,3.)
	sound.volume_db=-20.+f[11]*.0015+linear_to_db(maxf(.001,f[24]/.75))

func run_qa():
	await get_tree().process_frame
	var script=load("res://client/qa.gd").new()
	await script.run(self)
