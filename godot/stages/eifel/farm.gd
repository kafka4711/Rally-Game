extends RefCounted
## Baukasten in Metern. Lokale Vorderseite +Z, Traufe entlang X.
const X = Vector3.RIGHT
const Y = Vector3.UP
const Z = Vector3.BACK
const SLATE = "46505a"
const STONE = "827b6e"
const WOOD = "593b30"
const TRIM = "ebdfc3"
const GLASS = "1c2a30"
const WIDTHS = [10.,8.,12.,13.,14.]
const DEPTHS = [7.,7.,7.,8.,8.]
var tool: SurfaceTool
var material = ShaderMaterial.new()

func _init():
	material.shader = preload("res://stages/eifel/farm.gdshader")
	material.set_shader_parameter("grain",preload("res://landscape/bodenrelief.png"))
	material.set_shader_parameter("patina",preload("res://stages/eifel/patina.png"))

func begin():
	tool = SurfaceTool.new()
	tool.begin(Mesh.PRIMITIVE_TRIANGLES)
	tool.set_material(material)

func finish():
	tool.index()
	return tool.commit()

func face(a: Vector3,b: Vector3,c: Vector3,d: Vector3,tint: String,kind = 0):
	var u = (b-a).normalized()
	var n = u.cross(c-a).normalized()
	var v = n.cross(u)
	tool.set_color(Color(tint).srgb_to_linear())
	# Fester Lichtwert pro Fensterscheibe. Alle Eckpunkte teilen dieselbe Helligkeit.
	tool.set_uv2(Vector2(kind,(a+c).dot(Vector3(.73,1.3,-.24))*.5 if kind==4 else 0.))
	tool.set_normal(n)
	for p in ([a,c,b] if d==c else [a,c,b,a,d,c]):
		tool.set_uv(Vector2((p-a).dot(u),(p-a).dot(v)))
		tool.add_vertex(p)

func box(p: Vector3,size: Vector3,tint: String,kind = 0,rot = Basis.IDENTITY):
	var x = rot.x*size.x*.5
	var y = rot.y*size.y*.5
	var z = rot.z*size.z*.5
	for s in [-1,1]:
		var a = p+(z-x)*s-y
		face(a,a+2*x*s,a+2*x*s+2*y,a+2*y,tint,kind)
		a = p+(x+z)*s-y
		face(a,a-2*z*s,a-2*z*s+2*y,a+2*y,tint,kind)
		a = p-x+(y+z)*s
		face(a,a+2*x,a+2*x-2*z*s,a-2*z*s,tint,kind)

func beam(a,b,w,tint):
	var axis = a.direction_to(b)
	var side = axis.cross(Z if absf(axis.z)<.95 else X).normalized()
	box((a+b)*.5,Vector3(a.distance_to(b),w,w),tint,3,Basis(axis,side,axis.cross(side)))

func roof(w,d,h,rise,color):
	for sign_side in [-1,1]:
		var s = float(sign_side)
		var a = X*w*.5*s+Y*h-Z*d*.5*s
		var b = a+Z*d*s
		var peak = (a+b)*.5+Y*rise
		face(b,a,peak,peak,color)
		var slope = Vector3(0,rise,-d*.5*s)
		var rot = Basis(X*s,slope.normalized(),(X*s).cross(slope).normalized())
		box(Vector3(0,h+rise*.5,d*.25*s)-slope.normalized()*.20,
			Vector3(w+.72,slope.length()+.50,.19),SLATE,1,rot)
		beam(a-slope.normalized()*.42+X*s*.34,peak+X*s*.34,.19,WOOD)
		beam(b-Vector3(0,rise,d*.5*s).normalized()*.42+X*s*.34,peak+X*s*.34,.19,WOOD)
		box(Y*(h-.25)+Z*(d*.5+.35)*s,Vector3(w+.75,.12,.15),"323638")
	box(Y*(h+rise+.09),Vector3(w+.86,.17,.22),"555961")

func window(p,rot,shutter):
	box(p,Vector3(1.14,1.57,.14),STONE,2,rot)
	box(p+rot.z*.08,Vector3(.93,1.31,.05),GLASS,4,rot)
	box(p+rot.z*.13,Vector3(.062,1.32,.055),TRIM,0,rot)
	for y in [-.23,.27]:
		box(p+rot.z*.13+Y*y,Vector3(.95,.055,.05),TRIM,0,rot)
	box(p+rot.z*.08-Y*.78,Vector3(1.29,.1,.31),TRIM,0,rot)
	if shutter:
		for s in [-1,1]:
			var q = p+rot.x*.79*s+rot.z*.065
			box(q,Vector3(.42,1.51,.075),shutter,3,rot)
			for y in [-.48,.48]:
				box(q+Y*y+rot.z*.054,Vector3(.4,.09,.04),"303635",0,rot)

func house(style):
	begin()
	var barn = style==3
	var w = WIDTHS[style]
	var d = DEPTHS[style]
	var h = 5. if barn else 5.85
	var color = ["eee4cd","d9d3ba","f4e3bf","928575"][style]
	var timber = "883f32" if style==0 else WOOD
	var shutters = ["38574e","4c6475","764839",""][style]
	box(Y*(h*.5-.25),Vector3(w,h+.5,d),color,2 if barn else 0)
	box(-Y*.24,Vector3(w+.14,1.5,d+.14),STONE,2)
	roof(w,d,h,3.55,color)
	if not barn:
		var stack = Vector3(w*.26,h+3.,.94)
		box(stack,Vector3(.78,2.95,.77),"895b48",2)
		box(stack+Y*1.48,Vector3(.94,.15,.95),SLATE)
	for j in 4:
		var rot = Basis(Y,j*PI*.5)
		var span = w if j%2==0 else d
		var p = rot.z*(d if j%2==0 else w)*.5
		if j%2==1:
			window(p+Y*(h+1.12),rot,"")
			for s in [-1,1]:
				beam(p+rot.x*3.2*s+Y*h,p+rot.x*s*.87+Y*(h+2.35),.17,timber)
		if barn:
			if j%2==0:
				for x in [-3.1,3.1]:
					var door = p+rot.x*x+Y*2.15
					for i in 12:
						box(door+rot.x*(i-5.5)*.37+rot.z*.097,Vector3(.35,4.36,.16),"854332",3,rot)
					for s in [-1,1]:
						beam(door+rot.z*.22-Y*1.9,door+rot.z*.22+rot.x*s*2.11+Y*1.9,.18,WOOD)
					for y in [-1.95,1.95]:
						box(door+Y*y+rot.z*.22,Vector3(4.5,.19,.16),WOOD,3,rot)
			continue
		var bays = 3 if span<11 else 5
		if style!=1:
			for y in [.6,2.95,5.63]:
				box(p+Y*y,Vector3(span+.21,.19,.185),timber,3,rot)
			for i in range(bays+1):
				var x = span*(float(i)/bays-.5)
				box(p+rot.x*x+Y*3.13,Vector3(.18,5.19,.18),timber,3,rot)
			for s in [-1,1]:
				var foot = p+rot.x*s*(span*.5-.09)
				beam(foot+Y*3.,foot-rot.x*s*.91+Y*5.61,.14,timber)
		for i in bays:
			var center = p+rot.x*span*((i+.5)/bays-.5)
			if i==bays/2 and j%2==0:
				box(center+Y*1.21,Vector3(1.55,2.61,.24),STONE,2,rot)
				box(center+Y*1.13+rot.z*.14,Vector3(1.22,2.34,.1),shutters,3,rot)
				box(center+Y*1.08+rot.z*.21-rot.x*.42,Vector3(.19,.035,.063),"e2ae53",0,rot)
				box(center+Y*1.82+rot.z*.21,Vector3(.87,.45,.05),GLASS,4,rot)
				box(center+rot.z*.41,Vector3(1.77,.28,.84),STONE,2,rot)
			else:
				window(center+Y*1.72+rot.z*.065,rot,shutters)
			window(center+Y*4.29+rot.z*.065,rot,shutters if style==1 else "")
			if j%2==0 and i%2==0:
				var pot = center+rot.z*.32+Y*3.44
				box(pot,Vector3(1.17,.23,.27),"91432c",2,rot)
				for k in 8:
					var petal = pot+rot.x*(k-3.5)*.146
					box(petal+Y*.165,Vector3(.19,.19,.26),"405724",0,rot.rotated(Y,k*.7))
					box(petal+Y*(.22+.073*sin(k*2))+rot.z*.117,Vector3(.128,.11,.14),
						"be1c34" if k%3 else "e46a58",0,rot.rotated(X,k*.5))
		if j%2==0:
			box(p+rot.x*(span*.5-.24)+rot.z*.18+Y*2.75,Vector3(.11,5.55,.11),"4b4945",0,rot)
	return finish()

func chapel():
	begin()
	box(Y*3.16,Vector3(14,7.8,8),"eee3ca")
	box(Vector3.ZERO,Vector3(14.25,1.55,8.2),STONE,2)
	roof(14,8,7.06,4.1,"eee3ca")
	for s in [-1,1]:
		for i in 4:
			var p = Vector3(-4.9+2.86*i,3.76,s*4.)
			box(p,Vector3(1.37,4.05,.21),STONE,2)
			box(p+Z*.13*s,Vector3(1.,3.55,.07),GLASS,4)
			box(p+Z*.185*s,Vector3(.07,3.55,.07),TRIM)
			for y in [-.8,.4,1.36]:
				box(p+Z*.18*s+Y*y,Vector3(1.,.07,.05),TRIM)
	# Eingang im Westgiebel mit Stufen, Portal und Rosette.
	box(-X*7.04+Y*1.74,Vector3(.29,3.8,2.7),STONE,2)
	box(-X*7.21+Y*1.62,Vector3(.14,3.4,2.14),WOOD,3)
	for j in 3:
		box(-X*(7.27+j*.34)+Y*(.30-j*.14),Vector3(.48,.21,2.64),STONE,2)
	for i in 12:
		var rot = Basis(X,TAU*i/12)
		box(-X*7.05+Y*5.61+rot.y*1.07,Vector3(.18,.24,.63),STONE,2,rot)
		box(-X*7.02+Y*5.61+rot.y*.49,Vector3(.1,1.,.51),GLASS,4,rot)
	var foot = X*6.7
	box(foot+Y*7.,Vector3(5.1,16.,5.1),"ddd6bd")
	for y in [.3,10.,14.92]:
		box(foot+Y*y,Vector3(5.46,.42,5.46),STONE,2)
	for j in 4:
		var rot = Basis(Y,PI*.5*j)
		for x in [-.58,.58]:
			var bell = foot+rot.z*2.58+rot.x*x+Y*12.47
			box(bell,Vector3(.83,2.72,.12),"2b2924",0,rot)
			for k in 8:
				box(bell+rot.z*.08+Y*(k*.33-1.19),Vector3(.89,.1,.16),WOOD,3,rot)
		var rim = foot+Y*15.1+rot.z*2.94
		var tip = foot+Y*26.
		face(rim-rot.x*2.94,rim+rot.x*2.94,tip,tip,SLATE,1)
	beam(foot+Y*25.8,foot+Y*27.9,.13,"322823")
	beam(foot+Y*27.2-X*.52,foot+Y*27.2+X*.52,.14,"322823")
	return finish()

func bale():
	begin()
	for i in 20:
		var a = Vector3(cos(i*PI*.1),sin(i*PI*.1),0)*.79
		var b = Vector3(cos((i+1)*PI*.1),sin((i+1)*PI*.1),0)*.79
		face(a-Z*.64,b-Z*.64,b+Z*.64,a+Z*.64,"c59b56",5)
		for s in [-1,1]:
			var end = Z*.64*s
			var edge = end+(a if s==1 else b)
			var tip = end+(b if s==1 else a)
			face(end,edge,tip,tip,"d6ae61" if s==1 else "bd9047",5)
	return finish()

func fence():
	begin()
	box(-X*1.25+Y*.47,Vector3(.14,1.42,.15),"786049",3)
	for y in [.46,.91]:
		box(Y*y,Vector3(2.52,.146,.1),"987350",3)
	return finish()

func wall():
	begin()
	box(Y*.21,Vector3(2.52,1.19,.46),"756f63",2)
	box(Y*.84,Vector3(2.55,.14,.56),"504d45",1)
	box(Y*.40-X*1.07,Vector3(.47,1.38,.58),"92887a",2)
	box(Y*1.13-X*1.07,Vector3(.57,.14,.66),"625c55",1)
	return finish()

func signpost():
	begin()
	for i in 12:
		var a = Basis(Y,i*TAU/12)*Z*.0375
		var b = Basis(Y,(i+1)*TAU/12)*Z*.0375
		face(a-Y*.15,b-Y*.15,b+Y,a+Y,"999e9b",7)
	return finish()

func lantern():
	begin()
	box(Y*1.84,Vector3(.105,3.72,.105),"242a27")
	box(Y*.36,Vector3(.26,.94,.26),"343834")
	box(Y*3.76,Vector3(.49,.13,.49),"2b2e2f")
	box(Y*4.1,Vector3(.355,.62,.355),"f8eabd",6)
	for s in [-1,1]:
		for t in [-1,1]:
			box(Vector3(.19*s,4.1,.19*t),Vector3(.04,.65,.04),"282d2e")
	box(Y*4.43,Vector3(.57,.1,.57),"282d2e")
	box(Y*4.55,Vector3(.34,.17,.34),"353a3b")
	return finish()
