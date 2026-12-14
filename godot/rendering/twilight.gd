extends RefCounted
## Je ein Tageslichtzustand für Strecke und Film. Grafikprofile ändern andere Eigenschaften.
const SCALE = preload("res://scripts/car.gd").SCALE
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
var in_film: bool

func _init(environment, source, particles, film = false):
	in_film = film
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
	apply_haze(field,false,null)

func changes():
	return {
		"ambient_light_color":Color("#a1b6ed"), "ambient_light_energy":ambient*(0.46 if RenderingServer.get_current_rendering_method() == "gl_compatibility" else 0.24),
		"volumetric_fog_density":0.00014, "volumetric_fog_ambient_inject":0.3,
		"volumetric_fog_temporal_reprojection_amount":0.38, "glow_intensity":0.62
	}

## Luftperspektive in Metern. Im Film und auf dem Rundkurs endet die Welt näher
## an der Kamera. Höhenangaben der Bergprüfungen beeinflussen die Sichtweite nicht.
func apply_haze(env: Environment, dusk: bool, water, open_stage = false):
	var wet = water!=null
	var snow = wet and water.snow
	var reach = 1050. if open_stage else (460. if in_film else 660.)
	if wet:
		reach = 340. if snow else 510.
		if in_film: reach *= .62
	if dusk: reach *= .78
	env.fog_enabled = true
	env.fog_mode = Environment.FOG_MODE_DEPTH
	env.fog_depth_begin = (10. if in_film else 16.)*SCALE
	env.fog_depth_end = reach*SCALE
	# Godot wendet die Potenz nach einem weichen S-Übergang an. Ein Exponent
	# nahe 0,5 lässt die ersten Baumreihen bereits leicht zurücktreten.
	env.fog_depth_curve = .48
	env.fog_density = .96 if wet else (.78 if in_film else .90)
	env.fog_sky_affect = .025
	env.fog_aerial_perspective = .43 if wet else .31
	env.fog_sun_scatter = 0. if wet else (.075 if dusk else .055)
	if wet:
		env.fog_light_color = Color("#748399") if dusk else Color("#c4d2df" if snow else "#a5b6c6")
		env.fog_light_energy = .41 if dusk else .86
	else:
		env.fog_light_color = Color("#907794") if dusk else Color("#bcc5ca" if in_film else "#b1cada")
		env.fog_light_energy = .48 if dusk else .88

func apply(dusk: bool, stage: Environment = null, water = null):
	var overcast = water!=null
	# Bei tiefem Sonnenstand oder Wolkendecke ist der Schlagschatten schwach.
	# Beide Scheinwerfer behalten ihre eigenen Schattenkarten und die volle Reichweite.
	if dusk:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
		sun.directional_shadow_max_distance = minf(sun_range,42.0*SCALE)
	elif overcast:
		sun.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
		sun.directional_shadow_max_distance = minf(sun_range,70.0*SCALE)
	else:
		sun.directional_shadow_mode = cascade_mode
		sun.directional_shadow_max_distance = sun_range
	sun.rotation = Vector3(-0.109,-1.92,0) if dusk else direction
	sun.light_color = Color("#ff9962") if dusk else sunlight
	sun.light_energy = energy*0.25 if dusk else energy
	sky.set_shader_parameter("twilight",dusk)
	sky.set_shader_parameter("sun_direction",sun.global_basis.z)
	sky.set_shader_parameter("overcast",overcast)
	var values = changes() if dusk else daylight.duplicate()
	apply_haze(field,dusk,water)
	if stage: apply_haze(stage,dusk,water,true)
	if overcast:
		sun.light_energy = energy*(.07 if dusk else .29)
		sun.light_color = Color("#cbd7e2")
		values.ambient_light_color = Color("#b8c5d8" if dusk else "#d2dfeb")
		values.ambient_light_energy = ambient*(.30 if dusk else .96)
		values.volumetric_fog_density = .00026
	for key in values:
		field.set(key,values[key])
		if stage: stage.set(key,values[key])
	effects.set_sun(sun,dusk)
