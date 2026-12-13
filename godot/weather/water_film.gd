extends RefCounted
## Lokale Senken in Metern. Dieselbe periodische Höhenkarte dient Reifen und Shadern.
const SIZE = 512
const PERIOD = 54.0
const S = 10.5
var map: Image
var texture: ImageTexture
var roads = []

func _init():
	var noise = FastNoiseLite.new()
	noise.seed = 71309
	noise.frequency = .027
	noise.fractal_octaves = 5
	noise.fractal_gain = .52
	map = noise.get_seamless_image(SIZE,SIZE,false,false,.16)
	texture = ImageTexture.create_from_image(map)

func sample(pos: Vector2) -> float:
	var p = pos*(SIZE/(S*PERIOD))-Vector2(.5,.5)
	var ix = floori(p.x)
	var iz = floori(p.y)
	var x = posmod(ix,SIZE)
	var z = posmod(iz,SIZE)
	var next_x = (x+1)%SIZE
	var next_z = (z+1)%SIZE
	var a = lerpf(map.get_pixel(x,z).r,map.get_pixel(next_x,z).r,p.x-ix)
	var b = lerpf(map.get_pixel(x,next_z).r,map.get_pixel(next_x,next_z).r,p.x-ix)
	return smoothstep(.605,.78,lerpf(a,b,p.y-iz))

# Beim Streckenwechsel dürfen alte Materialien die Bergprüfung nicht im Speicher halten.
func animate(seconds):
	for i in range(roads.size()-1,-1,-1):
		var mat = roads[i].get_ref()
		if mat: mat.set_shader_parameter("wet_clock",seconds)
		else: roads.remove_at(i)

# Die Gelände- und Straßenabschnitte besitzen eigene Materialien pro Szene.
static func dress(parent, water):
	var offset = Vector2(parent.global_position.x,parent.global_position.z)/S
	for node in parent.find_children("*","MeshInstance3D",true,false):
		if not node.mesh: continue
		for i in node.mesh.get_surface_count():
			var mat = node.get_active_material(i)
			if not mat is ShaderMaterial: continue
			if mat.shader not in [preload("res://landscape/countryside.gdshader"),preload("res://stages/ground.gdshader")]: continue
			mat.set_shader_parameter("raining",water!=null)
			mat.set_shader_parameter("hollows",water.texture if water else null)
			if water:
				if mat.shader==preload("res://stages/ground.gdshader") or mat.get_shader_parameter("roadbed"):
					water.roads.append(weakref(mat))
				mat.set_shader_parameter("rain_origin",offset)
				mat.set_shader_parameter("wet_period",PERIOD)
