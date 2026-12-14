extends "res://scripts/course.gd"
## Fahrbahn und Hang teilen sich die Dreiecke mit der Darstellung.
const SCALE = 10.5
const CELL = 60.0*SCALE
var meta
var vertices: PackedVector3Array
var road_uv: PackedVector2Array
var faces = PackedInt32Array()
var surfaces: Array[PackedInt32Array] = []
var road_cells = {}
var terrain_cells = {}
var terrain_cell_size = CELL

func unpack(text):
	return Marshalls.base64_to_raw(text).decompress_dynamic(64*1024*1024,FileAccess.COMPRESSION_GZIP)

func _init(description):
	super(false)
	meta = description
	id = meta.id
	# Die engen Dorfkurven enthalten zehnmal mehr Straßenquerschnitte je Meter.
	if id == "eifel": terrain_cell_size = 10.0*SCALE
	open_stage = not meta.get("circuit",false)
	record_id = meta.get("record_id",id)
	var source = load("res://stages/%s_mesh.json" % id).data
	var scale_up = Transform3D(Basis.IDENTITY.scaled(Vector3.ONE*SCALE),Vector3.ZERO)
	vertices = scale_up*unpack(source.xyz).to_vector3_array()
	road_uv = unpack(source.road_uv).to_vector2_array()
	var line = scale_up*unpack(source.line).to_vector3_array()
	for p in line: points.append(Vector2(p.x,p.z))
	data = {"views":DATA.data.views,"surfaces":DATA.data.surfaces,
		"width":meta.extent[0]*SCALE,"height":meta.extent[1]*SCALE,"roadWidth":meta.road_width*SCALE,
		"vergeWidth":1.25*SCALE,"grid":[0,0,0,0,2*SCALE],"asphalt":[],"checkpoints":[]}
	data.asphalt.resize(points.size())
	data.asphalt.fill(meta.surface == "asphalt")
	if meta.has("asphalt_segments"):
		for i in range(int(meta.asphalt_segments[0]),int(meta.asphalt_segments[1])):
			data.asphalt[i] = true
	var segments = points.size()-1 if open_stage else points.size()
	for i in segments:
		var end = points[(i+1)%points.size()]
		index_bounds(road_cells,points[i].min(end)-Vector2.ONE*CELL,points[i].max(end)+Vector2.ONE*CELL,i)
	var last = 0
	var heading_at_gate = direction(0)
	for i in range(1,points.size()-2):
		var turning = absf(angle_difference(heading_at_gate,direction(i))) > 0.82
		if i-last >= 35 or (i-last >= 5 and turning):
			data.checkpoints.append(i)
			heading_at_gate = direction(i)
			last = i
	for encoded in source.faces:
		var indices = unpack(encoded).to_int32_array()
		surfaces.append(indices)
		faces.append_array(indices)
	for k in range(0,faces.size(),3):
		var a = vertices[faces[k]]
		var b = vertices[faces[k+1]]
		var c = vertices[faces[k+2]]
		var lo = a.min(b).min(c)
		var hi = a.max(b).max(c)
		index_bounds(terrain_cells,Vector2(lo.x,lo.z),Vector2(hi.x,hi.z),k,terrain_cell_size)

func index_bounds(table, lo, hi, index, size = CELL):
	for x in range(floori(lo.x/size),floori(hi.x/size)+1):
		for z in range(floori(lo.y/size),floori(hi.y/size)+1):
			var cell = Vector2i(x,z)
			if not table.has(cell): table[cell] = []
			table[cell].append(index)

func ground_at(x,z):
	x = clampf(x,0.1,data.width-0.1)
	z = clampf(z,0.1,data.height-0.1)
	var cell = Vector2i(floori(x/terrain_cell_size),floori(z/terrain_cell_size))
	for k in terrain_cells.get(cell,[]):
		var a = vertices[faces[k]]
		var b = vertices[faces[k+1]]-a
		var c = vertices[faces[k+2]]-a
		var det = b.x*c.z-b.z*c.x
		if absf(det) < 0.00001: continue
		var u = ((x-a.x)*c.z-(z-a.z)*c.x)/det
		var v = (b.x*(z-a.z)-b.z*(x-a.x))/det
		if u >= -0.0001 and v >= -0.0001 and u+v <= 1.0001:
			return Vector3((b.y*c.z-b.z*c.y)/det,a.y+b.y*u+c.y*v,(b.x*c.y-b.y*c.x)/det)
	return Vector3(0,meta.start_m*SCALE,0)

func direction(index):
	if not open_stage: return super.direction(posmod(index,points.size()))
	var i = clampi(index,0,points.size()-2)
	return (points[i+1]-points[i]).angle()

func nearest(x,z):
	var pos = Vector2(x,z)
	var candidates = road_cells.get(Vector2i(floori(x/CELL),floori(z/CELL)))
	if candidates == null: candidates = range(points.size()-1 if open_stage else points.size())
	var best = INF
	var progress = 0.0
	for i in candidates:
		var delta = points[(i+1)%points.size()]-points[i]
		var t = (pos-points[i]).dot(delta)/delta.length_squared()
		var approach = -30*SCALE/delta.length() if open_stage and i == 0 else 0.0
		var runout = 1+30*SCALE/delta.length() if open_stage and i == points.size()-2 else 1.0
		t = clampf(t,approach,runout)
		var d = pos.distance_squared_to(points[i]+t*delta)
		if d < best:
			best = d
			progress = i+clampf(t,0,1)
	# Erst im Vector2 kann die Position kurz vor der Linie auf die Punktzahl aufrunden.
	var near = Vector2(progress,sqrt(best))
	if not open_stage and near.x >= points.size(): near.x = 0.0
	return near

func surface_at_wheel(pos):
	if not road_cells.has(Vector2i((pos/CELL).floor())): return data.surfaces.grass
	return surface(nearest(pos.x,pos.y))
