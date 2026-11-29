extends SceneTree
## Headless checks of the sharpness and depth tests (scripts/vision/):
##   godot --headless --path . --script res://tests/test_vision.gd
## Simulated players with a known threshold must be measured close to it, a player who only
## guesses must come out as "worse than the test", and the depth test's dot patterns must
## give no clue to one eye alone.

var failures := 0


func _init() -> void:
	test_snellen()
	test_acuity_recovers_threshold()
	test_acuity_limits()
	test_stereo_recovers_threshold()
	test_stereo_none()
	test_dots_hide_the_square()
	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1


## Chance of a right answer: 25 % guessing floor, rising around `threshold` (log units;
## higher value = easier).
func p_correct(value: float, threshold: float, slope := 0.06) -> float:
	return 0.25 + 0.75 / (1.0 + exp(-(value - threshold) / slope))


func run_acuity(threshold: float, ppd: float, seed: int) -> Dictionary:
	var lg := AcuityLogic.new(ppd, seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 7 + 1
	while not lg.finished():
		var t := lg.next_trial()
		var right := rng.randf() < p_correct(t.logmar, threshold)
		lg.answer(t.dir if right else (t.dir + rng.randi_range(1, 3)) % 4)
	return lg.result()


func test_snellen() -> void:
	print("snellen")
	check(AcuityLogic.snellen(0.0, 6) == "6/6" and AcuityLogic.snellen(0.3, 6) == "6/12"
		and AcuityLogic.snellen(1.0, 20) == "20/200", "logMAR 0 / 0.3 / 1.0 = 6/6, 6/12, 20/200")
	check(absf(AcuityLogic.limit_for(20.0) - 0.477) < 0.01, "20 pixels a degree: a one-pixel stroke is logMAR 0.48")


func test_acuity_recovers_threshold() -> void:
	print("acuity: simulated eyes")
	for threshold in [0.9, 0.7, 0.5]:
		var err := 0.0
		var trials := 0
		for s in 20:
			var r := run_acuity(threshold, 60.0, s)
			err += absf(r.logmar - threshold)
			trials += r.trials
		check(err / 20.0 < 0.12, "true logMAR %.1f measured within 0.12 on average (%.3f), %d trials a run"
			% [threshold, err / 20.0, trials / 20])


func test_acuity_limits() -> void:
	print("acuity: the test's limits")
	var r := run_acuity(-0.1, 20.0, 3)
	check(r.at_limit, "a sharp eye on a 20 px/degree screen is reported at the headset's limit (logMAR %.2f)" % r.logmar)
	var lg := AcuityLogic.new(60.0, 4)
	var rng := RandomNumberGenerator.new()
	rng.seed = 9
	while not lg.finished():
		lg.next_trial()
		lg.answer(rng.randi_range(-1, 3))
	var g := lg.result()
	check(g.logmar >= 1.1, "an eye that only guesses ends near the largest letter (logMAR %.2f)" % g.logmar)


func run_stereo(threshold_arcsec: float, seed: int) -> Dictionary:
	var lg := StereoLogic.new(60.0, seed)
	var rng := RandomNumberGenerator.new()
	rng.seed = seed * 3 + 2
	var th := log(threshold_arcsec) / log(10.0)
	while not lg.finished():
		var t := lg.next_trial()
		var right := rng.randf() < p_correct(log(t.arcsec) / log(10.0), th, 0.08)
		lg.answer(t.dir if right else (t.dir + 1) % 4)
	return lg.result()


func test_stereo_recovers_threshold() -> void:
	print("stereo: simulated players")
	for th in [400.0, 120.0]:
		var err := 0.0
		for s in 20:
			var r := run_stereo(th, s)
			err += absf(log(r.arcsec / th) / log(10.0))
		check(err / 20.0 < 0.2, "true %d\" measured within a factor 1.6 on average (log error %.3f)" % [th, err / 20.0])


func test_stereo_none() -> void:
	print("stereo: no depth seen")
	var lg := StereoLogic.new(60.0, 5)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var nones := 0
	for run in 10:
		lg = StereoLogic.new(60.0, run)
		while not lg.finished():
			var t := lg.next_trial()
			lg.answer(-1 if rng.randf() < 0.5 else rng.randi_range(0, 3))
		if lg.result().none:
			nones += 1
	check(nones >= 8, "a player who sees no depth is reported as 'none seen' in %d of 10 runs" % nones)


func test_dots_hide_the_square() -> void:
	print("stereo: the dots give one eye nothing")
	var field := 0.27
	var patch := 0.065
	var center := Vector2(0.13, 0)
	var shift := 0.01
	var d := StereoLogic.dots(42, field, center, patch, shift, 0.0105)
	var area_in := pow(2.0 * patch, 2.0)
	var area_out := pow(2.0 * field, 2.0) - area_in
	for eye in ["left", "right"]:
		var s := shift / 2.0 if eye == "left" else -shift / 2.0
		var n_in := 0
		var n_out := 0
		var light := 0
		for p in d[eye]:
			if absf(p.x - center.x - s) <= patch and absf(p.y - center.y) <= patch:
				n_in += 1
			else:
				n_out += 1
			light += int(p.z)
		var ratio := (n_in / area_in) / (n_out / area_out)
		check(absf(ratio - 1.0) < 0.15, "%s eye: same dot density inside its square as outside (ratio %.2f)" % [eye, ratio])
		check(absf(float(light) / d[eye].size() - 0.5) < 0.05, "%s eye: half the dots light" % eye)
	# Outside both copies of the square, both eyes have exactly the same dots.
	var outside := func(p: Vector3) -> bool:
		return absf(p.x - center.x) > patch + absf(shift) or absf(p.y - center.y) > patch
	var l := Array(d.left).filter(outside)
	var r := Array(d.right).filter(outside)
	check(l == r and l.size() > 1000, "outside the square the two eyes' dots are identical (%d dots)" % l.size())
	# Inside, each left-eye dot has a right-eye partner `shift` to its left, same colour.
	var right_set := {}
	for p in d.right:
		right_set[Vector3(snappedf(p.x + shift, 1e-6), snappedf(p.y, 1e-6), p.z)] = true
	var matched := 0
	var inside := 0
	for p in d.left:
		if absf(p.x - center.x - shift / 2.0) <= patch - shift and absf(p.y - center.y) <= patch:
			inside += 1
			if right_set.has(Vector3(snappedf(p.x, 1e-6), snappedf(p.y, 1e-6), p.z)):
				matched += 1
	check(inside > 50 and matched == inside, "inside, every dot has a same-coloured partner in the other eye (%d of %d)" % [matched, inside])
