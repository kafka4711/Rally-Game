extends SceneTree
## Misst den tatsächlichen Ausgang des Godot-Mixers. Optional je Fahrzeug eine
## kurze Fahrt als WAV schreiben: -- /vorhandener/ausgabeordner
const Car = preload("res://scripts/car.gd")
const Sound = preload("res://scripts/engine_sound.gd")
var sound = Sound.new()
var capture = AudioEffectCapture.new()
var rate: float
var failed = false

func _initialize():
	call_deferred("run")

func check(ok, label):
	print(("OK  " if ok else "FEHLER  ")+label)
	if not ok: failed = true

func samples(car, seconds, active = true, view = Sound.View.CHASE):
	var result = PackedVector2Array()
	capture.clear_buffer()
	var until = Time.get_ticks_msec()+int(1000*seconds)+2000
	while result.size() < rate*seconds and Time.get_ticks_msec() < until:
		sound.synthesize(car,active,0.012,view)
		await create_timer(0.012).timeout
		result.append_array(capture.get_buffer(capture.get_frames_available()))
	return result

func rms(buffer):
	var energy = 0.0
	for frame in buffer: energy += frame.x*frame.x
	return sqrt(energy/maxi(1,buffer.size()))

func amplitude(buffer, hz):
	var real = 0.0
	var imag = 0.0
	for i in buffer.size():
		var hann = 0.5-0.5*cos(TAU*i/buffer.size())
		var phase = TAU*hz*i/rate
		real += hann*buffer[i].x*cos(phase)
		imag += hann*buffer[i].x*sin(phase)
	return 4*Vector2(real,imag).length()/maxi(1,buffer.size())

func high_band(buffer):
	var energy = 0.0
	for i in range(1,buffer.size()): energy += pow(buffer[i].x-buffer[i-1].x,2)
	return sqrt(energy/maxi(1,buffer.size()))/maxf(rms(buffer),0.00001)

func measure(spec):
	var car = Car.new(spec)
	car.rpm = 3000
	car.throttle = 1
	car.engine_torque = car.torque_at(car.rpm)
	car.boost = 0.8
	await samples(car,0.45)
	var full = await samples(car,0.32)
	var hz = car.rpm*spec.cylinders/120
	var fundamental = amplitude(full,hz)
	var adjacent = maxf(amplitude(full,hz-11),amplitude(full,hz+11))
	check(fundamental > 0.01 and fundamental > adjacent*4,
		"%s · %.0f Hz Zündfrequenz am Mixerausgang" % [spec.name,hz])
	await samples(car,0.35,true,Sound.View.COCKPIT)
	var cockpit = await samples(car,0.28,true,Sound.View.COCKPIT)
	check(high_band(cockpit) < high_band(full),"%s · Höhen im Cockpit gedämpft" % spec.name)
	car.engine_torque = 0
	car.throttle = 0
	sound.synthesize(car,true,0.016)
	check(sound.relief.playing == bool(spec.turbo),"%s · Druckablass passend zum Antrieb" % spec.name)
	await samples(car,0.65)
	var coast = await samples(car,0.28)
	check(rms(full) > 1.2*rms(coast) and rms(coast)>0.008,
		"%s · Volllast und Schub bei identischer Drehzahl: %.1f / %.1f dBFS (RMS)" % [spec.name,linear_to_db(rms(full)),linear_to_db(rms(coast))])
	sound.muted = true
	await samples(car,0.85)
	var quiet = await samples(car,0.12)
	check(rms(quiet)<0.0001 and not sound.playing and not sound.turbo.playing,"Stumm schaltet alle Stimmen ab")
	sound.muted = false

func record_drive(spec, folder):
	var car = Car.new(spec)
	var road = preload("res://assets/course.json").data.surfaces.road
	var inputs = {"gas":0.0,"brake":0.0,"steer":0,"handbrake":false}
	var recording = PackedVector2Array()
	var simulated = 0.0
	var peak = 0.0
	var shifts = 0
	capture.clear_buffer()
	var until = Time.get_ticks_msec()+11000
	while recording.size() < rate*7.8 and Time.get_ticks_msec() < until:
		var t = recording.size()/rate
		while simulated <= t:
			inputs.gas = 1.0 if simulated > 0.7 and simulated < 5.2 else 0.0
			var gear = car.gear
			car.update(1.0/60,inputs,road,Vector2.ZERO)
			if car.gear > gear: shifts += 1
			simulated += 1.0/60
		sound.synthesize(car,t < 7.1,0.012)
		await create_timer(0.012).timeout
		recording.append_array(capture.get_buffer(capture.get_frames_available()))
	var bytes = PackedByteArray()
	bytes.resize(2*recording.size())
	for i in recording.size():
		var mono = (recording[i].x+recording[i].y)*0.5
		peak = maxf(peak,absf(mono))
		bytes.encode_s16(2*i,roundi(clampf(mono,-1,1)*32767))
	check(shifts > 0 and peak > 0.1 and peak < 0.98,"%s · %d Hochschaltungen, Spitze %.1f dBFS" % [spec.name,shifts,linear_to_db(peak)])
	var track = AudioStreamWAV.new()
	track.format = AudioStreamWAV.FORMAT_16_BITS
	track.mix_rate = roundi(rate)
	track.data = bytes
	check(track.save_to_wav(folder.path_join(spec.id+".wav"))==OK,"Hörbeispiel geschrieben")

func run():
	rate = AudioServer.get_mix_rate()
	capture.buffer_length = 1.0
	AudioServer.add_bus_effect(0,capture)
	root.add_child(sound)
	for spec in Car.VEHICLES.data.values():
		await measure(spec)
		if not OS.get_cmdline_user_args().is_empty(): await record_drive(spec,OS.get_cmdline_user_args()[0])
	check(capture.get_discarded_frames()==0,"Keine verworfenen Aufnahmeblöcke")
	sound.free()
	AudioServer.remove_bus_effect(0,AudioServer.get_bus_effect_count(0)-1)
	quit(1 if failed else 0)
