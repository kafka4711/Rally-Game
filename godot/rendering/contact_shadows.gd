extends RefCounted
## Ein früher transparenter Durchgang multipliziert die Kontaktmaske ins beleuchtete HDR-Bild.
## Das Licht trägt die Fläche, damit Richtung und Sichtbarkeit bei Szenenwechseln zusammenpassen.

static func attach(sun: DirectionalLight3D):
	if DisplayServer.get_name() == "headless" or RenderingServer.get_current_rendering_method() != "forward_plus":
		return
	var surface = SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	for p in [Vector3(-1,-1,0), Vector3(3,-1,0), Vector3(-1,3,0)]:
		surface.add_vertex(p)
	var material = ShaderMaterial.new()
	material.shader = preload("res://rendering/contact_shadows.gdshader")
	material.render_priority = Material.RENDER_PRIORITY_MIN
	surface.set_material(material)
	var pass_mesh = MeshInstance3D.new()
	pass_mesh.name = "Kontaktschatten"
	pass_mesh.mesh = surface.commit()
	pass_mesh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	pass_mesh.gi_mode = GeometryInstance3D.GI_MODE_DISABLED
	sun.add_child(pass_mesh)
	RenderingServer.instance_set_ignore_culling(pass_mesh.get_instance(), true)
