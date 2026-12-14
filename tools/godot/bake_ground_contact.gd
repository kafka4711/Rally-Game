extends SceneTree
## Übernimmt Höhe (R) und Rauheit (G) der vorhandenen Fahrbahnmaterialien.
## B speichert die Verdeckung in kleinen Mulden, ohne feste Sonnenrichtung.

func _initialize():
	var track = load("res://assets/track.scn").instantiate()
	for item in [[7,"bankett"],[8,"schotter"],[9,"asphalt"]]:
		var mat = track.get_node("Teil%d" % item[0]).mesh.surface_get_material(0)
		var src: Image = mat.roughness_texture.get_image()
		if src.is_compressed(): src.decompress()
		src.convert(Image.FORMAT_RGBA8)
		var w = src.get_width()
		var h = src.get_height()
		var pixels = src.get_data()
		var result = Image.create_empty(w,h,false,Image.FORMAT_RGB8)
		for y in h:
			for x in w:
				var pos = 4*(y*w+x)
				var cover = 0.0
				for d in [Vector2i.RIGHT,Vector2i.DOWN,Vector2i.LEFT,Vector2i.UP]:
					var horizon = 0.0
					for radius in [2,6]:
						var nx = posmod(x+d.x*radius,w)
						var ny = posmod(y+d.y*radius,h)
						horizon = maxf(horizon,(pixels[4*(ny*w+nx)]-pixels[pos])/(radius*92.0))
					cover += minf(horizon,0.65)
				result.set_pixel(x,y,Color(pixels[pos]/255.0,pixels[pos+1]/255.0,1.0-cover*0.25))
		var path = "res://landscape/%s_relief.png" % item[1]
		if result.save_png(path) != OK:
			quit(1)
			return
		print(path)
	track.free()
	quit()
