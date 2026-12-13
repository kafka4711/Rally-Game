extends SceneTree
## Je zwei Zweigformen pro Baumart. Die Zeichnung erfolgt in doppelter Auflösung.
const SIZE = 768
var rng = RandomNumberGenerator.new()
var atlas = Image.create_empty(SIZE*2,SIZE*3,false,Image.FORMAT_RGBA8)
var offset: Vector2i

func stroke(a: Vector2,b: Vector2,width: float,color: Color):
	var steps = ceili(a.distance_to(b))
	for i in steps+1:
		var t = float(i)/maxi(steps,1)
		var center = Vector2i(a.lerp(b,t))
		var radius = int(width*(1.0-0.64*t))
		for y in range(-radius,radius+1):
			for x in range(-radius,radius+1):
				var pixel = center+Vector2i(x,y)
				if pixel.x>3 and pixel.x<SIZE-4 and pixel.y>3 and pixel.y<SIZE-4:
					atlas.set_pixelv(pixel+offset,color)

func foliage(a: Vector2,b: Vector2,kind: int,light: float):
	var axis = (b-a).normalized()
	var bark = Color("69513b")
	stroke(a,b,2,bark)
	var green = [Color("50734d"),Color("607b54"),Color("849748")][kind]
	var count = 8 if kind==2 else 22
	for i in count:
		var t = (i+rng.randf())/count
		var p = a.lerp(b,t)
		var side = -1.0 if i%2 else 1.0
		var d = axis.rotated(side*rng.randf_range(0.35,1.26))
		var color = green.lerp(Color("bdc86f"),0.19*t*t)*light*rng.randf_range(0.70,1.21)
		color.a = 1.0
		if kind==2:
			var length = rng.randf_range(13,34)
			var across = d.orthogonal()*length*rng.randf_range(0.21,0.44)
			for j in 17:
				var u = j/16.0
				var center = p+d*u*length
				var width = across*pow(maxf(0.0,sin(u*PI)),0.72)*(1.3-0.65*u)
				stroke(center-width,center+width,1.7,color)
			stroke(p,p+d*length*0.86,1,color.lightened(0.16))
		else:
			var length = rng.randf_range(10,24) if kind==0 else rng.randf_range(15,36)
			stroke(p,p+d*length,1.8,color)

func branch(kind: int):
	var foot = Vector2(384,762)
	var top = Vector2(384+rng.randf_range(-32,32),53)
	stroke(foot,top,7,Color("76573b"))
	var count = [19,14,13][kind]
	for i in count:
		var t = (i+rng.randf_range(0.3,0.8))/count
		var p = foot.lerp(top,t)
		var side = -1.0 if i%2 else 1.0
		var span = (34+248*pow(1-t,0.76)+72*sin(t*PI))*rng.randf_range(0.52,1.05)
		var end = p+Vector2(side*span,-minf(p.y-68,span*rng.randf_range(0.16,0.74)))
		var light = rng.randf_range(0.77,1.14)*(0.84+0.23*t)
		stroke(p,end,3,Color("735039"))
		for j in 8:
			var u = (j+0.4)/8.0
			var start = p.lerp(end,u)
			var d = (end-p).normalized().rotated((1 if j%2 else -1)*rng.randf_range(0.4,1.04))
			var tip = start+d*rng.randf_range(44,118)*(1.2-0.55*u)
			foliage(start,tip.clamp(Vector2(49,52),Vector2(716,715)),kind,light)
	foliage(foot.lerp(top,0.76),top,kind,1.1)

func _initialize():
	rng.seed = 63145
	for y in 3:
		for x in 2:
			offset = Vector2i(x,y)*SIZE
			branch(y)
	atlas.fix_alpha_edges()
	atlas.resize(SIZE,SIZE*3/2,Image.INTERPOLATE_BILINEAR)
	atlas.fix_alpha_edges()
	quit(atlas.save_png("res://landscape/zweige.png"))
