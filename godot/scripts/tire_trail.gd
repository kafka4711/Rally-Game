extends Node3D
## Wiederverwendbare Spurstücke mit gemeinsamem Querschnitt an den Anschlüssen.
const CAPACITY = 4000
const BLOCK_SIZE = 125
const S = 10.5
const MIN_LENGTH = 0.24*S
var cursor = 0
var blocks: Array[MultiMeshInstance3D] = []
var material = ShaderMaterial.new()
var anchors = PackedVector3Array()
var tangents = PackedVector3Array()
var load_at_start = PackedFloat32Array([0,0,0,0])
var meters = PackedFloat64Array([0,0,0,0])

func _ready():
	var section = SurfaceTool.new()
	section.begin(Mesh.PRIMITIVE_TRIANGLES)
	# Die beiden schmalen Scheitel bleiben auch im Streiflicht als Geometrie sichtbar.
	var columns = [-1.0,-0.87,-0.72,-0.56,-0.38,0.0,0.38,0.56,0.72,0.87,1.0]
	for row in 3:
		for col in columns.size():
			var t = float(row)/2.0
			var w = columns[col]
			section.set_uv(Vector2(t,w))
			section.add_vertex(Vector3(t,0,w))
			if row and col:
				var k = row*columns.size()+col
				for j in [k-1-columns.size(),k-columns.size(),k,k-1-columns.size(),k,k-1]: section.add_index(j)
	material.shader = preload("res://scripts/tire_trail.gdshader")
	material.render_priority = -4
	material.set_shader_parameter("grit",preload("res://landscape/schotter_relief.png"))
	var mesh = section.commit()
	for i in range(0,CAPACITY,BLOCK_SIZE):
		var block = MultiMeshInstance3D.new()
		block.material_override = material
		block.visibility_range_end = 96*S
		block.multimesh = MultiMesh.new()
		block.multimesh.transform_format = MultiMesh.TRANSFORM_3D
		block.multimesh.use_custom_data = true
		block.multimesh.mesh = mesh
		block.multimesh.instance_count = BLOCK_SIZE
		add_child(block)
		blocks.append(block)
	anchors.resize(4)
	tangents.resize(4)
	clear()

func clear():
	cursor = 0
	for block in blocks:
		block.multimesh.visible_instance_count = 0
	anchors.fill(Vector3.INF)
	meters.fill(0.0)

func interrupt(i: int):
	anchors[i] = Vector3.INF

func stamp(i: int, pos: Vector3, cross_axis: Vector3, pressure: float, surface: int):
	if not anchors[i].is_finite():
		anchors[i] = pos
		tangents[i] = cross_axis
		load_at_start[i] = pressure
		return
	if cross_axis.dot(tangents[i])<0.0: cross_axis = -cross_axis
	var chord = pos-anchors[i]
	var length = chord.length()
	if length < MIN_LENGTH: return
	# Spalten 1 und 2 kodieren die Querrichtungen an beiden Enden samt Querneigung.
	# Dadurch bleiben auch in einer gescherten Driftspur die Ränder verbunden.
	var basis = Basis(chord,Vector3.UP+cross_axis-tangents[i],tangents[i])
	var slot = cursor%BLOCK_SIZE
	var block = blocks[floori(float(cursor)/BLOCK_SIZE)]
	var multi = block.multimesh
	# Beim Umschlag die alten Grenzen verwerfen, damit vergangene Etappenstücke aus dem Sichtfeld fallen.
	var bounds = AABB(anchors[i],Vector3.ZERO).expand(pos).grow(0.35*S)
	multi.custom_aabb = bounds if slot==0 else multi.custom_aabb.merge(bounds)
	multi.set_instance_transform(slot,Transform3D(basis,anchors[i]))
	multi.set_instance_custom_data(slot,Color(meters[i],load_at_start[i],pressure,surface))
	multi.visible_instance_count = slot+1
	cursor = (cursor+1)%CAPACITY
	meters[i] = fposmod(meters[i]+length/S,64.0)
	anchors[i] = pos
	tangents[i] = cross_axis
	load_at_start[i] = pressure
