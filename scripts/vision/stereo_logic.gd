class_name StereoLogic
extends RefCounted
## Depth perception (stereoacuity) with random-dot patterns: each eye sees a field of dots;
## inside one square the dots are shifted sideways between the eyes, so with both eyes
## working together that square floats in front, while either eye alone sees only dots
## (no outline, no density change). The player pushes the stick towards the floating
## square (right, up, left or down of the centre). The depth (disparity) is in seconds of
## arc, as on clinical 3D tests: 40" or less is typical, a few hundred is reduced, and none
## seen at 2000" is "no measurable stereo". A 2-down / 1-up staircase on log10(arcsec).

const START := 800.0
const EASIEST := 2000.0
const HARDEST := 20.0
const BIG_STEP := 0.3       # log10 units: a factor of 2
const SMALL_STEP := 0.15    # a factor of 1.4

var stair: LogStaircase
var limit_arcsec := 60.0    # below about a third of a pixel the drawing is not reliable
var trial := {}
var _rng := RandomNumberGenerator.new()


func _init(ppd := 20.0, seed := -1) -> void:
	limit_arcsec = 3600.0 / maxf(ppd, 1.0) / 3.0
	if seed >= 0:
		_rng.seed = seed
	else:
		_rng.randomize()
	stair = LogStaircase.new(_log10(START), _log10(HARDEST), _log10(EASIEST), BIG_STEP, SMALL_STEP, 2)


static func _log10(v: float) -> float:
	return log(v) / log(10.0)


## {"arcsec", "dir" (AcuityLogic.Dir), "seed"}: a new dot pattern each trial.
func next_trial() -> Dictionary:
	var d := _rng.randi_range(0, 3)
	if not trial.is_empty() and d == trial.dir:
		d = (d + _rng.randi_range(1, 3)) % 4
	trial = {"arcsec": pow(10.0, stair.value), "dir": d, "seed": _rng.randi()}
	return trial


func answer(dir: int) -> void:
	stair.update(dir == trial.dir)


func finished() -> bool:
	return stair.done()


func result() -> Dictionary:
	var a := pow(10.0, stair.estimate())
	return {"arcsec": a, "none": stair.at_ceiling(), "at_limit": stair.at_floor() or a <= limit_arcsec,
		"trials": stair.trials, "reversals": stair.reversals.size(), "limit": limit_arcsec}


## The dots for one trial, in metres on the test card (x right, y up): {"left", "right"},
## each a PackedVector3Array of (x, y, colour) with colour 0 = dark, 1 = light. A dot has
## the same colour in both eyes, so the eyes can match them up. `field`: the half-width of the square field; the floating
## square has half-width `patch` and centre `center`; `shift`: the full disparity in metres
## (each eye's copy moves half of it, crossed, so the square looks nearer).
## Outside the square both eyes get the same background dots. Inside each eye's copy of
## the square, its dots replace the background at the same density, so neither eye alone
## sees any edge.
static func dots(seed: int, field: float, center: Vector2, patch: float, shift: float, spacing: float) -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var n := roundi(pow(2.0 * field / spacing, 2.0))
	var bg := PackedVector3Array()
	for i in n:
		bg.append(Vector3(rng.randf_range(-field, field), rng.randf_range(-field, field), rng.randi_range(0, 1)))
	# The square's own dots cover it in both eyes' positions.
	var w := patch + absf(shift) / 2.0
	var m := roundi(n * (2.0 * w) * (2.0 * patch) / pow(2.0 * field, 2.0))
	var sq := PackedVector3Array()
	for i in m:
		sq.append(Vector3(rng.randf_range(-w, w), rng.randf_range(-patch, patch), rng.randi_range(0, 1)))
	var out := {}
	for eye in ["left", "right"]:
		var s := shift / 2.0 if eye == "left" else -shift / 2.0   # crossed: left eye's copy to the right
		var c := center + Vector2(s, 0)
		var pts := PackedVector3Array()
		for p in bg:
			if absf(p.x - c.x) > patch or absf(p.y - c.y) > patch:
				pts.append(p)
		for p in sq:
			var q := Vector3(center.x + p.x + s, center.y + p.y, p.z)
			if absf(q.x - c.x) <= patch and absf(q.y - c.y) <= patch:
				pts.append(q)
		out[eye] = pts
	return out
