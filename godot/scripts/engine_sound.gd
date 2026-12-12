extends AudioStreamPlayer
## Die Stimmen teilen sich einen Kurbelwinkel. Der native Audiomixer spielt sie
## synchron ab, auch wenn zwischen zwei Bildern die Drehzahl stark ansteigt.
const PROFILES = preload("res://audio/engines.json")
const BANKS = {
	"groupB": preload("res://audio/groupB.wav"),
	"compact": preload("res://audio/compact.wav"),
	"wrc": preload("res://audio/wrc.wav"),
	"wrc27": preload("res://audio/wrc27.wav"),
}
const COMPRESSOR = preload("res://audio/compressor.wav")
const RELIEF = preload("res://audio/relief.wav")
const PREVIEW_SECONDS = 2.5
enum View { CHASE, FAR, COCKPIT, HOOD, BENCH }
# Gesamtpegel, Auspuffanteil, Ansauganteil, obere Grenzfrequenz in Hz.
const MIX = [
	Vector4(0.73, 1.0, 0.39, 9800), Vector4(0.49, 1.0, 0.29, 6900),
	Vector4(0.67, 0.71, 0.68, 2650), Vector4(0.73, 0.71, 0.95, 9000),
	Vector4(0.74, 0.87, 0.75, 9200),
]
var muted = false
var motor_level = 1.0
var turbo_level = 1.0
var sample_time = 0.0
var turbo = AudioStreamPlayer.new()
var relief = AudioStreamPlayer.new()
var lowpass = AudioEffectLowPassFilter.new()
var cabin = AudioEffectDelay.new()
var cabin_mix = 0.0
var engine_bus: StringName
var gain = 0.0
var turbo_gain = 0.0
var bank: AudioStreamSynchronized
var anchors: Array
var current_id = ""
var rpm = 0.0
var load_amount = 0.0
var charge = 0.0
var release_armed = false
var release_level = 0.0
var limiter_phase = 0.0
var perspective = MIX[View.CHASE]

func _ready():
	engine_bus = "RallyeMotor%d" % get_instance_id()
	AudioServer.add_bus()
	var id = AudioServer.bus_count-1
	AudioServer.set_bus_name(id,engine_bus)
	AudioServer.add_bus_effect(id,lowpass)
	# Erste Reflexionen der Kabine, einmal links und einmal rechts, ohne Rückkopplung.
	cabin.tap1_delay_ms = 5.8
	cabin.tap2_delay_ms = 10.7
	cabin.tap1_pan = -0.75
	cabin.tap2_pan = 0.70
	cabin.tap1_level_db = -60
	cabin.tap2_level_db = -60
	AudioServer.add_bus_effect(id,cabin)
	for voice in [self,turbo,relief]:
		voice.playback_type = AudioServer.PLAYBACK_TYPE_STREAM
		voice.bus = engine_bus
		voice.volume_linear = 0
	add_child(turbo)
	add_child(relief)
	var spool = COMPRESSOR.duplicate()
	spool.loop_mode = AudioStreamWAV.LOOP_FORWARD
	spool.loop_end = spool.data.size()/2
	turbo.stream = spool
	relief.stream = RELIEF

func select_engine(spec):
	stop()
	turbo.stop()
	relief.stop()
	# Neue Fahrzeuge erhalten bis zur eigenen Klangbank den klanglich nächsten Grundmotor.
	current_id = spec.id
	var key = current_id if BANKS.has(current_id) else ("groupB" if spec.cylinders == 5 else "compact")
	anchors = PROFILES.data[key].rpm
	var atlas = BANKS[key]
	var pcm: PackedByteArray = atlas.data
	bank = AudioStreamSynchronized.new()
	bank.stream_count = anchors.size()*3
	var bytes_per_voice = pcm.size()/bank.stream_count
	for i in bank.stream_count:
		var voice = AudioStreamWAV.new()
		voice.format = AudioStreamWAV.FORMAT_16_BITS
		voice.mix_rate = atlas.mix_rate
		voice.data = pcm.slice(i*bytes_per_voice,(i+1)*bytes_per_voice)
		voice.loop_mode = AudioStreamWAV.LOOP_FORWARD
		voice.loop_end = bytes_per_voice/2
		bank.set_sync_stream(i,voice)
		bank.set_sync_stream_volume(i,-80)
	stream = bank
	gain = 0.0
	turbo_gain = 0.0
	load_amount = 0.0
	charge = 0.0
	release_armed = false
	rpm = spec.idleRpm

func synthesize(car, active, dt, view = View.CHASE):
	var preview = sample_time > 0
	sample_time = maxf(0,sample_time-dt)
	var audible = (active or preview) and not muted
	if not audible and not playing: return
	if audible and car.spec.id != current_id: select_engine(car.spec)
	var spec = car.spec
	var target_rpm = car.rpm
	var pedal = car.throttle
	var shifting = car.shift_timer > 0
	var boost = car.boost
	var demand = clampf(car.engine_torque / maxf(1,car.torque_at(target_rpm)),0,1)
	if preview:
		var t = 1.0-sample_time/PREVIEW_SECONDS
		var climb = smoothstep(0.0,0.68,t)
		var lift = smoothstep(0.70,1.0,t)
		target_rpm = lerpf(spec.idleRpm,spec.maxRpm*0.85,climb)*(1-0.44*lift)
		pedal = 0.75+0.25*climb if t < 0.70 else 0.0
		demand = pedal
		boost = 0.25+0.75*climb
		shifting = false
		view = View.CHASE
	if audible and not playing:
		rpm = target_rpm
		volume_linear = 0
		play()
		if spec.turbo: turbo.play()
	var fast = 1-exp(-dt/0.025)
	var smooth = 1-exp(-dt/0.075)
	rpm = lerpf(rpm,target_rpm,fast)
	pitch_scale = rpm/PROFILES.data.reference_rpm
	limiter_phase = fmod(limiter_phase+dt*11,1.0)
	if pedal > 0.8 and rpm >= spec.maxRpm*0.991 and limiter_phase < 0.38:
		demand = 0.04
	load_amount = lerpf(load_amount,0.0 if shifting else demand,fast)
	perspective = perspective.lerp(MIX[view],smooth)
	lowpass.cutoff_hz = perspective.w
	cabin_mix = lerpf(cabin_mix,1.0 if view == View.COCKPIT else 0.0,smooth)
	cabin.tap1_level_db = linear_to_db(maxf(0.001,0.19*cabin_mix))
	cabin.tap2_level_db = linear_to_db(maxf(0.001,0.13*cabin_mix))
	gain = lerpf(gain,perspective.x if audible else 0.0,smooth)
	volume_linear = gain*motor_level
	mix_engine(spec)
	mix_turbo(spec,pedal,boost,shifting,audible,dt)
	if not audible and gain < 0.0005:
		stop()
		turbo.stop()
		relief.stop()
		release_armed = false
		charge = 0.0

func mix_engine(spec):
	var hi = clampi(anchors.bsearch(rpm),1,anchors.size()-1)
	var blend = smoothstep(anchors[hi-1],anchors[hi],rpm)
	var revs = clampf(rpm/spec.maxRpm,0,1)
	var coast = lerpf(0.44,0.60,revs)*(1-load_amount)
	var power = load_amount*(0.74+0.17*revs)
	var intake = (0.055+load_amount*(0.21+0.34*revs))*perspective.z
	for i in anchors.size():
		var weight = 0.0
		if i == hi-1: weight = 1-blend
		elif i == hi: weight = blend
		bank.set_sync_stream_volume(3*i,linear_to_db(maxf(0.00001,weight*coast*perspective.y)))
		bank.set_sync_stream_volume(3*i+1,linear_to_db(maxf(0.00001,weight*power*perspective.y)))
		bank.set_sync_stream_volume(3*i+2,linear_to_db(maxf(0.00001,weight*intake)))

func mix_turbo(spec, pedal, boost, shifting, audible, dt):
	if not spec.turbo:
		turbo.volume_linear = 0
		relief.volume_linear = 0
		turbo_gain = 0.0
		return
	var target = boost*clampf((rpm/spec.maxRpm-0.10)/0.70,0,1)
	charge = lerpf(charge,target,1-exp(-dt/(0.12 if target > charge else 0.21)))
	if audible and pedal > 0.58 and charge > 0.28 and not shifting:
		release_armed = true
	elif release_armed and (pedal < 0.27 or shifting):
		release_armed = false
		if audible:
			release_level = charge*0.47
			relief.pitch_scale = 0.88+0.23*charge
			relief.play()
	turbo.pitch_scale = 0.57+1.23*charge
	turbo_gain = gain*charge*(0.035+0.19*pedal)
	turbo.volume_linear = turbo_gain*turbo_level
	relief.volume_linear = gain*release_level*turbo_level

func silence():
	sample_time = 0
	gain = 0
	turbo_gain = 0
	charge = 0
	release_armed = false
	stop()
	turbo.stop()
	relief.stop()

func _exit_tree():
	stop()
	turbo.stop()
	relief.stop()
	var id = AudioServer.get_bus_index(engine_bus)
	if id > 0: AudioServer.remove_bus(id)
