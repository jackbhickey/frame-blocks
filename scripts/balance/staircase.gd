class_name Staircase
extends RefCounted
## A 1-up / 1-down staircase on x = log10(fellow-eye contrast / weak-eye contrast).
## Seeing the fellow eye's shape lowers x, seeing the weak eye's raises it, so it settles
## where each eye wins half the time: the balance point (docs/balance-test-research.md).

const MIN_X := -1.5
const MAX_X := 0.5
const BIG_STEP := 0.2     # until the 2nd reversal
const SMALL_STEP := 0.1
const MAX_REVERSALS := 10
const MAX_TRIALS := 30
const AVERAGE_LAST := 6

var x := 0.0
var trials := 0
var reversals: Array[float] = []
var _last_dir := 0


func _init(start_x: float) -> void:
	x = start_x


func done() -> bool:
	return reversals.size() >= MAX_REVERSALS or trials >= MAX_TRIALS


func update(saw_fellow: bool) -> void:
	var dir := -1 if saw_fellow else 1
	if _last_dir != 0 and dir != _last_dir:
		reversals.append(x)
	_last_dir = dir
	var step := BIG_STEP if reversals.size() < 2 else SMALL_STEP
	x = clampf(x + dir * step, MIN_X, MAX_X)
	trials += 1


## The reversal values used for the result (the last AVERAGE_LAST).
func tail() -> Array[float]:
	return reversals.slice(maxi(0, reversals.size() - AVERAGE_LAST))


func estimate() -> float:
	var t := tail()
	if t.is_empty():
		return x
	var s := 0.0
	for v in t:
		s += v
	return s / t.size()
