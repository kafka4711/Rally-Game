extends SceneTree
## Referenzwerte aus js/car.js mit denselben Tasteneingaben bei 60 Hz.

const Car = preload("res://scripts/car.gd")
const Course = preload("res://scripts/course.gd")
const DT = 1.0/60
const TARGETS = {
	"groupB":[[4.1833,213.6029],[3.45,214.0093],[7700.4329,-54.5681,-1.237301]],
	"compact":[[11.0667,185.0351],[9.8333,193.7341],[4421.5886,-510.8976,-0.617350]]
}

func _initialize():
	var course = Course.new()
	var valid = true
	for id in TARGETS:
		var s = course.data.cars[id]
		var inputs = {"gas":true,"steer":0,"brake":false,"handbrake":false}
		for j in 2:
			var surface = course.data.surfaces[["road","asphalt"][j]]
			var car = Car.new(s)
			var acceleration = 0.0
			for i in 12000:
				car.update(DT,inputs,surface,Vector2.ZERO)
				if acceleration == 0 and car.speed/Car.SCALE*3.6 >= 100: acceleration = (i+1)*DT
			var speed = car.speed/Car.SCALE*3.6
			print("%s · %s · 0–100 in %.2f s · %.2f km/h" % [s.name,surface.name,acceleration,speed])
			valid = valid and absf(acceleration-TARGETS[id][j][0]) < DT and absf(speed-TARGETS[id][j][1]) < 0.03
		var drift = Car.new(s)
		for i in 1800:
			inputs.steer = int(i >= 350 and i < 400) - int(i >= 750 and i < 810)
			inputs.gas = i < 1200
			inputs.brake = i >= 1400
			inputs.handbrake = i >= 780 and i < 810
			drift.steer_assist = i < 720
			drift.update(DT,inputs,course.data.surfaces.road,Vector2.ZERO)
		var ref = TARGETS[id][2]
		print("Drift, Ausrollen, Rückwärtsfahrt: %.4f, %.4f, %.6f" % [drift.x,drift.y,drift.heading])
		valid = valid and absf(drift.x-ref[0]) < 0.05 and absf(drift.y-ref[1]) < 0.05 and absf(drift.heading-ref[2]) < 0.0001 and drift.gear == -1
	if not valid: push_error("Abweichung von der Fahrphysik der Browserfassung.")
	quit(0 if valid else 1)
