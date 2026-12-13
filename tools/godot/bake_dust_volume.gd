extends SceneTree
## Integriert 3D-Dichte entlang der Blickrichtung, offline für vier Varianten mit je acht Phasen.
const TILE = 96
const FRAMES = 8
const VARIANTS = 4
const SLICES = 24

func _initialize():
	var image = Image.create_empty(TILE*FRAMES,TILE*VARIANTS,false,Image.FORMAT_RGB8)
	var noise = FastNoiseLite.new()
	noise.frequency = 1
	noise.fractal_octaves = 3
	for variant in VARIANTS:
		noise.seed = 713+variant*47
		for frame in FRAMES: bake_frame(image,noise,variant,frame)
	quit(image.save_png("res://landscape/staubvolumen.png"))

func bake_frame(image,noise,variant,frame):
	var age = float(frame)/(FRAMES-1)
	var density = PackedFloat32Array()
	density.resize(TILE*TILE)
	for y in range(2,TILE-2):
		for x in range(2,TILE-2):
			var u = (x+0.5)/TILE*2.0-1.0
			var v = (y+0.5)/TILE*2.0-1.0
			var total = 0.0
			for iz in SLICES:
				var p = Vector3(u,v,(iz+0.5)/SLICES*1.8-0.9)
				# Versetzte Wirbel rollen gegeneinander. Hochfrequentes Rauschen bricht ihren Rand auf.
				var a = 0.47*sin(2.6*p.y+variant)+0.66*age
				var q = Vector3(cos(a)*p.x-sin(a)*p.z,p.y,sin(a)*p.x+cos(a)*p.z)
				var broad = noise.get_noise_3dv(q*2.8+Vector3(0,age*0.55,0))
				var fine = noise.get_noise_3dv(q*8.6+Vector3(age*0.54,0,variant))
				var hull = minf(p.length()/0.69,(p-Vector3(-0.31,0.12,0.06)).length()/0.49)
				hull = minf(hull,(p-Vector3(0.31,-0.17,-0.09)).length()/0.47)
				total += smoothstep(-0.10,0.49,1.0-hull+broad*0.83+fine*0.22)*(0.72+0.4*broad)
			var rim = 1.0-smoothstep(0.84,0.98,maxf(absf(u),absf(v)))
			density[y*TILE+x] = (1.0-exp(-total*0.16))*rim
	for y in TILE:
		for x in TILE:
			var i = y*TILE+x
			var dx = density[y*TILE+maxi(x-1,0)]-density[y*TILE+mini(x+1,TILE-1)]
			var dy = density[mini(y+1,TILE-1)*TILE+x]-density[maxi(y-1,0)*TILE+x]
			var normal = Vector3(dx*8,dy*8,0.62).normalized()
			image.set_pixel(frame*TILE+x,variant*TILE+y,Color(density[i],normal.x*0.5+0.5,normal.y*0.5+0.5))
