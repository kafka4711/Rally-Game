extends RefCounted

const STAGES = [preload("res://stages/maryhill.json"),preload("res://stages/pikes_peak.json"),preload("res://stages/eifel.json")]
var entries = {}

func _init(circuit):
	var line = []
	var length = 0.0
	for i in circuit.points.size():
		var p = circuit.points[i]
		length += p.distance_to(circuit.points[(i+1)%circuit.points.size()])/10.5
		line.append([p.x/10.5,circuit.height_at(p.x,p.y)/10.5,p.y/10.5])
	line.append(line[0])
	entries.circuit = {"id":"circuit","circuit":true,"title":"Schotterpiste","region":"Rundkurs · Originalstrecke",
		"description":"Rundkurs über Schotter und Asphalt. Kuppen, Waldpassagen und schnelle Richtungswechsel.",
		"length_m":roundi(length),"surface":"mixed","preview":line}
	for resource in STAGES: entries[resource.data.id] = resource.data
