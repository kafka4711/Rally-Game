extends SceneTree
## Einmalige Aufbereitung der beiden importierten WRC-Szenen. Alle Maße hier in Modellmetern.
var car: Node3D
var shell: Node3D
var modern: bool
var profiles = {}

# Die äußere Lackhaut in drei Projektionen für passgenaue Blenden, Fugen und Anbauteile.
func read_shell():
	profiles.clear()
	for part in shell.get_children():
		if not part is MeshInstance3D: continue
		var m = part.mesh.surface_get_material(0)
		if m.resource_name not in ["carpaint","livery1","livery2","livery3","flare","windowglass","glass"]: continue
		var a = part.mesh.surface_get_arrays(0)
		var points = a[Mesh.ARRAY_VERTEX]
		var ids = a[Mesh.ARRAY_INDEX]
		for i in range(0,ids.size(),3):
			var tri = [points[ids[i]],points[ids[i+1]],points[ids[i+2]]]
			for axis in 3:
				var p = (axis+1)%3
				var q = (axis+2)%3
				var lo = tri[0].min(tri[1]).min(tri[2])*12
				var hi = tri[0].max(tri[1]).max(tri[2])*12
				for u in range(floori(lo[p]),floori(hi[p])+1):
					for v in range(floori(lo[q]),floori(hi[q])+1):
						var key = Vector3i(axis,u,v)
						if not profiles.has(key): profiles[key] = []
						profiles[key].append(tri)

func depth(start: Vector3, direction: Vector3, fallback: float):
	var axis = direction.abs().max_axis_index()
	var key = Vector3i(axis,floori(start[(axis+1)%3]*12),floori(start[(axis+2)%3]*12))
	var best = -INF
	for tri in profiles.get(key,[]):
		var hit = Geometry3D.ray_intersects_triangle(start+direction*4,-direction,tri[0],tri[1],tri[2])
		if hit != null: best = maxf(best,hit.dot(direction))
	return best if is_finite(best) else fallback

# Farbe, Rauheit, Metallanteil und Leuchtstärke. Ein gemeinsames Gitter je Baugruppe.
const FINISH = {
	"seal":["11161b",0.63,0.0,0.0], "edge":["343d46",0.30,0.38,0.0],
	"alloy":["a3acb2",0.26,0.75,0.0], "chrome":["e2ecf6",0.14,0.72,0.0],
	"reflector":["596879",0.20,0.52,0.0], "projector":["203247",0.10,0.48,0.0],
	"white_led":["e1f3ff",0.18,0.14,0.7], "red_led":["fa2820",0.21,0.15,0.42],
	"ruby":["7a0a13",0.34,0.16,0.0], "amber":["ff8518",0.21,0.1,0.28],
	"mesh":["ffffff",0.54,0.32,0.0], "sidewall":["393939",0.84,0.0,0.0],
	"quarter":["26323f",0.14,0.24,0.0]
}
var materials = {}
var surfaces = {}
var wheel_metal: StandardMaterial3D

func grille_map():
	var image = Image.create_empty(128,74,false,Image.FORMAT_RGB8)
	for y in 74:
		for x in 128:
			var p = Vector2(float(x)/128,float(y)/74)
			var d = 10.0
			for c in [Vector2.ZERO,Vector2.ONE,Vector2.RIGHT,Vector2.DOWN,Vector2(0.5,0.5)]:
				var v = (p-c).abs()*Vector2(sqrt(3),1)
				d = minf(d,maxf(v.y,v.dot(Vector2(0.866,0.5))))
			var edge = smoothstep(0.39,0.47,d)
			var value = 0.042+0.03*pow(d*2,4)+edge*(0.15+0.065*sin(p.y*TAU*2))
			image.set_pixel(x,y,Color(value,value*1.04,value*1.10))
	image.generate_mipmaps()
	return ImageTexture.create_from_image(image)

func material(key):
	if not materials.has(key):
		var data = FINISH[key]
		var mat = StandardMaterial3D.new()
		mat.resource_name = "wrc_"+key
		mat.albedo_color = Color(data[0])
		mat.roughness = data[1]
		mat.metallic = data[2]
		mat.cull_mode = BaseMaterial3D.CULL_DISABLED
		if data[3]>0:
			mat.emission_enabled = true
			mat.emission = mat.albedo_color
			mat.emission_energy_multiplier = data[3]
		if key=="mesh": mat.albedo_texture = grille_map()
		if key=="quarter":
			mat.clearcoat_enabled = true
			mat.clearcoat = 0.81
			mat.clearcoat_roughness = 0.11
		materials[key] = mat
	return materials[key]

func triangle(key, a: Vector3, b: Vector3, c: Vector3, outward: Vector3):
	var hub = wheel_metal!=null and key!="sidewall"
	var slot = "hub" if hub else key
	if not surfaces.has(slot):
		var tool = SurfaceTool.new()
		tool.begin(Mesh.PRIMITIVE_TRIANGLES)
		tool.set_material(wheel_metal if hub else material(key))
		surfaces[slot] = tool
	var face = (c-a).cross(b-a)
	if face.length_squared()<1e-16: return
	var reverse = face.dot(outward)<0
	var st = surfaces[slot]
	if hub: st.set_color(material(key).albedo_color)
	st.set_normal(face.normalized()*(-1 if reverse else 1))
	for p in ([a,c,b] if reverse else [a,b,c]):
		if key=="mesh": st.set_uv(Vector2(p.z/0.039,p.y/0.0225))
		st.add_vertex(p)

func quad(key,a,b,c,d,normal):
	triangle(key,a,b,c,normal)
	triangle(key,a,c,d,normal)

func finish():
	var result = ArrayMesh.new()
	for tool in surfaces.values():
		tool.index()
		tool.commit(result)
	surfaces.clear()
	return result

func attach(parent, geometry, label):
	var node = MeshInstance3D.new()
	node.name = label
	node.mesh = geometry
	parent.add_child(node)
	node.owner = car

# Drehteile mit mehreren Radien für Lichtleiter, Felgenkanten und Befestigungen.
func turn(key, center, axis, r0, r1, length, segments=24):
	var u = Vector3.UP if absf(axis.y)<0.95 else Vector3.RIGHT
	var v = axis.cross(u)
	for i in segments:
		var a = TAU*i/segments
		var b = TAU*(i+1)/segments
		var p = u*cos(a)+v*sin(a)
		var q = u*cos(b)+v*sin(b)
		var tip = center+axis*length
		var n = (p+q)*0.5*length+axis*(r0-r1)
		quad(key,center+r0*p,center+r0*q,tip+r1*q,tip+r1*p,n)

func rod(key, a, b, radius, sides=6):
	var delta = b-a
	if delta.length_squared()<1e-10: return
	var axis = delta.normalized()
	var u = axis.cross(Vector3.UP if absf(axis.y)<0.95 else Vector3.RIGHT).normalized()
	var v = axis.cross(u)
	for i in sides:
		var p = (u*cos(TAU*i/sides)+v*sin(TAU*i/sides))*radius
		var q = (u*cos(TAU*(i+1)/sides)+v*sin(TAU*(i+1)/sides))*radius
		quad(key,a+p,b+p,b+q,a+q,p+q)

func face_point(sign_x, z, y, lift):
	var x = depth(Vector3(0,y,absf(z)),Vector3.RIGHT*sign_x,0)
	var limit = 1.988 if modern and sign_x>0 else (2.055 if modern else (2.165 if sign_x>0 else 2.075))
	if x<limit-0.32: x = limit
	if sign_x<0 and y>.85 and absf(z)<.6:
		# Unter den Leuchten reicht die Serienkarosserie bis in den Reflektor.
		x = maxf(x,2.025 if modern else 2.004)
	return Vector3((x+lift)*sign_x,y,z)

# Querschnitte mit je einem unteren und oberen Rand. Die Auflage folgt dem Lack.
func band(key, sign_x, sections, lift, steps=4):
	var last = []
	var walls = key in ["seal","ruby","edge"]
	var inset = Vector3.LEFT*sign_x*(lift+.006)
	for i in range(1,sections.size()):
		var start = sections[i-1]
		var end = sections[i]
		for j in range(0 if i==1 else 1,steps+1):
			var t = float(j)/steps
			var z = lerpf(start[0],end[0],t)
			var a = face_point(sign_x,z,lerpf(start[1],end[1],t),lift)
			var b = face_point(sign_x,z,lerpf(start[2],end[2],t),lift)
			if not last.is_empty():
				quad(key,last[0],last[1],b,a,Vector3.RIGHT*sign_x)
				if walls:
					quad(key,last[1],b,b+inset,last[1]+inset,Vector3.UP)
					quad(key,last[0],a,a+inset,last[0]+inset,Vector3.DOWN)
			if walls and (last.is_empty() or (i==sections.size()-1 and j==steps)) and absf(z)>.001:
				var normal = Vector3.BACK*signf(z)*(-1 if last.is_empty() else 1)
				quad(key,a,b,b+inset,a+inset,normal)
			last = [a,b]

func paired(key, direction, sections, lift, steps=4):
	for side in [-1,1]:
		var data = []
		for p in sections: data.append([side*p[0],p[1],p[2]])
		band(key,direction,data,lift,steps)

func projector(center, r, axis = Vector3.RIGHT):
	var sides = 12 if r<.031 else (16 if r<.05 else 24)
	turn("seal",center,axis,r,r*0.91,0.009,sides)
	turn("alloy",center+axis*0.009,axis,r*0.91,r*0.74,0.002,sides)
	turn("reflector",center+axis*0.011,axis,r*0.74,r*0.51,-0.006,sides)
	turn("projector",center+axis*0.005,axis,r*0.51,0,0.012,sides)
	turn("white_led",center+axis*0.016,axis,r*(0.39 if r<.031 else .21),0,0.002,12)

func front():
	var plate = shell.get_node("Teil36" if modern else "Teil50")
	if modern:
		paired("edge",1,[[0,.243,.562],[.334,.243,.562],[.395,.288,.524],[.397,.45,.49]],.015)
		paired("mesh",1,[[0,.265,.544],[.327,.265,.544],[.376,.301,.502]],.019)
		plate.position = Vector3(2.013,.395,0)
		paired("seal",1,[[.405,.31,.507],[.45,.274,.54],[.582,.274,.54],[.656,.315,.513],[.694,.377,.474]],.014)
		paired("mesh",1,[[.419,.33,.495],[.46,.287,.524],[.57,.287,.524],[.65,.33,.49]],.018)
		paired("seal",1,[[0,.606,.66],[.315,.608,.66],[.43,.625,.675],[.56,.632,.685]],.014)
		paired("seal",1,[[.28,.641,.655],[.44,.606,.681],[.66,.606,.747],[.75,.65,.763],[.79,.688,.744]],.021)
		paired("white_led",1,[[.306,.642,.65],[.46,.66,.67],[.67,.719,.731],[.753,.742,.75]],.034)
		for s in [-1,1]:
			projector(Vector3(2.024,.40,s*.50),.091)
			for z in [.53,.612]: projector(face_point(1,s*z,.653,.031),.034)
		for i in range(-2,3):
			var center = Vector3(1.82,.9254,i*.20)
			for s in [-1,1]:
				for h in [-1,1]:
					projector(center+Vector3(0,h*.029,s*.034),.030)
	else:
		paired("edge",1,[[0,.351,.617],[.335,.351,.617],[.49,.377,.498],[.513,.41,.456]],.021)
		paired("mesh",1,[[0,.368,.599],[.323,.368,.599],[.475,.393,.49],[.496,.415,.453]],.025)
		plate.position = Vector3(2.199,.46,0)
		paired("seal",1,[[0,.697,.737],[.397,.688,.743],[.5,.715,.742]],.026)
		paired("mesh",1,[[0,.704,.73],[.392,.698,.736]],.029)
		paired("seal",1,[[.32,.71,.734],[.488,.674,.76],[.655,.678,.798],[.744,.70,.819],[.797,.755,.806]],.026)
		paired("white_led",1,[[.347,.72,.729],[.50,.74,.752],[.656,.778,.79],[.754,.797,.807]],.035)
		paired("seal",1,[[.47,.454,.604],[.53,.406,.654],[.70,.422,.656],[.745,.457,.575]],.021)
		paired("mesh",1,[[.494,.462,.59],[.55,.429,.631],[.687,.443,.632],[.728,.475,.56]],.027)
		for s in [-1,1]:
			projector(face_point(1,s*.603,.55,.033),.055)
			for z in [.536,.629]: projector(face_point(1,s*z,.719,.034),.038)
		paired("amber",1,[[.703,.737,.745],[.747,.761,.768]],.039)

func rear():
	var plate = shell.get_node("Teil37" if modern else "Teil51")
	if modern:
		paired("seal",-1,[[0,.724,.884],[.264,.724,.884],[.312,.759,.869]],.003)
		plate.position.x = -2.064
		paired("ruby",-1,[[.445,.957,1.116],[.696,.96,1.115],[.777,.998,1.088]],.031)
		for h in [0,.044]:
			paired("red_led",-1,[[.465,.993+h,1.006+h],[.665,.993+h,1.006+h],[.735,1.020+h,1.033+h]],.045)
		paired("amber",-1,[[.58,.982,.988],[.678,.982,.988],[.733,1.001,1.008]],.045)
		paired("red_led",-1,[[0,.972,.981],[.342,.972,.981],[.47,.948,.96]],.022)
	else:
		plate.position = Vector3(-2.057,.742,0)
		paired("seal",-1,[[0,.674,.812],[.223,.674,.812],[.278,.718,.807]],.006)
		paired("ruby",-1,[[.373,.871,.997],[.659,.871,.997],[.766,.91,1.015]],.033)
		for h in [0,.037,.074]:
			paired("red_led",-1,[[.4,.89+h,.901+h],[.655,.89+h,.901+h],[.74,.921+h,.932+h]],.041)
		paired("chrome",-1,[[.431,.904,.923],[.558,.904,.923]],.044)
		paired("amber",-1,[[.607,.903,.921],[.655,.903,.921],[.722,.921,.94]],.045)

func seal_windows(part):
	# Nur freie Außenkanten der Scheiben einfassen. Doppelte UV- und Normalenpunkte zusammenführen.
	var a = part.mesh.surface_get_arrays(0)
	var pos = a[Mesh.ARRAY_VERTEX]
	var ids = a[Mesh.ARRAY_INDEX]
	var edges = {}
	for i in range(0,ids.size(),3):
		for j in 3:
			var p = pos[ids[i+j]]
			var q = pos[ids[i+(j+1)%3]]
			var u = p.snapped(Vector3.ONE*0.0005)
			var v = q.snapped(Vector3.ONE*0.0005)
			if u==v: continue
			var key = [u,v] if u<v else [v,u]
			if edges.has(key): edges.erase(key)
			else: edges[key] = [p,q]
	for edge in edges.values():
		rod("seal",edge[0],edge[1],.011,5)

func seam(path, axis, radius, lift):
	var last
	for i in range(1,path.size()):
		var n = ceili(path[i].distance_to(path[i-1])/.055)
		for j in range(0 if i==1 else 1,n+1):
			var p = path[i-1].lerp(path[i],float(j)/n)
			var d = depth(p,axis,-1)
			if d<.45:
				last = null
				continue
			p += axis*(d+lift)
			if last!=null and p.distance_to(last)<.105: rod("seal",last,p,radius,5)
			last = p

func body_lines():
	for s in [-1,1]:
		var axis = Vector3.BACK*s
		var aft = -.245 if modern else -.537
		var ahead = .766 if modern else .866
		seam([Vector3(aft,.995,0),Vector3(aft-.022,.512,0),Vector3(aft+.018,.375,0),
			Vector3(aft+.085,.353,0),Vector3(ahead-.068,.353,0),Vector3(ahead-.012,.414,0),
			Vector3(ahead,.971,0)],axis,.0034,.002)
		# Türgriff, Schloss und Sicke entlang der Gürtellinie.
		if modern:
			var grip = Vector3(aft+.19,.896,0)
			grip.z = s*(depth(grip,axis,.815)+.009)
			rod("seal",grip-Vector3.RIGHT*.064,grip+Vector3.RIGHT*.064,.015)
			rod("edge",grip-Vector3.RIGHT*.05+axis*.012,grip+Vector3.RIGHT*.05+axis*.012,.008)
			turn("alloy",grip-Vector3.RIGHT*.049+axis*.015,axis,.006,0,.001,8)
		var rear = -1.14 if modern else -1.18
		seam([Vector3(rear,1.094 if modern else 1.05,0),Vector3(aft,1.021,0),Vector3(.32,.998,0),Vector3(.77,.982,0)],axis,.008,.002)
		# Hinterlüftete Verbreiterung und kleine Befestiger.
		if modern:
			var z = .928*s
			rod("edge",Vector3(-.406,.215,z),Vector3(.8,.215,z),.012,4)
			for x in [-.368,-.094,.18,.454,.728]:
				turn("alloy",Vector3(x,.26,z),axis,.005,0,.002,8)
		for axle in [-1,1]:
			for a in [0.59,1.57,2.55]:
				var foot = Vector3((1.315 if modern else 1.31)*axle+.464*cos(a),.358+.487*sin(a),0)
				var d = depth(foot,axis,0)
				if d>.89:
					turn("edge",foot+axis*(d+.001),axis,.009,0,.001,8)
					turn("alloy",foot+axis*(d+.003),axis,.004,0,.002,6)
		# Schmale Endplatten tragen die Abschlusskante des Heckflügels.
		var z_end = .675 if modern else .694
		var end = axis*z_end
		var panel = [Vector3(-2.089,1.592,0),Vector3(-1.77,1.533,0),Vector3(-1.72,1.454,0),Vector3(-2.06,1.482,0)] if modern else [
			Vector3(-2.092,1.54,0),Vector3(-1.855,1.446,0),Vector3(-1.79,1.324,0),Vector3(-2.035,1.372,0)]
		quad("edge",end+panel[0],end+panel[1],end+panel[2],end+panel[3],axis)
		for i in 4: rod("seal",end+panel[i],end+panel[(i+1)%4],.006,4)
		for t in [.24,.73]:
			turn("alloy",end+panel[0].lerp(panel[3],.48).lerp(panel[1].lerp(panel[2],.48),t)+axis*.005,axis,.007,0,.002,8)
		# Haubenfugen, Schnellverschlüsse, Leitbleche.
		var nose = 1.74 if modern else 1.997
		seam([Vector3(.99,0,.568*s),Vector3(nose-.11,0,.596*s),Vector3(nose,0,.532*s),
			Vector3(nose,0,.001*s)],Vector3.UP,.003,.002)
		var lock = Vector3(nose-.13,0,.521*s)
		lock.y = depth(lock,Vector3.UP,.8)+.004
		turn("edge",lock,Vector3.UP,.029,0,.009,16)
		turn("chrome",lock+Vector3.UP*.009,Vector3.UP,.009,0,.003,8)
		if modern:
			for i in 5:
				var x = 1.226+i*.046
				var a = Vector3(x,0,.31*s)
				var b = Vector3(x-.04,0,(.498-i*.008)*s)
				var c = a.lerp(b,.5)
				a.y = depth(a,Vector3.UP,.9)+.008
				b.y = depth(b,Vector3.UP,.9)+.008
				c.y = depth(c,Vector3.UP,.9)+.008
				rod("seal",a,c,.016,5)
				rod("seal",c,b,.016,5)
		var bottom = .578 if modern else .64
		var limit = .717 if modern else .697
		seam([Vector3(0,1.13,s*(limit-.10)),Vector3(0,1.02,s*limit),Vector3(0,.866,s*limit),
			Vector3(0,bottom+.04,s*(limit-.037)),Vector3(0,bottom,s*(limit-.113)),Vector3(0,bottom,0)],Vector3.LEFT,.0034,.003)

func side_window(s):
	# Der Ausschnitt der hinteren Scheibe ist im Ausgangsnetz treppenförmig.
	# Ein umlaufender, zur Dachkante geneigter Rahmen deckt den Rand der Öffnung ab.
	var last = []
	var axis = Vector3.BACK*s
	for section in [[-1.066,1.215,1.286],[-1.025,1.157,1.327],[-.94,1.11,1.375],
			[-.79,1.087,1.414],[-.68,1.074,1.42],[-.45,1.043,1.424],[-.32,1.028,1.423],[-.226,1.022,1.418]]:
		var x = section[0]
		var lo = section[1]
		var hi = section[2]
		var rim = clampf((hi-lo)*.40,.015,.037)
		var lower = lo+rim
		var upper = hi-rim
		if x>-.24: lower = (lo+hi)*.5; upper = lower
		var strip = []
		for y in [lo,lower,upper,hi]:
			var width = .77-.31*(y-1.13)-.078*pow(maxf(0,-x-.72),1.8)
			var skin = depth(Vector3(x,y,0),axis,width)
			strip.append(Vector3(x,y,s*(maxf(skin,width)+.009)))
		if not last.is_empty():
			for j in 3:
				quad("quarter" if j==1 and x<-.24 else "seal",last[j],strip[j],strip[j+1],last[j+1],axis)
		last = strip

func cooling(s):
	var axis = Vector3.BACK*s
	# Lamellen an der Schulter des hinteren Kotflügels.
	var last = []
	for i in 9:
		var t = i/8.0
		var z = .936-.013*t
		var a = Vector3(-.84+.221*t,.711-.319*t,s*z)
		var b = Vector3(-.731+.178*t,.711-.319*t,s*z)
		if i>0: quad("seal",last[0],last[1],b,a,axis)
		if i%2==1: rod("edge",a+axis*.003,b+axis*.003,.008,4)
		last = [a,b]
	for i in 5:
		var x = -.833+i*.039
		rod("edge",Vector3(x,.919,s*.823),Vector3(x-.011,1.028,s*.823),.007,4)
	# Die seitliche Schürze schließt die Lücke zwischen Rücklicht und breitem Radhaus.
	var outside = Vector3(-1.954,.5,s*.839)
	var corner = Vector3(-2.07,.52,s*.783)
	var top = Vector3(-2.056,.952,s*.779)
	var shoulder = Vector3(-1.934,.877,s*.817)
	quad("seal",corner,outside,shoulder,top,Vector3(-1,0,s))
	quad("seal",top,corner,Vector3(-2.068,.536,s*.703),Vector3(-2.059,.948,s*.703),Vector3.LEFT)
	quad("edge",shoulder,outside,Vector3(-1.853,.5,s*.822),Vector3(-1.854,.869,s*.81),axis)
	for i in 5:
		var t = .14+.156*i
		var a = corner.lerp(top,t)+Vector3.LEFT*.009
		rod("edge",a,a-axis*.077,.01,5)
		rod("edge",a,outside.lerp(shoulder,t)+axis*.009,.01,5)

func undertray():
	# Splitter mit abgerundeten Ecken und einer Unterseite bis zur Schürze.
	var x = 2.037 if modern else 2.196
	var h = .163 if modern else .174
	for s in [-1,1]:
		var last = []
		for p in [[0,0],[.53,0],[.712,.029],[.778,.053],[.816,.10],[.84,.182],[.849,.318]]:
			var a = Vector3(x-p[1],h,s*p[0])
			var b = a+Vector3(-.012,.025,0)
			var c = a+Vector3(-.149,.152,0)
			var d = a+Vector3(-.175,.0,0)
			if not last.is_empty():
				quad("edge",last[0],last[1],b,a,Vector3.RIGHT)
				quad("seal",last[1],last[2],c,b,Vector3.UP)
				quad("seal",last[0],a,d,last[3],Vector3.DOWN)
				rod("edge",last[0],a,.006,4)
			last = [a,b,c,d]
		quad("seal",last[0],last[1],last[2],last[3],Vector3.BACK*s)
		# Seitlich und nach vorn geschlossener Heckabschluss, schräges Mittelstück.
		var top = .54 if modern else .377
		var lower = .264 if modern else .267
		var back = -2.062 if modern else -2.079
		var lip = Vector3(back,lower,0)
		var width = Vector3.BACK*s*.707
		var ridge = Vector3(back+.052,top,0)
		var bottom = Vector3(-1.74,.208,0)
		var overlap = Vector3(-1.806,top+.018,0)
		quad("seal",lip,lip+width,ridge+width,ridge,Vector3.LEFT)
		quad("seal",lip,lip+width,bottom+width,bottom,Vector3.DOWN)
		quad("edge",lip+width,ridge+width,overlap+width,bottom+width,Vector3.BACK*s)
		quad("seal",ridge,ridge+width,overlap+width,overlap,Vector3.UP)
		rod("edge",lip,lip+width,.012,6)
		for z in [.152,.363,.574]:
			var p = lip+Vector3.BACK*s*z
			var foot = Vector3(-1.806,.186,p.z)
			quad("edge",p+Vector3(-.021,-.078,0),p+Vector3(-.014,.054,0),foot+Vector3(0,.122,0),foot,Vector3.BACK*s)
			rod("seal",p+Vector3(-.021,-.078,0),p+Vector3(-.014,.054,0),.009,4)
		if modern:
			cooling(s)
			side_window(s)
			for i in 3:
				var p = lip.lerp(ridge,.24+i*.23)+Vector3.LEFT*.009
				rod("edge",p,p+width*.93,.009,5)
	if modern:
		paired("seal",-1,[[0,.54,.678],[.61,.54,.678],[.697,.59,.65]],.014)
		paired("mesh",-1,[[0,.558,.662],[.589,.558,.662],[.658,.6,.642]],.019)
	var tip = Vector3(-2.081,.625,.38) if modern else Vector3(-2.10,.444,0)
	turn("alloy",tip,Vector3.LEFT,.065,.060,.038)
	turn("chrome",tip+Vector3.LEFT*.038,Vector3.LEFT,.06,.05,.002)
	turn("seal",tip+Vector3.LEFT*.04,Vector3.LEFT,.05,0,-.018)

func arches():
	for s in [-1,1]:
		for axle in [-1,1]:
			var x = (1.315 if modern else 1.31)*axle
			var center = Vector3(x,.34 if modern else .38,0)
			var radius = (.4 if axle==1 else .42) if modern else .43
			var height = (.48 if axle==1 else .46) if modern else .43
			var last = []
			for i in 37:
				var a = PI*i/36
				var p = center + Vector3(radius*cos(a),height*sin(a),0)
				var radial = Vector3(cos(a),sin(a),0)
				var b = p+Vector3.BACK*s*(.945 if modern else .93)
				var inner = b-radial*(.021+.025*sin(a))
				var back = inner-Vector3.BACK*s*.36
				if i>0:
					quad("seal",last[0],last[1],inner,b,Vector3.BACK*s)
					quad("seal",last[1],last[2],back,inner,-radial)
					triangle("seal",last[2],center+Vector3.BACK*s*.56,back,Vector3.BACK*s)
					rod("edge",last[0],b,.005,4)
				last = [b,inner,back]

func wheel_details():
	# Felgenkante, Schrauben, Speichen und Nabe in einem Durchgang zeichnen.
	wheel_metal = StandardMaterial3D.new()
	wheel_metal.resource_name = "wrc_hub"
	wheel_metal.vertex_color_use_as_albedo = true
	wheel_metal.vertex_color_is_srgb = true
	wheel_metal.cull_mode = BaseMaterial3D.CULL_DISABLED
	wheel_metal.roughness = .29
	wheel_metal.metallic = .54
	var axis = Vector3.BACK
	var offset = .103 if modern else .105
	var hub = axis*offset
	for radius in [.216,.223,.289,.294]:
		turn("sidewall",hub,axis,radius,radius-.003,.0015,56)
	turn("alloy",hub,axis,.202,.198,.001,56)
	turn("edge",hub,axis,.065,.057,.006)
	turn("seal",hub+axis*.006,axis,.057,0,.001)
	turn("alloy",hub+axis*.007,axis,.026,.022,.007)
	turn("edge",hub+axis*.014,axis,.022,0,.001)
	for i in 5:
		var p = hub+Vector3(cos(TAU*i/5),sin(TAU*i/5),0)*.043
		turn("alloy",p+axis*.006,axis,.010,.009,.009,6)
		turn("chrome",p+axis*.015,axis,.009,0,.001,6)
	if modern:
		for i in 10:
			var a = i*TAU/10
			var u = Vector3(cos(a),sin(a),0)
			var v = axis.cross(u)
			for side in [-1,1]:
				var foot = hub+u*.049+axis*.001
				var end = hub+u*.181+v*(.031*side)-axis*.002
				quad("alloy",foot-v*.011,foot+v*.011,end+v*.006,end-v*.006,axis)
	var wheels = finish()
	wheel_metal = null
	for i in 4:
		attach(car.find_child("Wheel%d"%i).get_child(0),wheels,"Radnabe")

func tune_originals():
	for node in car.find_children("*","MeshInstance3D",true,false):
		var m = node.mesh.surface_get_material(0)
		if not modern and m.resource_name in ["clearglass","redglass","orangeglass","headlight"]:
			node.free()
			continue
		match m.resource_name:
			"carpaint","livery1","livery2","livery3","flare":
				m.clearcoat_enabled = true
				m.clearcoat = 0.62
				m.clearcoat_roughness = 0.19
				m.roughness = 0.265
				m.metallic = 0.075
			"glass","windowglass":
				seal_windows(node)
				m.set_meta("windscreen",true)
				m.albedo_color = Color("#15222eb9")
				m.roughness = 0.105
				m.metallic_specular = 0.66
			"steel","metal","exhaust","alu","brake","brakedisk","mirror":
				m.metallic = 0.73
			"auxlight":
				m.albedo_color = Color("#475461")
				m.metallic = .65
			"rim":
				m.metallic = 0.38
				m.roughness = 0.32
			"tire":
				m.roughness = 0.78
			"":
				if m.transparency==BaseMaterial3D.TRANSPARENCY_ALPHA_SCISSOR:
					m.texture_repeat = false

func _initialize():
	var args = OS.get_cmdline_user_args()
	if args.is_empty():
		push_error("Verzeichnis mit den beiden ursprünglichen .scn-Dateien angeben.")
		quit(1)
		return
	for id in ["wrc","wrc27"]:
		modern = id=="wrc27"
		var source = load(args[0].path_join(id+".scn")) as PackedScene
		if not source:
			quit(1)
			return
		car = source.instantiate()
		shell = car.get_node("Body/Teil1/Teil2")
		if shell.has_node("Anbauteile"):
			push_error("Bitte den unbearbeiteten Import als Quelle verwenden.")
			quit(1)
			return
		materials.clear()
		read_shell()
		tune_originals()
		front()
		rear()
		arches()
		body_lines()
		undertray()
		attach(shell,finish(),"Anbauteile")
		wheel_details()
		var scene = PackedScene.new()
		if scene.pack(car)!=OK or ResourceSaver.save(scene,"res://assets/"+id+".scn",ResourceSaver.FLAG_COMPRESS)!=OK:
			quit(1)
			return
		car.free()
		print("Gespeichert: ",id)
	quit()
