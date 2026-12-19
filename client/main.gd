extends Node3D
const Menu = preload("res://client/menu.gd")
const Stage = preload("res://client/stage.gd")
const CAR = preload("res://assets/vehicles/muscle68.glb")
var core := DriveCore.new()
var stage := Stage.new()
var camera := Camera3D.new()
var car := CAR.instantiate()
var ui := Menu.new()
var city := Node3D.new()
var chassis: Node3D
var driving := false
var paused := false
var japan := false
var cockpit := false
var color_index := 0
var lamps := []
var dragging := false
var sound := AudioStreamPlayer.new()
var colors := [Color("c82c12"),Color("c7d0d5"),Color("163d55"),Color("e69627"),Color("16211d")]
var wheels := []
var steer := []
var doors := []
var qa := false
var fault := false

func _ready():
	qa = "--qa" in OS.get_cmdline_user_args()
	if qa:
		for arg in OS.get_cmdline_user_args():
			if arg.begins_with("--size="):
				var dims=arg.trim_prefix("--size=").split("x")
				get_window().content_scale_size=Vector2i(int(dims[0]),int(dims[1]))
				get_window().content_scale_mode=Window.CONTENT_SCALE_MODE_VIEWPORT
	add_child(stage)
	add_child(city)
	add_child(car)
	add_child(camera)
	add_child(core)
	add_child(sound)
	camera.near = 0.045
	camera.far = 1160
	camera.fov = 34.
	chassis = car.get_node("muscle")
	for name_id in ["fl","fr","rl","rr"]:
		wheels.append(chassis.find_child("wheel_"+name_id,true,false))
	for name_id in ["fl","fr"]:
		steer.append(chassis.get_node("steer_"+name_id))
		doors.append(chassis.get_node("door_"+name_id))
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
	for side in [-1,1]:
		var tail := OmniLight3D.new()
		tail.position = Vector3(.49*side,.69,2.52)
		tail.omni_range=1.65
		tail.light_energy=1.1
		tail.light_color=Color("ff2b13")
		chassis.add_child(tail)
		var light := SpotLight3D.new()
		light.position = Vector3(.46*side,.68,-2.46)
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
	set_lights(true)
	paint()
	var dir = OS.get_user_data_dir()
	if qa:
		dir += "/qa"
		DirAccess.make_dir_recursive_absolute(dir)
	fault = not core.setup(dir)
	core.toggle("rain")
	prepare_engine()
	var layer := CanvasLayer.new()
	add_child(layer)
	layer.add_child(ui)
	ui.initialize(self, core, OS.has_feature("mobile") or "--mobile" in OS.get_cmdline_user_args())
	get_viewport().size_changed.connect(ui.rebuild)
	get_tree().auto_accept_quit = false
	if qa: run_qa()

func prepare_engine():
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
		var firing = 4*cycle + .22*sin(cycle)+.12*sin(2*cycle)
		var sample = .38*sin(firing)+.24*sin(2*firing)+.12*sin(3*firing)+.06*sin(5*firing)+.12*sin(cycle)
		pcm.encode_s16(i*2,roundi(sample*27000))
	wav.data = pcm
	sound.stream = wav

func set_lights(active:bool):
	for item in lamps:
		if item is Light3D:
			item.visible = active
		else:
			item.emission_enabled = active
			item.emission = Color("fff0d3")
			item.emission_energy_multiplier = 4.

func paint():
	stage.paint.set_shader_parameter("pigment",colors[color_index])

func load_world(which:bool,resume:bool):
	if not core.start(which,resume):
		fault = true
		ui.rebuild()
		return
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
	if event is InputEventKey and event.pressed and not event.echo and driving and not paused:
		if event.physical_keycode==KEY_R: core.recover()
		if event.physical_keycode==KEY_C: cockpit = not cockpit
	if not driving and event is InputEventMouseButton and not event.pressed: dragging=false

func _unhandled_input(event):
	if driving: return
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
	car.position = at
	var floor_mat = stage.road if driving else stage.asphalt
	floor_mat.set_shader_parameter("vehicle",Vector3(f[0],f[2],f[3]))
	car.rotation = Vector3(f[13],f[3],0)
	doors[0].rotation.y = -1.13*f[6]
	doors[1].rotation.y = 1.13*f[6]
	wheels[0].rotation.x=f[7]
	wheels[1].rotation.x=f[7]
	wheels[2].rotation.x=f[7]
	wheels[3].rotation.x=f[7]
	steer[0].rotation.y=f[8]
	steer[1].rotation.y=f[9]
	var basis_y = Basis(Vector3.UP,f[4])
	if driving:
		camera.h_offset=0.
		if cockpit:
			camera.global_transform=car.global_transform*Transform3D(Basis.IDENTITY,Vector3(-.38,1.14,.59))
		else:
			camera.position=at+basis_y*Vector3(0,2.52-f[13]*5.6,6.65)
			camera.look_at(at+basis_y*Vector3(0,.83+f[13]*5.,-4.8))
		if not paused: ui.telemetry(f)
	else:
		var ratio=get_viewport().get_visible_rect().size.aspect()
		var framing=clampf(1.80/ratio,.95,1.65)
		camera.position=at+basis_y*Vector3(0,1.58,-f[5]*framing*(1.12 if ui.mobile else 1.42))
		camera.look_at(at+Vector3.UP*(.40 if ui.mobile else .68))
		camera.h_offset=0.0 if ui.mobile else -1.08*framing
	var audible = ui.audio and not paused and (driving or f[11]>1000)
	if audible and not sound.playing: sound.play()
	if not audible and sound.playing: sound.stop()
	sound.pitch_scale=clampf(f[11]/2400.,.3,3.)
	sound.volume_db=-20.+f[11]*.0015

func run_qa():
	await get_tree().process_frame
	var script=load("res://client/qa.gd").new()
	await script.run(self)
