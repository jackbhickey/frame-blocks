class_name BalanceLogic
extends RefCounted
## The balance test without graphics: picks each trial (which shape goes to which eye,
## at what contrast) and turns the answers into a balance point.
##
## Two interleaved staircases (starting at equal contrast and at the fellow eye 10 %),
## plus a fixed set of catch trials shuffled in (one after every 1 to 3 staircase trials):
## 8 with a shape to the weak eye only, 4 to the good eye only, 4 with the same shape to
## both. Fixed counts so that one blink cannot fail a run (7 of 8 passes) and a guessing
## weak eye rarely passes (7 or 8 of 8 by chance: about 1 in 30).
## Result: B = 10 ^ mean(last 6 reversals of both staircases); the game's fellow-eye
## contrast is B x 0.8, kept within 10..100 %. Unreliable if the staircases disagree by
## more than 0.3 log, either has fewer than 6 reversals, or more than one catch trial of
## any kind is missed.
##
## Besides the two shapes the player may answer SAME ("both, or I could not tell"). On a
## staircase trial it counts as a coin flip (so the estimate is the forced-choice one) and
## is recorded with its x; on a catch trial it is right only when both eyes got the same
## shape, so pressing it too often fails the catch trials.

enum Kind { STAIR, MONO_WEAK, MONO_FELLOW, SAME }

const SHAPES := [PieceData.O, PieceData.T, PieceData.L, PieceData.I]
const CATCHES := {Kind.MONO_WEAK: 8, Kind.MONO_FELLOW: 4, Kind.SAME: 4}
const MAX_GAP := 0.3
const MAX_MISSES := 1     # catch trials of one kind that may be missed (a blink)
const MARGIN := 0.8
const MIN_FELLOW := 0.1

const SAME_ANSWER := 2    # answer(): 0 left shape, 1 right shape, 2 "both / same"

var stairs: Array[Staircase] = [Staircase.new(0.0), Staircase.new(-1.0)]
var trial := {}           # the current trial, see next_trial()
var trial_count := 0
var _catch := {Kind.MONO_WEAK: [0, 0], Kind.MONO_FELLOW: [0, 0], Kind.SAME: [0, 0]}
var same_x: Array[float] = []    # x of each staircase trial answered SAME
var _stair_trials := 0
var _same_on_mono := 0           # SAME pressed when only one eye had a shape
var _catch_queue: Array[int] = []   # catch kinds still to show, shuffled
var _until_catch := 0             # staircase trials before the next catch
var _rng := RandomNumberGenerator.new()


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()
	for k in CATCHES:
		for i in CATCHES[k]:
			_catch_queue.append(k)
	for i in range(_catch_queue.size() - 1, 0, -1):   # Fisher-Yates with our seeded rng
		var j := _rng.randi_range(0, i)
		var tmp := _catch_queue[i]
		_catch_queue[i] = _catch_queue[j]
		_catch_queue[j] = tmp
	_until_catch = _rng.randi_range(1, 3)


func finished() -> bool:
	return stairs[0].done() and stairs[1].done() and _catch_queue.is_empty()


## Sets up the next trial and returns it:
##   kind, stair (index or -1), x, weak_shape / fellow_shape (-1 = nothing for that eye),
##   choices [left shape, right shape], answer (shape counted as correct for catch trials).
func next_trial() -> Dictionary:
	var a := _rng.randi_range(0, SHAPES.size() - 1)
	var b := (a + _rng.randi_range(1, SHAPES.size() - 1)) % SHAPES.size()
	var s1: int = SHAPES[a]
	var s2: int = SHAPES[b]
	var t := {"kind": Kind.STAIR, "stair": -1, "x": 0.0, "weak_shape": s1,
		"fellow_shape": s2, "answer": -1}
	var stairs_done := stairs[0].done() and stairs[1].done()
	if not _catch_queue.is_empty() and (_until_catch <= 0 or stairs_done):
		t.kind = _catch_queue.pop_back()
		_until_catch = _rng.randi_range(1, 3)
		match t.kind:
			Kind.MONO_WEAK:
				t.fellow_shape = -1
				t.answer = s1
			Kind.MONO_FELLOW:
				t.weak_shape = -1
				t.fellow_shape = s1
				t.answer = s1
			Kind.SAME:
				t.fellow_shape = s1
				t.answer = s1
		t.x = 0.0  # catch shapes at full contrast
	else:
		var open: Array[int] = []
		for i in stairs.size():
			if not stairs[i].done():
				open.append(i)
		t.stair = open[_rng.randi_range(0, open.size() - 1)]
		t.x = stairs[t.stair].x
		_until_catch -= 1
	t.choices = [s1, s2] if _rng.randf() < 0.5 else [s2, s1]
	trial = t
	return t


## The player picked choices[side] (0 = left, 1 = right) or SAME_ANSWER.
func answer(side: int) -> void:
	var same := side == SAME_ANSWER
	var picked: int = -1 if same else trial.choices[side]
	trial_count += 1
	if trial.kind == Kind.STAIR:
		_stair_trials += 1
		var saw_fellow: bool = picked == trial.fellow_shape
		if same:
			same_x.append(trial.x)
			saw_fellow = _rng.randf() < 0.5
		stairs[trial.stair].update(saw_fellow)
	else:
		var c: Array = _catch[trial.kind]
		c[1] += 1
		if picked == trial.answer or (same and trial.kind == Kind.SAME):
			c[0] += 1
		elif same:
			_same_on_mono += 1


## Weber contrasts (shape darker than the background) for each eye from x: the eye that
## should be stronger gets `max_contrast`, the other max_contrast * 10^-|x|.
static func contrasts(x: float, max_contrast: float) -> Vector2:
	if x <= 0.0:
		return Vector2(max_contrast, max_contrast * pow(10.0, x))   # (weak, fellow)
	return Vector2(max_contrast * pow(10.0, -x), max_contrast)


func _failed(kind: int) -> bool:
	var c: Array = _catch[kind]
	return c[1] - c[0] > MAX_MISSES


func _rate(kind: int) -> float:
	var c: Array = _catch[kind]
	return 1.0 if c[1] == 0 else float(c[0]) / c[1]


func result() -> Dictionary:
	var pooled: Array[float] = []
	for s in stairs:
		pooled.append_array(s.tail())
	var log_b := 0.0
	for v in pooled:
		log_b += v
	log_b = log_b / pooled.size() if pooled.size() > 0 else 0.0
	var b := pow(10.0, log_b)
	var gap := absf(stairs[0].estimate() - stairs[1].estimate())
	var r := {
		"balance": b, "log_balance": log_b, "gap": gap,
		"reversals": [stairs[0].reversals.size(), stairs[1].reversals.size()],
		"catch_weak": _rate(Kind.MONO_WEAK), "catch_fellow": _rate(Kind.MONO_FELLOW),
		"catch_same": _rate(Kind.SAME), "trials": trial_count,
		"catch_counts": [_catch[Kind.MONO_WEAK][1], _catch[Kind.MONO_FELLOW][1], _catch[Kind.SAME][1]],
		"fellow_contrast": clampf(b * MARGIN, MIN_FELLOW, 1.0),
		"large_imbalance": b < MIN_FELLOW,
		"reliable": true, "reason": "",
		# How often staircase trials were answered SAME, and the mean x of those (NAN if none):
		# where both eyes seem to count at once.
		"same_rate": 0.0 if _stair_trials == 0 else float(same_x.size()) / _stair_trials,
		"same_log": NAN,
	}
	if same_x.size() > 0:
		var sum := 0.0
		for v in same_x:
			sum += v
		r.same_log = sum / same_x.size()
	var mono_misses: int = (_catch[Kind.MONO_WEAK][1] - _catch[Kind.MONO_WEAK][0]
		+ _catch[Kind.MONO_FELLOW][1] - _catch[Kind.MONO_FELLOW][0])
	if (_failed(Kind.MONO_WEAK) or _failed(Kind.MONO_FELLOW)) and _same_on_mono * 2 >= mono_misses:
		r.reliable = false
		r.reason = "\"both / same\" was picked when only one eye had a shape"
	elif _failed(Kind.MONO_WEAK):
		r.reliable = false
		r.reason = "weak eye missed shapes shown only to it (headset fit? see an eye-care professional)"
	elif _failed(Kind.MONO_FELLOW) or _failed(Kind.SAME):
		r.reliable = false
		r.reason = "too many check shapes missed"
	elif gap > MAX_GAP:
		r.reliable = false
		r.reason = "the two measurements disagree"
	elif r.reversals[0] < Staircase.AVERAGE_LAST or r.reversals[1] < Staircase.AVERAGE_LAST:
		r.reliable = false
		r.reason = "answers did not settle"
	return r
