extends SceneTree
## Eigene Lichtverteilung im Winkelraum. Die Bildmitte entspricht der Fahrzeuglängsachse.
func _initialize():
	var image = Image.create(512,512,false,Image.FORMAT_RGB8)
	var extent = tan(deg_to_rad(32.0))
	for y in 512:
		var down = ((y+0.5)/256.0-1.0)*extent
		for x in 512:
			var side = ((x+0.5)/256.0-1.0)*extent
			# Asymmetrische Hell-Dunkel-Grenze. Rechts liegt sie höher am Bankett.
			var edge = 0.011-clampf(side*0.23,0.0,0.040)
			var cutoff = smoothstep(edge-0.007,edge+0.008,down)
			var core = exp(-pow((side-0.022)/0.165,2)-pow((down-0.022)/0.032,2))
			var spread = exp(-pow(side/0.435,2)-pow((down-0.043)/0.122,2))
			var apron = exp(-pow(side/0.49,2)-pow(down/0.32,2))
			var energy = cutoff*(0.65*core+0.25*spread+0.095*apron)
			energy *= 1.0-smoothstep(0.47,extent,Vector2(side,down).length())
			image.set_pixel(x,y,Color(energy,energy,energy).linear_to_srgb())
	quit(image.save_png("res://rendering/abblendlicht.png"))
