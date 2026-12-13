extends RefCounted
## Je ein Tageslichtzustand für Strecke und Film. Grafikprofile ändern andere Eigenschaften.
var sun: DirectionalLight3D
var effects
var field: Environment
var sky: ShaderMaterial
var daylight = {}
var direction: Vector3
var sunlight: Color
var energy: float
var ambient: float

func _init(environment, source, particles):
	field = environment
	sun = source
	effects = particles
	field.sky = field.sky.duplicate()
	sky = field.sky.sky_material.duplicate()
	field.sky.sky_material = sky
	direction = sun.rotation
	sunlight = sun.light_color
	energy = sun.light_energy
	ambient = field.ambient_light_energy
	for key in changes(): daylight[key] = field.get(key)

func changes():
	return {
		"ambient_light_color":Color("#a1b6ed"), "ambient_light_energy":ambient*(0.46 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0.24),
		"fog_light_color":Color("#706583"), "fog_light_energy":0.55,
		"volumetric_fog_density":0.00014, "volumetric_fog_ambient_inject":0.3,
		"volumetric_fog_temporal_reprojection_amount":0.38, "glow_intensity":0.62
	}

func apply(dusk: bool, stage: Environment = null):
	sun.rotation = Vector3(-0.109,-1.92,0) if dusk else direction
	sun.light_color = Color("#ff9962") if dusk else sunlight
	sun.light_energy = energy*0.25 if dusk else energy
	sky.set_shader_parameter("twilight",dusk)
	sky.set_shader_parameter("sun_direction",sun.global_basis.z)
	var values = changes() if dusk else daylight
	for key in values:
		field.set(key,values[key])
		if stage: stage.set(key,values[key])
	effects.set_sun(sun,dusk)
