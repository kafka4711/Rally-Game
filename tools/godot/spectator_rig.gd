extends RefCounted
## Gemeinsames Skelett der fünf Figuren. Nur für den Modellbau, nicht pro Zuschauer laden.
const Clips = preload("res://landscape/spectator_clips.gd")
enum { HIP, COAT, HEAD, SLEEVE, WRIST, HAND, THIGH, SHIN, FOOT }
const REST = [Vector3(0,.90,0),Vector3(0,.94,0),Vector3(.008,1.54,0),
	Vector3(0,1.425,.218),Vector3(0,1.115,.218),Vector3(0,.825,.218),
	Vector3(0,.90,.109),Vector3(.019,.493,.109),Vector3(-.01,.102,.109)]
const PARENT = [-1,HIP,COAT,COAT,SLEEVE,WRIST,HIP,THIGH,SHIN]
const NAMES = ["Pelvis","Spine","Neck","UpperArm","Forearm","Hand","Thigh","Shin","Foot"]
var skeleton = Skeleton3D.new()
var inverse_bind = []

static func bone(joint,side):
	return joint+6 if side>0 and joint>=SLEEVE else joint

func _init():
	for i in 15:
		var side = -1 if i<9 else 1
		var joint = i if i<9 else i-6
		var parent = PARENT[joint]
		var offset = REST[joint]
		skeleton.add_bone(NAMES[joint]+(("_L" if side<0 else "_R") if joint>=SLEEVE else ""))
		if parent>=0:
			skeleton.set_bone_parent(i,bone(parent,side))
			offset -= REST[parent]
		offset.z *= side
		skeleton.set_bone_rest(i,Transform3D(Basis.IDENTITY,offset))
	skeleton.reset_bone_poses()
	for i in 15: inverse_bind.append(skeleton.get_bone_global_rest(i).affine_inverse())

# Gelenknähe bestimmt den Anteil des Elternknochens. Hand und Schuh behalten ihre Form.
static func weight(joint,y):
	match joint:
		COAT: return smoothstep(.86,1.065,y)
		WRIST: return 1-0.44*smoothstep(1.038,1.15,y)
		SHIN: return 1-0.48*smoothstep(.417,.52,y)
		THIGH: return 1-0.46*smoothstep(.835,.98,y)
		HAND: return 1-0.27*smoothstep(.777,.83,y)
		FOOT: return 1-0.45*smoothstep(.09,.18,y)
	return 1.0

func rotate(joint,side,angle,spread=0.0,twist=0.0):
	var basis = Basis(Vector3.UP,deg_to_rad(twist))*Basis(Vector3.BACK,deg_to_rad(angle))*Basis(Vector3.RIGHT,deg_to_rad(-side*spread))
	skeleton.set_bone_pose_rotation(bone(joint,side),basis.get_rotation_quaternion())

func trunk(height,pitch,head,turn=0.0,sway=0.0):
	skeleton.set_bone_pose_position(HIP,Vector3(0,height,sway))
	rotate(COAT,0,pitch,0,turn)
	rotate(HEAD,0,head-pitch,0,-0.6*turn)

func arm(side,upper,lower,hand,spread=8.0):
	rotate(SLEEVE,side,upper,spread)
	rotate(WRIST,side,lower-upper)
	rotate(HAND,side,hand-lower)

func leg(side,thigh,shin,foot):
	rotate(THIGH,side,thigh)
	rotate(SHIN,side,shin-thigh)
	rotate(FOOT,side,foot-shin)

# Inverse Kinematik zwischen Hüfte und Knöchel. Die Standsohle läuft relativ zum
# Becken genau um die zurückgelegte Strecke nach hinten.
func ankle(foot):
	var angle = deg_to_rad(foot)
	return .094*cos(angle)+(.087 if foot>0 else -.203)*sin(angle)

func plant(side,height,x,y,foot):
	var d = Vector2(x,height-y)
	var length = clampf(d.length(),.04,.799)
	var line = rad_to_deg(atan2(d.x,d.y))
	var thigh = rad_to_deg(acos(clampf((length*length+.408*.408-.392*.392)/(.816*length),-1,1)))
	var shin = rad_to_deg(acos(clampf((length*length+.392*.392-.408*.408)/(.784*length),-1,1)))
	leg(side,line+thigh-2.67,line-shin+4.24,foot)

func gait(run,t):
	var stride = Clips.RUN_CYCLE if run else Clips.WALK_CYCLE
	var stance = .205 if run else .54
	var pitch = -15.0 if run else -5.0
	var h = .836+(.066 if run else -.036)*cos(2*TAU*(t-.35))
	trunk(h,pitch,-3,8*cos(TAU*t),.021*sin(TAU*t))
	for side in [-1,1]:
		var f = fposmod(t+(0.5 if side>0 else 0.0),1.0)
		var x = (stance*.5-f)*stride
		var y = .095
		var foot = 0.0
		if f>stance:
			var u = (f-stance)/(1-stance)
			x = stance*stride*(smoothstep(.15,.94,u)-.5)-(.12 if run else .035)*sin(TAU*u)
			y += (.36 if run else .125)*pow(sin(PI*u),1.3)*(1.2-.6*u)
			foot = (-63 if run else -25)*sin(PI*u)+12*sin(2*PI*u+PI)
		plant(side,h,x,maxf(y,ankle(foot)),foot)
		var swing = -cos(TAU*(f-stance*.5+.25))
		var upper = (42 if run else 24)*swing+(-13 if run else 3)
		var lower = upper+(78 if run else 26)+10*swing
		arm(side,upper,lower,lower-8)

func standing(clip,t):
	var wave = sin(TAU*t)
	var h = .876+.005*wave
	trunk(h,-3+wave,2*wave,4*cos(TAU*t),.019*wave)
	for side in [-1,1]:
		plant(side,h,.062*side,.093,0)
		var raised = clip==Clips.BOTH or (side==-1 and clip==Clips.LEFT) or (side==1 and clip==Clips.RIGHT)
		if raised:
			var beat = sin(TAU*t+side*.65)
			arm(side,131+12*wave,177+14*beat,176+27*beat,23+12*beat)
		elif clip==Clips.APPLAUSE:
			arm(side,54,119,108,5)
			# Unterarme zur Körpermitte drehen.
			rotate(WRIST,side,65,-32-13*wave)
		else:
			arm(side,-4+4*wave,16+6*wave,10+6*wave,9)

func vault(t):
	var arc = sin(PI*t)
	var tuck = arc*arc
	var crouch = sin(TAU*t)*sin(TAU*t)
	trunk(.873-.067*crouch,-3-24*arc,-6*arc,11*arc)
	for side in [-1,1]:
		var lead = side==1
		leg(side,7+(95 if lead else 20)*tuck+15*crouch,-9-(16 if lead else 83)*arc-19*crouch,-46*arc)
		var upper = -4+(14 if lead else 132)*arc
		arm(side,upper,upper+21+52*arc,upper+19+47*arc,9+25*arc)

# Sekunden, Beckenhöhe, Rumpf, Kopf, Oberarm relativ zum Rumpf,
# Unterarm und Hand relativ zum Boden, dann beide Beine mit je drei Winkeln.
# Ausfallschritt, Abdruck, Flug, Handkontakt, Abfedern, Kniestand, Aufrichten.
const KEYS = [
	[0.00,.88,-3,0,-4,16,11, 6,-8,0, 6,-8,0],
	[0.12,.68,-36,-8,-14,-21,-28, 54,-24,0, 31,-53,-22],
	[0.24,.91,-56,-21,122,90,90, -15,-46,-46, -44,-69,-69],
	[0.38,1.00,-76,-46,163,91,92, -56,-98,-97, -79,-116,-119],
	[0.51,.79,-92,-62,155,69,79, -81,-111,-112, -94,-122,-120],
	[0.61,.49,-98,-64,99,48,88, -94,-104,-100, -96,-118,-113],
	[0.71,.26,-92,-58,43,86,94, -98,-106,-102, -93,-116,-109],
	[0.84,.17,-84,-55,30,93,91, -88,-91,-96, -86,-101,-100],
	[1.01,.18,-81,-47,32,93,90, -85,-95,-96, -81,-102,-100],
	[1.18,.32,-67,-38,55,67,86, -51,-105,-85, -55,-98,-91],
	[1.36,.51,-52,-20,60,37,75, 66,-11,0, 0,-91,-78],
	[1.52,.62,-32,-11,58,66,74, 57,-12,0, 3,-73,-53],
	[1.69,.84,-15,-5,18,40,44, 27,-11,0, -6,-34,-16],
	[1.80,.88,-3,0,-4,16,11, 6,-8,0, 6,-8,0]
]

func dive(t):
	var time = t*Clips.DIVE_SECONDS
	var i = 1
	while i<KEYS.size()-1 and KEYS[i][0]<time: i+=1
	var a = KEYS[i-1]
	var b = KEYS[i]
	var u = (time-a[0])/(b[0]-a[0])
	var k = []
	for j in a.size():
		var before = KEYS[maxi(i-2,0)][j]
		var after = KEYS[mini(i+1,KEYS.size()-1)][j]
		k.append(cubic_interpolate(a[j],b[j],before,after,u))
	var push = smoothstep(.96,1.4,time)*(1-smoothstep(1.4,1.8,time))
	trunk(k[1],k[2],k[3],-9*push)
	for side in [-1,1]:
		# Auf den Handflächen abstützen. Die Ellenbogen knicken beim Aufprall ein.
		var offset = 16*side*push*smoothstep(1.20,1.42,time)
		var upper = k[4]+offset
		var spread = 9+6*sin(PI*t)
		var contact = smoothstep(.54,.603,time)*(1-smoothstep(1.19,1.35,time))
		var shoulder = k[1]+.04+.485*cos(deg_to_rad(k[2]))
		# Beim Einknicken seitlich abspreizen, damit die Ellbogen nicht im Boden verschwinden.
		var drop = .31*cos(deg_to_rad(upper+k[2]))
		var support = smoothstep(.60,.66,time)*(1-smoothstep(.96,1.08,time))
		spread += 3*support
		var elbow = shoulder-drop*cos(deg_to_rad(spread))
		var lower = rad_to_deg(acos(clampf((elbow-.054)/.29,-1,1)))
		arm(side,upper,lerpf(k[5]+offset,lower,contact)-k[2],lerpf(k[6]+offset,90,contact)-k[2],spread)
		var j = 7 if side<0 else 10
		if time<.23:
			var foot = k[j+2]
			var x = (.045 if side<0 else -.07)-.31*smoothstep(.115,.23,time)
			plant(side,k[1],x,ankle(foot)+.12*smoothstep(.175,.23,time),foot)
		elif time<.76:
			leg(side,k[j],k[j+1],k[j+2])
		else:
			# Die Knie tragen das Gewicht, bis das Becken hoch genug für den Ausfallschritt ist.
			var rise = smoothstep(1.30,1.53,time) if side<0 else smoothstep(1.44,1.79,time)
			var foot = lerpf(k[j+2],-69,smoothstep(.76,1.14,time))*(1-smoothstep(.25,1,rise))
			var floor_angle = -rad_to_deg(acos(clampf((k[1]-.087)/.408,-1,1)))-2.67
			var thigh = lerpf(k[j],floor_angle,smoothstep(.76,1.10,time))
			var knee = k[1]-.408*cos(deg_to_rad(thigh+2.67))
			var shin = -rad_to_deg(acos(clampf((knee-ankle(foot))/.392,-1,1)))+4.24
			shin = minf(shin,lerpf(k[j+1],shin,smoothstep(.76,.87,time)))
			var x = .408*sin(deg_to_rad(thigh+2.67))+.392*sin(deg_to_rad(shin-4.24))
			var target = .30-.24*smoothstep(1.53,1.8,time) if side<0 else -.08
			plant(side,k[1],lerpf(x,target,rise),ankle(foot)+.065*sin(PI*rise),foot)
			if time<1.10: leg(side,thigh,shin,foot)

func bake(root):
	root.add_child(skeleton)
	var image = Image.create(45,Clips.COUNT*(Clips.INTERVALS+1),false,Image.FORMAT_RGBAH)
	for clip in Clips.COUNT:
		for frame in Clips.INTERVALS+1:
			var t = float(frame)/Clips.INTERVALS
			match clip:
				Clips.WALK,Clips.RUN: gait(clip==Clips.RUN,t)
				Clips.VAULT: vault(t)
				Clips.DIVE: dive(t)
				_: standing(clip,t)
			skeleton.force_update_all_bone_transforms()
			var row = int(Clips.frame(clip,t))
			for i in 15:
				var skin = skeleton.get_bone_global_pose(i)*inverse_bind[i]
				for j in 3:
					image.set_pixel(i*3+j,row,Color(skin.basis.x[j],skin.basis.y[j],skin.basis.z[j],skin.origin[j]))
	skeleton.free()
	return ResourceSaver.save(image,"res://assets/fan_poses.res",ResourceSaver.FLAG_COMPRESS)
