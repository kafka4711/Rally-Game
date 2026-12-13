extends SceneTree
## Trennt Längsschlupf, Quergleiten, Beläge und unbelastete Räder ohne Spielstand.
const Car = preload("res://scripts/car.gd")
const Course = preload("res://scripts/course.gd")
var fx = preload("res://scripts/effects.gd").new()
var failed = false

func _initialize(): call_deferred("run")

func check(ok: bool, label_text: String):
	print(("OK  " if ok else "FEHLER  ")+label_text)
	failed = failed or not ok

func run():
	root.add_child(fx)
	var mats = Course.DATA.data.surfaces
	for id in ["compact","groupB"]:
		var car = Car.new(Car.VEHICLES.data[id])
		car.reset(Vector2.ZERO,0)
		var track = Course.new()
		car.reset(track.points[185],track.direction(185))
		car.sample_road(track,0)
		var inputs = {"gas":1.0,"brake":0.0,"steer":0.0,"handbrake":false}
		var peak = PackedFloat64Array([0,0,0,0])
		for tick in 46:
			car.drive_on(track,1.0/60,inputs)
			for i in 4: peak[i]=maxf(peak[i],car.wheel_slide_speed[i])
		print(id," · maximale Gleitgeschwindigkeiten in m/s ",peak)
		check(peak[0]>2.0 and peak[1]>2.0 and (maxf(peak[2],peak[3])<peak[0]*0.6 if id=="compact" else minf(peak[2],peak[3])>2.0),
			"Schlupf beim Anfahren entspricht dem Antrieb · "+id)
	var car = Car.new(Car.VEHICLES.data.groupB)
	var compact = Car.new(Car.VEHICLES.data.compact)
	compact.vx = 16.0*compact.SCALE
	compact.wheel_omega.fill(16.0/compact.spec.tireRadius)
	compact.wheel_surface.fill(mats.asphalt)
	for tick in 35:
		compact.update(1.0/60,{"gas":0,"brake":0,"steer":0,"handbrake":true},mats.asphalt,Vector2.ZERO)
		fx.update(1.0/60,compact)
	check(maxf(fx.heat[0],fx.heat[1])<0.1 and minf(fx.heat[2],fx.heat[3])>0.6,"Handbremse auf gerader Fahrt erhitzt beide Hinterreifen")
	for i in 4:
		fx.clear()
		car.reset(Vector2.ZERO,0)
		car.wheel_load.fill(car.nominal_load)
		car.wheel_surface.fill(mats.asphalt)
		car.wheel_slide_speed[i]=9.0
		for tick in 60:
			car.x+=1.3
			fx.update(1.0/60,car)
		check(fx.active>8 and fx.heat[i]>0.8 and fx.tracks.cursor==29,"Nur das gleitende Rad zeichnet Gummi und raucht · Rad %d" % i)
		car.wheel_load[i]=0
		var emitted=fx.next
		var marks=fx.tracks.cursor
		for tick in 90: fx.update(1.0/60,car)
		check(fx.next==emitted and fx.tracks.cursor==marks,"Entlastetes Rad erzeugt keine neuen Effekte · Rad %d" % i)
	fx.clear()
	car.wheel_load.fill(car.nominal_load)
	car.wheel_surface.fill(mats.asphalt)
	car.wheel_slide_speed.fill(0)
	car.vx=19.0*car.SCALE
	for tick in 90: fx.update(1.0/60,car)
	check(fx.active==0 and fx.tracks.cursor==0 and fx.wake.next==0,"Frei rollender Reifen auf Asphalt bleibt sauber")
	car.wheel_surface.fill(mats.road)
	for tick in 90: fx.update(1.0/60,car)
	check(fx.active>=12 and fx.tracks.cursor==0 and fx.wake.next>0,"Rollstaub und räumliche Wolken auf Schotter ohne Bremsspur")
	for tick in 50:
		car.x+=2.9
		fx.update(1.0/60,car)
	check(fx.tracks.cursor>150,"Rollende Räder prägen auf Schotter vier flache Spuren ein")
	var count = fx.tracks.cursor
	car.x+=1000
	fx.update(1.0/60,car)
	check(fx.tracks.cursor==count,"Nach Versetzen des Autos entsteht keine Verbindung durch das Gelände")
	var wake_count = fx.wake.next
	car.airborne=true
	for tick in 1050: fx.update(1.0/60,car)
	check(fx.active==0 and fx.clouds.visible_instance_count==0,"Alte Partikel verschwinden auch beim Uhrenumlauf")
	fx.wake._process(0)
	check(fx.wake.next==wake_count and fx.wake.living.is_empty(),"Nach dem Abheben versiegt der Nachlauf und die alten Wolken lösen sich auf")
	fx.free()
	quit(1 if failed else 0)
