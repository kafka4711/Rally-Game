extends RefCounted
## Eine Zeile pro Pose, inklusive des letzten Bilds für nahtlose Zyklen.
enum { IDLE, LEFT, RIGHT, BOTH, APPLAUSE, WALK, RUN, VAULT, DIVE, COUNT }
const INTERVALS = 96
const DIVE_SECONDS = 1.80
const WALK_CYCLE = 1.40
const RUN_CYCLE = 3.20

static func frame(clip, phase):
	return clip*(INTERVALS+1)+clampf(phase,0,1)*INTERVALS
