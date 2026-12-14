extends CanvasLayer

signal finished
const CLOSE_SECONDS = 0.42
const OPEN_SECONDS = 0.56
@onready var feedback = $Mask/Feedback
@onready var progress = $Mask/Feedback/Progress
var busy = false
var switching = false
var aperture = 1.0:
	set(value):
		aperture = value
		$Mask.material.set_shader_parameter("aperture",value)

func travel(change: Callable):
	if busy: return
	busy = true
	show()
	await move(0.0,CLOSE_SECONDS)
	switching = true
	await present()
	await change.call()
	feedback.hide()
	switching = false
	# Erst das Ziel hinter der geschlossenen Blende zeichnen, dann öffnen.
	await present()
	await move(1.0,OPEN_SECONDS)
	hide()
	busy = false
	finished.emit()

func move(target: float, seconds: float):
	var tween = create_tween().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	tween.tween_property(self,"aperture",target,seconds)
	await tween.finished

func present():
	# Zwei Bildgrenzen lassen auch dem Einzelthread-Webexport ein sichtbares Bild.
	await get_tree().process_frame
	await get_tree().process_frame

func report(title: String, status: String, fraction: float):
	$Mask/Feedback/Title.text = title
	$Mask/Feedback/Status.text = status
	progress.value = fraction
	feedback.show()
	await present()
