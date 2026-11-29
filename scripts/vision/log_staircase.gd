class_name LogStaircase
extends RefCounted
## An n-down / 1-up staircase on a log-scale value where smaller is harder (logMAR for
## letter size, log10 arcseconds for stereo depth). Until the first miss every correct
## answer steps down (a quick descent from the easy start); after that `down` correct
## answers in a row step down and one miss steps up. 3-down converges on about 79 %
## correct, 2-down on about 71 %: both well above the 25 % guessing rate of a 4-way choice.

var value := 0.0
var lo := 0.0                 # the hardest value offered
var hi := 1.0                 # the easiest value offered
var big_step := 0.2           # until the 2nd reversal
var small_step := 0.1
var down := 3
var max_reversals := 8
var max_trials := 40
var average_last := 6

var trials := 0
var correct_count := 0
var reversals: Array[float] = []
var floor_hits := 0           # correct answers at `lo`: better than the test can show
var ceiling_misses := 0       # misses at `hi`: worse than the test can show
var _run := 0
var _last_dir := 0
var _missed := false


func _init(start: float, p_lo: float, p_hi: float, p_big: float, p_small: float, p_down: int) -> void:
	value = start
	lo = p_lo
	hi = p_hi
	big_step = p_big
	small_step = p_small
	down = p_down


func done() -> bool:
	return reversals.size() >= max_reversals or trials >= max_trials or at_floor() or at_ceiling()


func at_floor() -> bool:
	return floor_hits >= 4


func at_ceiling() -> bool:
	return ceiling_misses >= 3


func update(correct: bool) -> void:
	trials += 1
	if correct:
		correct_count += 1
		if is_equal_approx(value, lo):
			floor_hits += 1
	elif is_equal_approx(value, hi):
		ceiling_misses += 1
	var dir := 0
	if correct:
		_run += 1
		if not _missed or _run >= down:
			dir = -1
			_run = 0
	else:
		_missed = true
		_run = 0
		dir = 1
	if dir == 0:
		return
	if _last_dir != 0 and dir != _last_dir:
		reversals.append(value)
	_last_dir = dir
	var step := big_step if reversals.size() < 2 else small_step
	value = clampf(value + dir * step, lo, hi)


## The threshold: the mean of the last `average_last` reversals (or the end value when the
## test hit its floor or ceiling, or had too few reversals).
func estimate() -> float:
	if at_floor():
		return lo
	if at_ceiling():
		return hi
	var t := reversals.slice(maxi(0, reversals.size() - average_last))
	if t.size() < 2:
		return value
	var s := 0.0
	for v in t:
		s += v
	return s / t.size()
