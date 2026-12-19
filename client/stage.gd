extends Node3D
const SUNSET = preload("res://assets/environment/industrial_sunset_02_2k.hdr")
const NIGHT = preload("res://assets/environment/modern_buildings_night_2k.hdr")
const PAINT = preload("res://client/paint.gdshader")
const ROAD = preload("res://client/asphalt.gdshader")

var env := Environment.new()
var sun := DirectionalLight3D.new()
var paint := ShaderMaterial.new()
var asphalt := ShaderMaterial.new()
var road := ShaderMaterial.new()
var ground := MeshInstance3D.new()
var sky_mat := PanoramaSkyMaterial.new()
var on_road := false

func _ready():
	var atmosphere := WorldEnvironment.new()
	atmosphere.environment = env
	add_child(atmosphere)
	env.background_mode = Environment.BG_SKY
	env.sky = Sky.new()
	env.sky.sky_material = sky_mat
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	env.fog_enabled = true
	env.fog_density = 0.0014
	env.fog_sky_affect = 0.02
	env.glow_enabled = true
	env.glow_intensity = 0.32
	if RenderingServer.get_current_rendering_method() == "forward_plus":
		env.ssr_enabled = true
		env.ssao_enabled = true
		env.ssao_radius = 1.05
		env.ssao_intensity = 2.8
	sun.shadow_enabled = true
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS
	sun.directional_shadow_max_distance = 85.
	sun.rotation_degrees = Vector3(-33,-53,0)
	var fill := DirectionalLight3D.new()
	fill.rotation_degrees=Vector3(-36,139,0)
	fill.light_color=Color("c3d6ff")
	fill.light_energy=0.85
	fill.light_specular=.32
	add_child(fill)
	add_child(sun)
	paint.shader = PAINT
	asphalt.shader = ROAD
	asphalt.set_shader_parameter("diffuse_map",preload("res://assets/environment/asphalt_02_diff_1k.jpg"))
	asphalt.set_shader_parameter("normal_map",preload("res://assets/environment/asphalt_02_nor_gl_1k.jpg"))
	asphalt.set_shader_parameter("rough_map",preload("res://assets/environment/asphalt_02_rough_1k.jpg"))
	road = asphalt.duplicate()
	road.set_shader_parameter("runway",true)
	ground.mesh = PlaneMesh.new()
	ground.mesh.size = Vector2(700,700)
	ground.material_override = asphalt
	add_child(ground)
	weather(false,true)

func weather(night:bool,rain:bool):
	sky_mat.panorama = NIGHT if night else SUNSET
	env.background_mode = Environment.BG_COLOR if night and on_road else Environment.BG_SKY
	env.background_color = Color("192839")
	env.background_energy_multiplier = 0.055 if night else 0.115
	env.ambient_light_color = Color("a6badf" if night else "cdd9f2")
	env.ambient_light_energy = 0.62 if night else 1.20
	env.fog_light_color = Color("172337" if night else "e5ccac")
	sun.light_color = Color("b8ccff" if night else "ffddb2")
	sun.light_energy = 0.24 if night else 1.5
	for mat in [asphalt,road,paint]:
		mat.set_shader_parameter("wetness",0.68 if rain else 0.0)
