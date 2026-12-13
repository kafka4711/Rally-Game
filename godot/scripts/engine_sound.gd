extends AudioStreamPlayer
## Periodische Wellenformen einmal erzeugen. Godots Audiomixer regelt Tonhöhe und Tiefpass.

const RATE = 44100
const PERIOD = 512
const BASE_HZ = float(RATE) / PERIOD
var muted = false
var turbo = AudioStreamPlayer.new()
var lowpass = AudioEffectLowPassFilter.new()
var engine_bus: StringName
var gain = 0.0
var turbo_gain = 0.0

func wave(whistle):
	var length = PERIOD if whistle else 2*PERIOD
	var pcm = PackedByteArray()
	pcm.resize(2*length)
	for i in length:
		var phase = float(i%PERIOD)/PERIOD
		var value = sin(TAU*phase) if whistle else (2*phase-1 + (1 if i < PERIOD else -1))*0.5
		pcm.encode_s16(i*2,roundi(value*32767))
	var sample_stream = AudioStreamWAV.new()
	sample_stream.format = AudioStreamWAV.FORMAT_16_BITS
	sample_stream.mix_rate = RATE
	sample_stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	sample_stream.loop_end = length
	sample_stream.data = pcm
	return sample_stream

func _ready():
	engine_bus = "RallyeMotor%d" % get_instance_id()
	AudioServer.add_bus()
	var id = AudioServer.bus_count-1
	AudioServer.set_bus_name(id,engine_bus)
	AudioServer.add_bus_effect(id,lowpass)
	bus = engine_bus
	volume_db = -80
	stream = wave(false)
	add_child(turbo)
	turbo.volume_db = -80
	turbo.stream = wave(true)

func synthesize(car, active, dt):
	if not playing:
		if not active or muted: return
		play()
		turbo.play()
	var ratio = car.rpm/car.spec.maxRpm
	var freq = maxf(20,car.rpm*car.spec.cylinders/240)
	pitch_scale = lerpf(pitch_scale,freq/BASE_HZ,1-exp(-dt/0.03))
	lowpass.cutoff_hz = lerpf(lowpass.cutoff_hz,500+ratio*1400+float(car.throttle)*300,1-exp(-dt/0.05))
	var boost = car.boost if car.spec.turbo else 0.0
	turbo.pitch_scale = (1800+boost*2600*maxf(ratio,0.3))/BASE_HZ
	var audible = active and not muted
	gain = lerpf(gain,(0.06+float(car.throttle)*0.06) if audible else 0.0,1-exp(-dt/0.06))
	turbo_gain = lerpf(turbo_gain,boost*0.006 if audible else 0.0,1-exp(-dt/0.1))
	volume_db = linear_to_db(maxf(0.00001,gain))
	turbo.volume_db = linear_to_db(maxf(0.00001,turbo_gain))

func _exit_tree():
	stop()
	turbo.stop()
	var id = AudioServer.get_bus_index(engine_bus)
	if id > 0: AudioServer.remove_bus(id)
