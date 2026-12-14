extends RefCounted
## Beifahrer: Aufschrieb der Strecke und Ansagen während der Fahrt.
##
## Der Aufschrieb entsteht einmal aus der Streckengeometrie:
##   Kurven     Richtung und Schwierigkeit 1 (eng) bis 6 (schnell) nach dem kleinsten
##              Radius, „Haarnadel“, Zusatz „lang“
##   Kuppen     aus der Krümmung des Höhenprofils: „Kuppe“, „Sprung“ (hebt früh ab)
##   Belag      Wechsel auf Asphalt bzw. Schotter
## Liegen zwei Ansagen dicht hintereinander, werden sie mit „in“ verbunden, sonst
## folgt der Abstand bis zur nächsten („Links 4 lang, 100, Rechts 3“).
## Angesagt wird so früh, dass bei jedem Tempo etwa LEAD_TIME Sekunden bleiben.
## Rundkurse sind geschlossen, Bergprüfungen (course.open_stage) enden am Ziel.

const SCALE = 10.5               # Welt-Einheiten je Meter (wie Car.SCALE)
const G = 9.81
const SPAN = 3                   # Stützpunkte vor und zurück für die Krümmung
const CORNER_RADIUS = 140.0      # m: engere Bögen sind Kurven
const MIN_ANGLE = 0.3            # rad: kleinere Richtungsänderungen werden nicht angesagt
const SPLIT = 1.35               # Radius zwischen zwei Spitzen mindestens so viel größer: zwei Kurven
const CORE = 0.45                # Anteil der Spitzenkrümmung, bis zu dem die Kurve reicht
# Kleinster Radius (m) → Schwierigkeit nach dem Kurventempo auf Schotter (v = √(μ·g·R), μ ≈ 0,8):
# unter 20 m „1“ (unter 45 km/h), unter 35 m „2“, unter 55 m „3“, unter 90 m „4“, unter 140 m „5“
const GRADES = [[20.0,1],[35.0,2],[55.0,3],[90.0,4],[140.0,5]]
const HAIRPIN_RADIUS = 20.0      # m und mehr als HAIRPIN_ANGLE: „Haarnadel“
const HAIRPIN_ANGLE = 2.2        # rad (ca. 125°) Richtungsänderung im Umkreis HAIRPIN_REACH
const HAIRPIN_REACH = 20.0       # m
const LONG_ANGLE = 1.4           # rad und mehr als LONG_LENGTH: „lang“
const LONG_LENGTH = 55.0         # m
const JUMP_SPEED = 110.0         # km/h: hebt eine Kuppe schon darunter ab, heißt sie „Sprung“
const CREST_SPEED = 170.0        # km/h: Kuppen, die erst darüber abheben, werden nicht angesagt
const CREST_SPAN = 5             # Stützpunkte vor und zurück für die Krümmung des Höhenprofils
const CREST_GAP = 30.0           # m: Kuppen liegen mindestens so weit auseinander
const LINK_GAP = 30.0            # m: näher liegende Ansagen werden mit „in“ verbunden
const DISTANCE_MIN = 45.0        # m: kürzere Abstände werden nicht angesagt
const LEAD_TIME = 3.2            # s Vorlauf der Ansage
const LEAD_MIN = 60.0            # m
const LEAD_MAX = 230.0           # m
const SHOW_TIME = 3.0            # s, so lange steht eine Ansage im Bild
const OPEN_END = 1e6             # m: hinter dem Ziel einer Bergprüfung liegt nichts mehr

var notes = []                   # {index, s, text, kind}
var calls = []                   # {index, s, text}
var arc = PackedFloat32Array()   # Weg (m) vom Start bis zum Stützpunkt
var length = 0.0                 # Rundenlänge (m); bei offenen Strecken künstlich groß
var closed = true                # Rundkurs: Stützpunkte schließen sich zum Ring
var count = 0                    # Zahl der Stützpunkte
var next_call = 0
var last_text = ""
var shown = 0.0                  # Restzeit der Anzeige (s)
var said = []                    # Protokoll der Ansagen (für Tests)

func _init(course):
	var points = course.points
	var n = points.size()
	count = n
	closed = not course.open_stage
	arc.resize(n)
	for i in range(1, n): arc[i] = arc[i-1] + points[i-1].distance_to(points[i])/SCALE
	length = arc[n-1] + (points[n-1].distance_to(points[0])/SCALE if closed else OPEN_END)
	var curve = curvature(points)
	for c in corners(curve): notes.append(c)
	for c in crests(course): notes.append(c)
	for i in range(0 if closed else 1, n):
		var before = course.data.asphalt[posmod(i-1, n)]
		if course.data.asphalt[i] != before:
			notes.append({"index": i, "s": arc[i], "kind": "surface", "text": "Asphalt" if course.data.asphalt[i] else "Schotter"})
	attach_crests()
	notes.sort_custom(func(a, b): return a.s < b.s)
	build_calls()

func ahead(from, to):
	return fposmod(to - from, length)

## Nachbar-Stützpunkt: auf dem Rundkurs ringförmig, sonst am Start bzw. Ziel festgehalten.
func neighbour(i):
	return posmod(i, count) if closed else clampi(i, 0, count-1)

## Krümmung je Stützpunkt (1/m, positiv = Rechtskurve).
func curvature(points):
	var n = points.size()
	var dirs = PackedFloat32Array()
	dirs.resize(n)
	for i in n: dirs[i] = (points[(i+1)%n] - points[i]).angle()
	if not closed: dirs[n-1] = dirs[n-2]
	var k = PackedFloat32Array()
	k.resize(n)
	for i in n:
		var a = neighbour(i-SPAN)
		var b = neighbour(i+SPAN)
		k[i] = angle_difference(dirs[a], dirs[b]) / maxf(ahead(arc[a], arc[b]), 0.1)
	return k

## Kurven: jede deutliche Verengung (Krümmungsspitze) ist eine eigene Kurve. Zwei
## Spitzen gleicher Richtung werden nur getrennt, wenn der Radius dazwischen um
## SPLIT wieder aufgeht; sonst zählt die engere.
func corners(k):
	var n = k.size()
	var peaks = []
	for i in n:
		var a = absf(k[i])
		if a < 1.0/CORNER_RADIUS: continue
		if a >= absf(k[neighbour(i-1)]) and (a > absf(k[neighbour(i+1)]) or i == neighbour(i+1)): peaks.append(i)
	var merged = true
	while merged and peaks.size() > 1:
		merged = false
		for j in peaks.size():
			if not closed and j == peaks.size()-1: break
			var p = peaks[j]
			var q = peaks[(j+1) % peaks.size()]
			if signf(k[p]) != signf(k[q]): continue
			var valley = INF
			var i = p
			while i != q:
				valley = minf(valley, absf(k[i]) * signf(k[i]) * signf(k[p]))
				i = (i+1) % n
			if valley * SPLIT > minf(absf(k[p]), absf(k[q])):
				peaks.remove_at((j+1) % peaks.size() if absf(k[p]) >= absf(k[q]) else j)
				merged = true
				break
	var found = []
	for p in peaks:
		var c = corner(k, p)
		if c: found.append(c)
	return found

## Ausdehnung einer Kurve um ihre Spitze: solange die Krümmung mindestens CORE
## der Spitze beträgt und nicht wieder zunimmt.
func corner(k, p):
	var n = k.size()
	var side = signf(k[p])
	var peak = absf(k[p])
	var first = p
	while true:
		var b = neighbour(first-1)
		if b == first or signf(k[b]) != side or absf(k[b]) < CORE*peak or absf(k[b]) > absf(k[first]) + 1e-6: break
		first = b
		if first == p: break
	var last = p
	while true:
		var b = neighbour(last+1)
		if b == last or signf(k[b]) != side or absf(k[b]) < CORE*peak or absf(k[b]) > absf(k[last]) + 1e-6: break
		last = b
		if last == p: break
	var angle = 0.0
	var i = first
	while true:
		angle += absf(k[i]) * ahead(arc[i], arc[(i+1)%n])
		if i == last: break
		i = (i+1) % n
	if angle < MIN_ANGLE: return null
	var radius = 1.0/peak
	var span = ahead(arc[first], arc[last])
	var words = "Rechts" if side > 0 else "Links"
	if radius < HAIRPIN_RADIUS and absf(turn(k, p, HAIRPIN_REACH)) > HAIRPIN_ANGLE:
		words = "Haarnadel " + words.to_lower()
	else:
		var grade = 6
		for g in GRADES:
			if radius < g[0]:
				grade = g[1]
				break
		words += " %d" % grade
		if angle > LONG_ANGLE and span > LONG_LENGTH: words += " lang"
	return {"index": first, "s": arc[first], "end": arc[last], "kind": "corner", "text": words}

## Richtungsänderung (rad) im Umkreis reach (m) um den Stützpunkt p.
func turn(k, p, reach):
	var n = k.size()
	var total = 0.0
	for j in range(-n/2, n/2):
		var i = posmod(p+j, n)
		var d = ahead(arc[i], arc[p]) if j < 0 else ahead(arc[p], arc[i])
		if d <= reach: total += k[i] * ahead(arc[i], arc[(i+1)%n])
	return total

## Kuppen: Stellen, an denen das Auto unterhalb CREST_SPEED abheben würde
## (gleiche Bedingung wie Course.vertical: −h''·v² > g).
func crests(course):
	var points = course.points
	var n = points.size()
	var h = PackedFloat32Array()
	h.resize(n)
	for i in n: h[i] = course.height_at(points[i].x, points[i].y)/SCALE
	var lift = PackedFloat32Array()
	lift.resize(n)
	for i in n:
		var a = neighbour(i-CREST_SPAN)
		var b = neighbour(i+CREST_SPAN)
		if a == i or b == i:
			lift[i] = INF
			continue
		var ds = ahead(arc[a], arc[b])/2
		var dd = (h[b] - 2*h[i] + h[a])/(ds*ds)
		lift[i] = sqrt(G/-dd)*3.6 if dd < 0 else INF
	var found = []
	for i in n:
		if lift[i] >= CREST_SPEED: continue
		# nur die tiefste Stelle im Umkreis von CREST_GAP zählt
		var lowest = true
		for j in range(-n, n):
			var o = posmod(i+j, n)
			if absf(ahead(arc[i], arc[o]) if j > 0 else ahead(arc[o], arc[i])) > CREST_GAP: continue
			if lift[o] < lift[i] or (lift[o] == lift[i] and o < i): lowest = false
		if lowest:
			found.append({"index": i, "s": arc[i], "kind": "crest", "text": "Sprung" if lift[i] < JUMP_SPEED else "Kuppe"})
	return found

## Kuppen innerhalb einer Kurve oder kurz davor werden Teil der Kurvenansage.
func attach_crests():
	for crest in notes.filter(func(c): return c.kind == "crest"):
		for c in notes:
			if c.kind != "corner" or c.has("crest"): continue
			var into = ahead(crest.s, c.s)
			var inside = ahead(c.s, crest.s) <= c.end - c.s + 1
			if into < 15 or inside:
				c.text += " über " + crest.text if crest.text == "Kuppe" else ", " + crest.text
				c.crest = true
				crest.kind = "merged"
				break
	notes = notes.filter(func(c): return c.kind != "merged")

func build_calls():
	calls.clear()
	var i = 0
	while i < notes.size():
		var text = notes[i].text
		var first = notes[i]
		var j = i
		while j + 1 < notes.size() and ahead(notes[j].s, notes[j+1].s) < LINK_GAP:
			j += 1
			text += " in " + notes[j].text
		var gap = ahead(notes[j].s, notes[(j+1) % notes.size()].s)
		if gap >= DISTANCE_MIN and (closed or j + 1 < notes.size()): text += ", %d" % (roundi(gap/10)*10 if gap < 100 else roundi(gap/50)*50)
		calls.append({"index": first.index, "s": first.s, "text": text})
		i = j + 1

## Nach Start oder Zurücksetzen: die nächste Ansage liegt vor dem Stützpunkt index.
func sync(index):
	var s = arc[index]
	next_call = 0
	var best = INF
	for c in calls.size():
		var d = ahead(s, calls[c].s)
		if d < best:
			best = d
			next_call = c
	shown = 0
	last_text = ""

## Pro Physikschritt: gibt den Text einer fälligen Ansage zurück, sonst "".
func update(index, speed_ms, dt):
	shown = maxf(0, shown - dt)
	if calls.is_empty(): return ""
	var s = arc[index]
	if next_call >= calls.size(): return ""   # Bergprüfung: alles angesagt
	var call = calls[next_call]
	var d = ahead(s, call.s)
	# schon vorbei (z. B. Abkürzung über die Wiese): überspringen ohne Ansage
	if d > length/2:
		advance()
		return ""
	if d > clampf(speed_ms*LEAD_TIME, LEAD_MIN, LEAD_MAX): return ""
	advance()
	last_text = call.text
	shown = SHOW_TIME
	said.append(call)
	return call.text

func advance():
	next_call += 1
	if closed: next_call %= calls.size()
