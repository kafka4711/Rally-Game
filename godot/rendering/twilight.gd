extends RefCounted
## Je ein Tageslichtzustand für Strecke und Film. Grafikprofile ändern andere Eigenschaften.
var sun: DirectionalLight3D
var effects
var field: Environment
var sky: ShaderMaterial
var daylight = {}
var direction: Vector3
var sun_range: float
var cascade_mode: int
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
	sun_range = sun.directional_shadow_max_distance
	cascade_mode = sun.directional_shadow_mode
	sunlight = sun.light_color
	energy = sun.light_energy
	ambient = field.ambient_light_energy
	for key in changes(): daylight[key] = field.get(key)

func changes():
	return {
		"ambient_light_color":Color("#a1b6ed"), "ambient_light_energy":ambient*(0.46 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0.24),
		"fog_aerial_perspective":0.0, "fog_light_color":Color("#706583"), "fog_light_energy":0.55,
		"volumetric_fog_density":0.00014, "volumetric_fog_ambient_inject":0.3,
		"volumetric_fog_temporal_reprojection_amount":0.38, "glow_intensity":0.62
	}

func apply(dusk: bool, stage: Environment = null, rain = false):
	# Bei tiefem Sonnenstand oder Wolkendecke ist der Schlagschatten schwach.
	# Beide Scheinwerfer behalten ihre eigenen Schattenkarten und die volle Reichweite.
	if dusk:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = minf(sun_range,42.0*10.5)
	elif rain:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = minf(sun_range,70.0*10.5)
	else:
		sun.directional_shadow_mode = cascade_mode
		sun.directional_shadow_max_distance = sun_range
	sun.rotation = Vector3(-0.109,-1.92,0) if dusk else direction
	sun.light_color = Color("#ff9962") if dusk else sunlight
	sun.light_energy = energy*0.25 if dusk else energy
	sky.set_shader_parameter("twilight",dusk)
	sky.set_shader_parameter("sun_direction",sun.global_basis.z)
	sky.set_shader_parameter("overcast",rain)
	var values = changes() if dusk else daylight.duplicate()
	field.fog_depth_begin = 320 if rain else 1800
	field.fog_depth_end = 3950 if rain else 8900
	if stage:
		stage.fog_depth_begin = 520 if rain else 3500
		stage.fog_depth_end = 7900 if rain else 85000
	if rain:
		sun.light_energy = energy*(.07 if dusk else .29)
		sun.light_color = Color("#cbd7e2")
		values.ambient_light_color = Color("#b8c5d8" if dusk else "#d2dfeb")
		values.ambient_light_energy = ambient*(.30 if dusk else .96)
		values.fog_light_color = Color("#687790" if dusk else "#a5b3c1")
		values.fog_aerial_perspective = .92
		values.fog_light_energy = .41 if dusk else .88
		values.volumetric_fog_density = .00026
	for key in values:
		field.set(key,values[key])
		if stage: stage.set(key,values[key])
	effects.set_sun(sun,dusk)
