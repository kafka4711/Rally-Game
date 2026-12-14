extends RefCounted
## Verrundete Blechkanten in realen Maßen, unabhängig vom Seitenverhältnis.
static func folded_case(size: Vector3, radius: float) -> ArrayMesh:
	var half_size = size/2
	var r = minf(radius,minf(half_size.x,minf(half_size.y,half_size.z))*0.85)
	var inner = half_size-Vector3.ONE*r
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for axis in 3:
		var u = (axis+1)%3
		var v = (axis+2)%3
		var us = [-half_size[u],-inner[u],inner[u],half_size[u]]
		var vs = [-half_size[v],-inner[v],inner[v],half_size[v]]
		for side in [-1,1]:
			for j in 3:
				for k in 3:
					for corner in ([0,2,1,1,2,3] if side == 1 else [0,1,2,1,3,2]):
						var p = Vector3.ZERO
						p[axis] = half_size[axis]*side
						p[u] = us[j+(corner%2)]
						p[v] = vs[k+(corner>>1)]
						var core = p.clamp(-inner,inner)
						var n = (p-core).normalized()
						# Die rote Komponente kennzeichnet die schmalen Außenkanten für Lackabrieb.
						var rim = absf(n[u])+absf(n[v])
						surface.set_color(Color(1.0-minf(rim,1.0),1,1))
						surface.set_normal(n)
						surface.add_vertex(core+n*r)
	surface.index()
	return surface.commit()
