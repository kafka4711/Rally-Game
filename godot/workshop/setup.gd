extends RefCounted
## Schrittweiten beziehen sich auf die SI-Werte der unveränderten Fahrzeugdaten.
const GROUPS = {
	"Fahrwerk": ["springFront","springRear","arbFront","arbRear","dampingRatio"],
	"Achsgeometrie": ["toeFront","toeRear"],
	"Bremsen und Antrieb": ["brakeFront","finalDrive","diffLockFront","centerLock","diffLockRear"],
}
const FIELDS = {
	"toeFront": {
		"name":"Spur vorne", "step":0.05, "min":-6, "max":6, "scale":1, "unit":"°",
		"help":"Winkel je Rad. Bei positiver Vorspur zeigen die Vorderräder leicht zueinander."
	},
	"toeRear": {
		"name":"Spur hinten", "step":0.05, "min":-6, "max":6, "scale":1, "unit":"°",
		"help":"Positive Vorspur richtet die Hinterräder nach innen. Sie beeinflusst Seitenführung und Geradeauslauf."
	},
	"springFront": {
		"name":"Radfederrate vorne", "step":2000, "min":-5, "max":6, "scale":0.001, "unit":"N/mm",
		"help":"Härtere Vorderfedern verringern das Eintauchen und erhöhen die Wanksteifigkeit vorne."
	},
	"springRear": {
		"name":"Radfederrate hinten", "step":2000, "min":-5, "max":6, "scale":0.001, "unit":"N/mm",
		"help":"Härtere Hinterfedern erhöhen den hinteren Anteil am elastischen Radlasttransfer."
	},
	"arbFront": {
		"name":"Stabilisator vorne", "step":1000, "min":-6, "max":9, "scale":0.001, "unit":"kNm/rad",
		"help":"Ein steiferer Stabilisator verlagert in Kurven mehr Radlast zwischen den Vorderrädern."
	},
	"arbRear": {
		"name":"Stabilisator hinten", "step":1000, "min":-3, "max":9, "scale":0.001, "unit":"kNm/rad",
		"help":"Mehr hintere Wanksteifigkeit kann das Eindrehen erleichtern."
	},
	"dampingRatio": {
		"name":"Aufbaudämpfung", "step":0.05, "min":-4, "max":5, "scale":100, "unit":"%",
		"help":"Höhere Dämpfung bremst die Nick- und Wankbewegung nach einem Lastwechsel."
	},
	"brakeFront": {
		"name":"Bremskraft vorne", "step":0.01, "min":-12, "max":8, "scale":100, "unit":"%",
		"help":"Mehr Bremsmoment vorne entlastet die Hinterradbremsen. Die Vorderräder blockieren eher."
	},
	"finalDrive": {
		"name":"Achsübersetzung", "step":0.1, "min":-7, "max":7, "scale":1, "unit":": 1",
		"help":"Ein größerer Wert erhöht das Radmoment und senkt die Geschwindigkeit je Gang."
	},
	"diffLockFront": {
		"name":"Sperrwirkung vorne", "step":0.05, "min":-10, "max":10, "scale":100, "unit":"%",
		"help":"Die Sperre überträgt Moment vom schneller zum langsamer drehenden Vorderrad."
	},
	"centerLock": {
		"name":"Sperrwirkung Mitte", "step":0.05, "min":-10, "max":6, "scale":100, "unit":"%",
		"help":"Die Mittelsperre gleicht Drehzahldifferenzen zwischen Vorder- und Hinterachse aus."
	},
	"diffLockRear": {
		"name":"Sperrwirkung hinten", "step":0.05, "min":-10, "max":8, "scale":100, "unit":"%",
		"help":"Mehr Sperrwirkung koppelt die Hinterräder unter Antriebsmoment stärker."
	},
}

static func available(base, key):
	if key in ["centerLock","diffLockRear"]: return base.frontDriveShare < 1
	return FIELDS.has(key)

static func minimum(base, key):
	if key.begins_with("diffLock") or key == "centerLock":
		return maxi(FIELDS[key].min,ceili(-base[key]/FIELDS[key].step-0.00001))
	return FIELDS[key].min

static func clean(base, raw):
	var settings = {}
	if not raw is Dictionary: return settings
	for key in FIELDS:
		if not available(base,key): continue
		var value = raw.get(key,0)
		if typeof(value) != TYPE_INT: continue
		var steps = clampi(value,minimum(base,key),FIELDS[key].max)
		if steps != 0: settings[key] = steps
	return settings

static func value(base, steps, key):
	return base.get(key,0.0)+steps.get(key,0)*FIELDS[key].step

static func display(base, steps, key):
	var field = FIELDS[key]
	var number = String.num(value(base,steps,key)*field.scale,2 if key in ["finalDrive","toeFront","toeRear"] else 0)
	return number.replace(".",",")+" "+field.unit

static func build(base, raw):
	var steps = clean(base,raw)
	var s = base.duplicate(true)
	if steps.is_empty(): return s
	for key in steps: s[key] = value(base,steps,key)
	s.maxSpeed *= base.finalDrive/s.finalDrive
	return s
