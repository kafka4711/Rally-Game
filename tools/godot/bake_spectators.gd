extends SceneTree
## Eigene Figuren in Metern. Die zwei UV-Kanäle speichern Knochen, Elternknochen, Stoff und Rauheit.
const Rig = preload("./spectator_rig.gd")
enum { FIXED, JACKET, JEANS, SKIN }
var vertices = PackedVector3Array()
var normals = PackedVector3Array()
var colors = PackedColorArray()
var joints = PackedVector2Array()
var cloth = PackedVector2Array()
var indices = PackedInt32Array()
var joint: int
var side: int
var far_view: bool
const DARK = "242935"
const PALE = "ece9da"

func _initialize():
	call_deferred("run")

func run():
	if Rig.new().bake(root)!=OK:
		quit(1)
		return
	for style in 5:
		far_view = false
		person(style)
		var close = indices
		indices = PackedInt32Array()
		far_view = true
		person(style)
		var data = []
		data.resize(Mesh.ARRAY_MAX)
		data[Mesh.ARRAY_VERTEX] = vertices
		data[Mesh.ARRAY_NORMAL] = normals
		data[Mesh.ARRAY_COLOR] = colors
		data[Mesh.ARRAY_TEX_UV] = joints
		data[Mesh.ARRAY_TEX_UV2] = cloth
		data[Mesh.ARRAY_INDEX] = close
		var mesh = ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,data,[],{0.044:indices})
		mesh.custom_aabb = AABB(Vector3(-1.1,-0.15,-0.95),Vector3(2.56,2.58,1.9))
		print("Figur ",style," · Dreiecke nah ",close.size()/3," · fern ",indices.size()/3)
		if ResourceSaver.save(mesh,"res://assets/fan%d.res"%style,ResourceSaver.FLAG_COMPRESS)!=OK:
			quit(1)
			return
		for a in [vertices,normals,colors,joints,cloth,indices]: a.clear()
	quit()

# Querschnitte mit Höhe, Halbtiefe, Halbbreite, Längsversatz und optionaler Schattierung.
func rings(x,z,rows,color,fabric=FIXED,n=12,roughness=0.86):
	var start = vertices.size()
	if far_view: n = 6
	var dye = Color(color)
	for i in rows.size():
		var r = rows[i]
		var lo = rows[maxi(i-1,0)]
		var hi = rows[mini(i+1,rows.size()-1)]
		for j in n:
			var a = TAU*j/n
			var c = cos(a)
			var s = sin(a)
			var v = Vector3(x+r[3]+r[1]*c,r[0],z+r[2]*s)
			var normal = Vector3(c/r[1],0,s/r[2])
			normal.y = -((hi[3]-lo[3]+(hi[1]-lo[1])*c)*normal.x+(hi[2]-lo[2])*s*normal.z)/maxf(0.0001,hi[0]-lo[0])
			vertices.append(v)
			normals.append(normal.normalized())
			var shade = r[4] if r.size()>4 else 1.0
			# Unregelmäßige Stofffalten zwischen Bündchen und Nähten.
			if fabric in [JACKET,JEANS] and not far_view:
				shade *= 0.96+0.039*cos(5.0*a+r[0]*12.0)+0.02*sin(3.0*a+r[0]*15.0)
			colors.append(Color(dye.r*shade,dye.g*shade,dye.b*shade,Rig.weight(joint,v.y)))
			joints.append(Vector2(Rig.bone(joint,side),Rig.bone(maxi(0,Rig.PARENT[joint]),side)))
			cloth.append(Vector2(fabric,roughness))
			if i==0: continue
			var k = start+(i-1)*n+j
			var l = start+(i-1)*n+(j+1)%n
			indices.append_array(PackedInt32Array([k,l,k+n,l,l+n,k+n]))

func oval(x,y,z,rx,ry,rz,color,fabric=FIXED,n=10,roughness=0.86):
	var profile = []
	var count = 3 if far_view else 6
	for i in count+1:
		var lat = PI*(float(i)/count-0.5)
		var width = maxf(0.01,cos(lat))
		profile.append([y+ry*sin(lat),rx*width,rz*width,0,0.87+0.13*sin(lat)])
	rings(x,z,profile,color,fabric,n,roughness)

func seam(a,b,r,color):
	if far_view: return
	var first = vertices.size()
	rings(0,0,[[-0.5*a.distance_to(b),r,r,0],[0.5*a.distance_to(b),r,r,0]],color,FIXED,6)
	var rot = Basis(Quaternion(Vector3.UP,a.direction_to(b)))
	for j in range(first,vertices.size()):
		vertices[j] = (a+b)*0.5+rot*vertices[j]
		normals[j] = rot*normals[j]
		colors[j].a = Rig.weight(joint,vertices[j].y)

func person(style):
	for sign_ in [-1,1]:
		side = sign_
		var z = 0.109*side
		joint = Rig.FOOT
		rings(0,z,[[0.01,0.141,0.058,0.044,0.53],[0.038,0.15,0.065,0.044],[0.047,0.148,0.064,0.044]],"b7b7b3")
		rings(0,z,[[0.04,0.148,0.065,0.044],[0.093,0.14,0.063,0.041],[0.139,0.099,0.057,0.005],[0.18,0.071,0.052,-0.014]],"252934")
		joint = Rig.SHIN
		rings(0,z,[[0.118,0.084,0.08,-0.013,0.68],[0.16,0.09,0.079,-0.012],[0.22,0.076,0.071,-0.01,0.83],
			[0.35,0.09,0.082,-0.008],[0.459,0.077,0.072,0.016,0.82],[0.515,0.084,0.079,0.016]],"eeeef4",JEANS)
		joint = Rig.FOOT
		if not far_view:
			for i in 3: seam(Vector3(.066+i*.022,.118-i*.007,z-.034),Vector3(.066+i*.022,.118-i*.007,z+.034),.004,PALE)
		joint = Rig.THIGH
		rings(0,z,[[0.455,0.077,0.074,0.017],[0.495,0.089,0.082,0.02],[0.54,0.08,0.076,0.012,0.78],
			[0.733,0.11,0.098,0],[0.879,0.132,0.11,-0.014,0.83],[0.977,0.111,0.092,0,0.68]],"ffffff",JEANS)
		if not far_view:
			if style in [0,2]: oval(-.008,.722,z+side*.09,.061,.071,.013,"d9dce4",JEANS)
		arm(style)
	side = 0
	joint = Rig.HIP
	oval(-.025,.915,0,.135,.115,.203,"b7bac2",JEANS)
	joint = Rig.COAT
	coat(style)
	joint = Rig.HEAD
	head(style)

func arm(style):
	var z = side*.218
	joint = Rig.SLEEVE
	var sleeve_color = DARK if style==1 else ("cecfd2" if style==4 else "ffffff")
	var sleeve_type = FIXED if style==1 else JACKET
	rings(0,z,[[1.058,.048,.048,0,.65],[1.106,.084,.077,-.004],[1.15,.082,.075,0,.8],[1.26,.092,.084,0],
		[1.38,.095,.086,0],[1.44,.093,.083,0],[1.49,.07,.059,0],[1.51,.018,.017,0]],sleeve_color,sleeve_type)
	if not far_view and style in [0,2]:
		rings(0,z,[[1.294,.096,.088,0],[1.312,.097,.088,0]],PALE)
		rings(0,z,[[1.321,.097,.088,0],[1.381,.099,.09,0]],DARK if style%2 else "c3c5bf")
		oval(0,1.35,z+side*.089,.024,.021,.005,"de4e28")
	joint = Rig.WRIST
	rings(0,z,[[.821,.046,.048,0],[.874,.068,.066,0],[.914,.061,.061,0,.75],[1.024,.084,.075,0],
		[1.09,.075,.075,0,.8],[1.146,.058,.056,0]],sleeve_color,sleeve_type)
	if not far_view:
		rings(0,z,[[.812,.052,.049,0],[.852,.056,.056,0]],DARK)
		joint = Rig.HAND
		oval(.036,.774,z-side*.021,.021,.044,.022,"f6ebdf",SKIN)
	joint = Rig.HAND
	oval(0,.772,z,.045,.059,.034,"fcefe5",SKIN)
	if not far_view:
		for i in 4:
			oval(-.034+i*.021,.718+abs(i-1.6)*.008,z-side*.01,.011,.036,.014,"fcefe5",SKIN)
		if style==2 and side==1:
			# Ein Smartphone in der erhobenen Hand.
			oval(.012,.687,z,.042,.09,.009,DARK,FIXED,10,.23)
			oval(.029,.632,z+.009,.012,.012,.004,"61707a",FIXED,8,.12)

func coat(style):
	var width = 0.92 if style in [1,3] else 1.04
	var rows = [[.864,.141,.201,0,.61],[.898,.159,.219,0,.94],[.963,.164,.222,0],[1.026,.144,.207,0,.84],
		[1.12,.148,.2,0],[1.27,.161,.215,.006],[1.376,.161,.24,.01],[1.443,.149,.246,.007],[1.49,.12,.19,.006],[1.525,.092,.101,0,.67]]
	for r in rows: r[2] *= width
	if far_view: rows = [rows[0],rows[2],rows[4],rows[7],rows[9]]
	if style in [0,2]:
		var split = 2 if far_view else 6
		rings(0,0,rows.slice(0,split+1),"ffffff",JACKET,16)
		rings(0,0,rows.slice(split),DARK,FIXED,16)
	elif style==1 and not far_view:
		# Quer gesteppte Weste über dunklen Ärmeln.
		var vest = [rows[0]]
		for i in range(1,rows.size()):
			var r = rows[i]
			var last = rows[i-1]
			vest.append([lerpf(last[0],r[0],.54),maxf(last[1],r[1])+.008,maxf(last[2],r[2])+.008,r[3]])
			vest.append([r[0],r[1],r[2],r[3],.69])
		rings(0,0,vest,"f5f5f5",JACKET,16)
	else:
		rings(0,0,rows,"ffffff",JACKET,16)
	if not far_view:
		rings(0,0,[[.866,.148,.217*width,0],[.898,.166,.224*width,0]],DARK)
		if style in [0,2]:
			rings(.01,0,[[1.34,.166,.24*width,0],[1.358,.166,.245*width,0]],PALE)
		for j in range(1,rows.size()):
			var r = rows[j-1]
			var t = rows[j]
			seam(Vector3(r[1]+r[3]+.002,r[0],0),Vector3(t[1]+t[3]+.002,t[0],0),.006,PALE if style==3 else DARK)
		for sign_ in [-1,1]:
			seam(Vector3(.107,.972,.162*sign_*width),Vector3(.134,1.112,.093*sign_*width),.007,DARK)
		if style in [0,2]:
			oval(.155,1.282,-.083,.009,.021,.042,PALE)
			oval(.163,1.282,-.083,.004,.014,.025,"c4392b")
		if style==4:
			# Rucksack mit Tragegurten und aufgesetzter Tasche.
			oval(-.184,1.242,0,.108,.226,.173,"323e48")
			oval(-.252,1.173,0,.064,.11,.136,"465360")
			for sign_ in [-1,1]:
				seam(Vector3(.084,1.484,.12*sign_),Vector3(.146,1.338,.12*sign_),.023,DARK)
				seam(Vector3(.146,1.338,.12*sign_),Vector3(.046,1.074,.179*sign_),.022,DARK)
		else:
			oval(-.126,1.392,0,.101,.129,.182,"b6bdc2",JACKET)
	rings(0,0,[[1.456,.117,.127,.013,.64],[1.504,.138,.136,.01],[1.552,.115,.12,.006],[1.567,.083,.086,.01]],"eaa326" if style in [0,3] else "323740")

func head(style):
	var hair = ["392a25","563526","332920","8a583c","2e211d"][style]
	var beard = style in [0,4]
	rings(.008,0,[[1.507,.061,.061,0],[1.624,.058,.061,.012]],"d5bdad",SKIN)
	rings(0,0,[[1.546,.038,.043,.075,.69],[1.564,.073,.065,.044,.85],[1.604,.099,.085,.023],
		[1.648,.111,.095,.013],[1.686,.112,.094,.008,.94],[1.713,.117,.096,.008],[1.769,.103,.089,0],[1.804,.041,.045,-.012]],"fff5e9",SKIN,16)
	if beard:
		rings(0,0,[[1.523,.018,.039,.084],[1.555,.072,.062,.047],[1.603,.093,.087,.029],[1.631,.091,.083,.01]],hair)
	if not far_view:
		oval(.123,1.647,0,.022,.03,.017,"ffe2cd",SKIN)
		oval(.122,1.602,0,.006,.006,.03,"823e34")
		for sign_ in [-1,1]:
			oval(.005,1.643,.092*sign_,.02,.036,.014,"f2d5ca",SKIN)
			if style in [0,2,3]:
				oval(.115,1.679,.049*sign_,.018,.032,.05,"1a2734",FIXED,12,.17)
				seam(Vector3(.121,1.696,.073*sign_),Vector3(.0,1.68,.099*sign_),.006,DARK)
			else:
				oval(.114,1.674,.044*sign_,.007,.007,.015,"bfa898")
				oval(.12,1.674,.044*sign_,.004,.006,.007,"372c26")
				oval(.115,1.694,.044*sign_,.006,.006,.023,hair)
		if style in [0,2,3]: seam(Vector3(.125,1.687,-.03),Vector3(.125,1.687,.03),.005,DARK)
	oval(-.058,1.703,0,.068,.108,.096,hair)
	if style in [0,1]:
		var wool = "dc4826" if style==0 else "25364b"
		rings(-.006,0,[[1.717,.131,.111,0],[1.773,.126,.112,0],[1.812,.101,.092,-.005],[1.85,.041,.053,-.017],[1.856,.006,.008,-.017]],wool)
		if not far_view:
			rings(-.004,0,[[1.711,.134,.116,0],[1.746,.135,.116,0],[1.763,.13,.114,0]],wool)
			rings(-.004,0,[[1.746,.137,.117,0],[1.758,.137,.117,0]],PALE)
		if style==1: oval(-.029,1.871,0,.044,.044,.044,PALE)
	elif style==2:
		rings(0,0,[[1.71,.133,.107,0],[1.77,.129,.11,0],[1.81,.092,.084,-.014],[1.832,.006,.006,0]],"273446")
		oval(.119,1.724,0,.11,.012,.102,"242a3a")
		if not far_view: oval(.131,1.758,0,.006,.022,.03,"ffb837")
	elif style==3:
		oval(-.084,1.657,0,.071,.168,.104,hair)
		oval(-.157,1.599,0,.054,.142,.051,hair)
		oval(0,1.766,0,.132,.066,.104,hair)
		for sign_ in [-1,1]: oval(.026,1.68,sign_*.091,.052,.121,.023,hair)
	else:
		oval(-.006,1.767,0,.129,.066,.103,hair)
		if not far_view:
			for i in 6:
				oval(.084,1.787,.028*(i-2.5),.041,.035+.01*sin(i),.025,hair)
