extends SceneTree
## Periodische 3D-Zellen für große Rundungen und kleinere Ausbrüche an der Staubkante.
const SIZE = 48

func lattice(n: int, rng: RandomNumberGenerator) -> PackedVector3Array:
	var points = PackedVector3Array()
	for i in n*n*n:
		points.append(Vector3(rng.randf(),rng.randf(),rng.randf())*0.82+Vector3.ONE*0.09)
	return points

func cellular(p: Vector3, n: int, points: PackedVector3Array) -> float:
	var cell = Vector3i((p*n).floor())
	var local = p*n-Vector3(cell)
	var closest = 2.0
	for z in range(-1,2):
		for y in range(-1,2):
			for x in range(-1,2):
				var i = posmod(cell.x+x,n)+n*(posmod(cell.y+y,n)+n*posmod(cell.z+z,n))
				closest = minf(closest,(Vector3(x,y,z)+points[i]-local).length_squared())
	return 1.0-smoothstep(0.09,1.03,sqrt(closest))

func _initialize():
	if DisplayServer.get_name()=="headless":
		push_error("Der Export der 3D-Textur benötigt ein Grafikfenster.")
		quit(1)
		return
	var rng = RandomNumberGenerator.new()
	rng.seed = 69287
	var broad = lattice(4,rng)
	var small = lattice(9,rng)
	var slices: Array[Image] = []
	for z in SIZE:
		var slice = Image.create_empty(SIZE,SIZE,false,Image.FORMAT_RG8)
		for y in SIZE:
			for x in SIZE:
				var p = (Vector3(x,y,z)+Vector3.ONE*0.5)/SIZE
				var q = p+0.045*Vector3(sin(TAU*(p.y+p.z)),sin(TAU*(p.z-p.x)),cos(TAU*(p.x+p.y)))
				slice.set_pixel(x,y,Color(cellular(q,4,broad),cellular(q,9,small),0))
		slices.append(slice)
	var texture = ImageTexture3D.new()
	var err = texture.create(Image.FORMAT_RG8,SIZE,SIZE,SIZE,false,slices)
	if err==OK: err=ResourceSaver.save(texture,"res://landscape/staubzellen.res",ResourceSaver.FLAG_COMPRESS)
	quit(err)
