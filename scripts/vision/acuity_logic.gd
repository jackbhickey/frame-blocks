class_name AcuityLogic
extends RefCounted
## Sharpness (visual acuity) of one eye with a tumbling E: the player pushes the stick the
## way the E's arms point (4 choices). The letter's size is in logMAR, the unit of modern
## eye charts: 0.0 = 6/6 (20/20), 0.3 = 6/12, 1.0 = 6/60; each 0.1 is one chart line, and
## smaller is sharper. An E at logMAR L has strokes 10^L arcminutes wide and is 5 strokes
## tall. A 3-down / 1-up staircase finds the size read about 79 % of the time.
##
## The headset's pixels cap the result: a stroke narrower than about one pixel can't be
## drawn, so `limit` (logMAR of a one-pixel stroke) is reported with it. The good eye is
## measured too, which shows where that cap sits for this headset.

const START := 1.0       # 6/60: big enough for almost anyone
const EASIEST := 1.3     # 6/120
const BIG_STEP := 0.2
const SMALL_STEP := 0.1
enum Dir {RIGHT, UP, LEFT, DOWN}

var stair: LogStaircase
var limit := 0.48        # logMAR of a one-pixel stroke (set from the headset's pixels per degree)
var trial := {}
var _rng := RandomNumberGenerator.new()


## `ppd`: the display's pixels per degree at the centre of view.
func _init(ppd := 20.0, seed := -1) -> void:
	limit = limit_for(ppd)
	if seed >= 0:
		_rng.seed = seed
	else:
		_rng.randomize()
	stair = LogStaircase.new(START, minf(limit - 0.1, 0.3), EASIEST, BIG_STEP, SMALL_STEP, 3)


static func limit_for(ppd: float) -> float:
	return log(60.0 / maxf(ppd, 1.0)) / log(10.0)


## The next letter: {"logmar", "dir" (Dir), "stroke_deg" (stroke width in degrees)}.
func next_trial() -> Dictionary:
	var d := _rng.randi_range(0, 3)
	if not trial.is_empty() and d == trial.dir:
		d = (d + _rng.randi_range(1, 3)) % 4   # never the same direction twice in a row
	trial = {"logmar": stair.value, "dir": d, "stroke_deg": pow(10.0, stair.value) / 60.0}
	return trial


## The player's answer: a Dir, or -1 for "can't tell" (counted as a miss).
func answer(dir: int) -> void:
	stair.update(dir == trial.dir)


func finished() -> bool:
	return stair.done()


func result() -> Dictionary:
	var lm := stair.estimate()
	return {"logmar": lm, "snellen6": snellen(lm, 6), "snellen20": snellen(lm, 20),
		"trials": stair.trials, "reversals": stair.reversals.size(),
		"at_limit": stair.at_floor() or lm <= limit + 0.05, "worse_than_chart": stair.at_ceiling(),
		"limit": limit}


## "6/12" style: the test distance over the distance at which a normal eye reads it.
static func snellen(logmar: float, base: int) -> String:
	return "%d/%d" % [base, roundi(base * pow(10.0, logmar))]
