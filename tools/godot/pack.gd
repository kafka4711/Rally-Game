extends SceneTree
## Wandelt die Geometrie, Instanzen und Texturen des Offline-Exports in Godot-Szenen um.

var meshes: Array
var materials: Array

func _initialize():
	if DisplayServer.get_name() == "headless":
		push_error("Bitte mit Grafiktreiber starten. Der Dummy-Renderer speichert keine Instanztransformationen.")
		quit(1)
		return
	var source = OS.get_cmdline_user_args()[0]
	var ids = OS.get_cmdline_user_args().slice(1)
	if ids.is_empty(): ids = PackedStringArray(["track", "groupB", "compact", "wrc", "wrc27"])
	for id in ids:
		var data = JSON.parse_string(FileAccess.get_file_as_string(source.path_join(id + ".json")))
		var textures = read_textures(data)
		materials.clear()
		for m in data.materials:
			var mat = StandardMaterial3D.new()
			mat.resource_name = m.get("name", "")
			mat.albedo_color = Color(m.color, m.alpha)
			if m.get("normal", -1) >= 0:
				mat.normal_enabled = true
				mat.normal_texture = textures[int(m.normal)]
				mat.roughness_texture = textures[int(m.surface)]
				mat.roughness_texture_channel = BaseMaterial3D.TEXTURE_CHANNEL_GREEN
				mat.vertex_color_use_as_albedo = true
				if m.heightScale > 0:
					mat.heightmap_enabled = true
					mat.heightmap_texture = mat.roughness_texture
					mat.heightmap_scale = m.heightScale
			mat.roughness = m.rough
			mat.texture_repeat = m.repeat
			mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
			mat.metallic_specular = 0.35 if mat.normal_enabled or m.rough < 1.0 else 0.0
			if m.double: mat.cull_mode = BaseMaterial3D.CULL_DISABLED
			if m.tex >= 0: mat.albedo_texture = textures[int(m.tex)]
			if m.alpha < 1: mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			if m.cut > 0:
				mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR
				mat.alpha_scissor_threshold = m.cut
			materials.append(mat)
		meshes.clear()
		for geometry in data.meshes:
			meshes.append(make_mesh(geometry))
		var root = make_node(data.tree, null, null)
		var packed = PackedScene.new()
		assert(packed.pack(root) == OK)
		assert(ResourceSaver.save(packed, "res://assets/" + id + ".scn", ResourceSaver.FLAG_COMPRESS) == OK)
		root.free()
	quit()

func read_textures(data):
	var textures = []
	var ground_maps = {}
	for m in data.materials:
		if m.get("normal", -1) >= 0:
			for id in [m.tex, m.normal, m.surface]: ground_maps[int(id)] = true
	for i in data.textures.size():
		var bytes = Marshalls.base64_to_raw(data.textures[i])
		var image = Image.new()
		var error = image.load_jpg_from_buffer(bytes) if bytes[0] == 255 else image.load_png_from_buffer(bytes)
		assert(error == OK)
		if image.detect_alpha() != Image.ALPHA_NONE: image.fix_alpha_edges()
		image.generate_mipmaps()
		if ground_maps.has(i):
			# Die großen Pistenkarten einschließlich ihrer Mipmaps kompakt in der Szene ablegen.
			var texture = PortableCompressedTexture2D.new()
			texture.keep_compressed_buffer = true
			texture.create_from_image(image, PortableCompressedTexture2D.COMPRESSION_MODE_LOSSY, false, 0.94)
			textures.append(texture)
		else:
			textures.append(ImageTexture.create_from_image(image))
	return textures

func floats(encoded):
	return Marshalls.base64_to_raw(encoded).to_float32_array()

func make_mesh(g):
	var mesh = ArrayMesh.new()
	var pos = Marshalls.base64_to_raw(g.pos).to_vector3_array()
	var normals = Marshalls.base64_to_raw(g.normal).to_vector3_array()
	var uv = Marshalls.base64_to_raw(g.uv).to_vector2_array()
	for i in uv.size(): uv[i].y = 1.0 - uv[i].y
	var tint = floats(g.get("tint", ""))
	var colors = PackedColorArray()
	for i in range(0, tint.size(), 3):
		colors.append(Color(tint[i], tint[i+1], tint[i+2]))
	var indices = Marshalls.base64_to_raw(g.index).to_int32_array()
	for group in g.groups:
		var faces = indices.slice(int(group[0]), int(group[0] + group[1]))
		# Godot erwartet im Uhrzeigersinn gewickelte Dreiecke.
		for i in range(0, faces.size(), 3):
			var first = faces[i]
			faces[i] = faces[i + 2]
			faces[i + 2] = first
		var arrays = []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = pos
		arrays[Mesh.ARRAY_NORMAL] = normals
		if not uv.is_empty(): arrays[Mesh.ARRAY_TEX_UV] = uv
		arrays[Mesh.ARRAY_INDEX] = faces
		if not colors.is_empty(): arrays[Mesh.ARRAY_COLOR] = colors
		var mat = materials[int(group[2])]
		if mat.normal_enabled:
			# Tangenten erst nach UV-Spiegelung und Umkehrung des Drehsinns berechnen.
			var source = ArrayMesh.new()
			source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
			var surface = SurfaceTool.new()
			surface.create_from(source, 0)
			surface.generate_tangents()
			surface.commit(mesh)
		else:
			mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		if g.colors:
			mat = mat.duplicate()
			mat.vertex_color_use_as_albedo = true
		mesh.surface_set_material(mesh.get_surface_count() - 1, mat)
	return mesh

func transform_at(a, i):
	return Transform3D(Vector3(a[i], a[i+1], a[i+2]), Vector3(a[i+4], a[i+5], a[i+6]),
			Vector3(a[i+8], a[i+9], a[i+10]), Vector3(a[i+12], a[i+13], a[i+14]))

func make_node(n, parent, root):
	var result: Node3D
	if n.has("instances"):
		var multi = MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = n.has("colors")
		multi.mesh = meshes[int(n.mesh)]
		var transforms = floats(n.instances)
		multi.instance_count = transforms.size() / 16
		var colors = floats(n.get("colors", ""))
		for i in multi.instance_count:
			multi.set_instance_transform(i, transform_at(transforms, i * 16))
			if multi.use_colors:
				multi.set_instance_color(i, Color(colors[3*i], colors[3*i+1], colors[3*i+2]))
		result = MultiMeshInstance3D.new()
		result.multimesh = multi
	elif n.has("mesh"):
		result = MeshInstance3D.new()
		result.mesh = meshes[int(n.mesh)]
	else:
		result = Node3D.new()
	result.name = n.name
	result.transform = transform_at(n.transform, 0)
	if parent:
		parent.add_child(result)
		result.owner = root
	else:
		root = result
	for child in n.children: make_node(child, result, root)
	return result
