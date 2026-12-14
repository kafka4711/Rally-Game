extends RefCounted
## Aufgezeichnete Runde für das Geisterauto (nur Zahlen, ohne Knoten).
## Pro Punkt: Zeit (ms), x, y, z (Streckeneinheiten), dann in Milliradiant
## Fahrtrichtung, Längs- und Querneigung im Gelände, Radeinschlag, Wanken, Nicken.

const STRIDE = 10
const JUMP = 300.0   # größerer Sprung zwischen zwei Punkten = Checkpoint-Reset (R), nicht überblenden

var time = 0.0   # Rundenzeit in Sekunden
var data = PackedInt32Array()

func count():
	return data.size() / STRIDE

func add(t, car):
	data.append_array(PackedInt32Array([roundi(t*1000), roundi(car.x), roundi(car.y), roundi(car.z),
		roundi(car.heading*1000), roundi(car.body_pitch*1000), roundi(car.body_roll*1000),
		roundi(car.steer_angle*1000), 0, 0]))

## Zustand zur Rundenzeit t (Sekunden) in out schreiben, zwischen zwei Punkten
## überblendet. Gibt false zurück, wenn die Runde schon zu Ende ist.
func sample(t, out):
	var n = count()
	var ms = t*1000
	if n == 0 or ms > data[(n-1)*STRIDE]: return false
	var lo = 0
	var hi = n-1
	while lo < hi:
		var mid = (lo+hi+1)/2
		if data[mid*STRIDE] <= ms: lo = mid
		else: hi = mid-1
	var a = lo*STRIDE
	var b = mini(lo+1,n-1)*STRIDE
	var span = data[b]-data[a]
	var k = clampf((ms-data[a])/span,0,1) if span > 0 else 0.0
	var step = Vector2(data[b+1]-data[a+1],data[b+2]-data[a+2]).length()
	if step > JUMP: k = 0.0
	out.x = lerpf(data[a+1],data[b+1],k)
	out.y = lerpf(data[a+2],data[b+2],k)
	out.z = lerpf(data[a+3],data[b+3],k)
	out.heading = lerp_angle(data[a+4]/1000.0,data[b+4]/1000.0,k)
	out.ground_pitch = lerpf(data[a+5],data[b+5],k)/1000.0
	out.ground_roll = lerpf(data[a+6],data[b+6],k)/1000.0
	out.steer_angle = lerpf(data[a+7],data[b+7],k)/1000.0
	out.body_roll = lerpf(data[a+8],data[b+8],k)/1000.0
	out.body_pitch = lerpf(data[a+9],data[b+9],k)/1000.0
	if span > 0 and k > 0 and step <= JUMP: out.speed = step/(span/1000.0)
	return true
