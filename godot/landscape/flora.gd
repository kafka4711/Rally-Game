extends RefCounted
## Pflanzen in Metern und Felsen mit Einheitsdurchmesser. Negative Höhen versenken die Wurzel im Hang.

static func surface():
	var s = SurfaceTool.new()
	s.begin(Mesh.PRIMITIVE_TRIANGLES)
	return s

static func finish(s):
	var m = StandardMaterial3D.new()
	m.vertex_color_use_as_albedo = true
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.roughness = 0.96
	m.metallic_specular = 0.12
	var mesh = s.commit()
	mesh.surface_set_material(0,m)
	return mesh

static func vertex(s,p,n,c):
	s.set_normal(n)
	s.set_color(c)
	s.add_vertex(p)

## Gebogene, versetzte Zweigflächen geben den gezeichneten Halmen auch von oben Tiefe.
static func plant(panel,mat):
	var s = surface()
	for i in 5:
		var az = i*2.4
		var forward = Vector3(cos(az),0,sin(az))
		var across = forward.cross(Vector3.UP)
		var width = 0.52 if panel == 2 else 0.43
		var h = 0.69 if panel == 2 else 0.54
		var offset = forward*0.09
		for strip in 2:
			for corner in [[strip,0],[strip+1,0],[strip+1,1],[strip,0],[strip+1,1],[strip,1]]:
				var u = corner[0]*0.5
				var v = float(corner[1])
				var p = offset+across*(u-0.5)*width*2.0+forward*(absf(u-0.5)*0.20+0.07*v)
				s.set_uv(Vector2((panel+u)/3.0,1-v))
				s.set_normal(Vector3.UP)
				s.add_vertex(p+Vector3.UP*(v*h*(0.88+0.12*cos(az))-0.07))
	var mesh = s.commit()
	mesh.surface_set_material(0,mat)
	return mesh

static func boulder(rng,mat):
	var s = surface()
	var rings = []
	var segments = 9
	var radii = [0.33,0.51,0.39]
	var levels = [-0.29,0.10,0.31]
	for j in 3:
		var row = []
		for i in segments:
			var a = TAU*i/segments+j*0.16+rng.randf_range(-0.15,0.15)
			var radius = radii[j]*rng.randf_range(0.78,1.16)
			row.append(Vector3(cos(a)*radius,levels[j]+rng.randf_range(-0.085,0.085),sin(a)*radius))
		rings.append(row)
	for i in segments:
		var k = (i+1)%segments
		for j in 2:
			facet(s,rings[j][i],rings[j][k],rings[j+1][i])
			facet(s,rings[j][k],rings[j+1][k],rings[j+1][i])
		facet(s,rings[2][i],rings[2][k],Vector3(0.06,0.43,-0.05))
	var mesh = s.commit()
	mesh.surface_set_material(0,mat)
	return mesh

static func facet(s,a,b,c):
	var normal = (c-a).cross(b-a).normalized()
	for p in [a,b,c]:
		vertex(s,p,normal,Color.WHITE.darkened(clampf(0.18-p.y*0.44,0,0.35)))
