extends SceneTree
## Headless checks of the balance check's logic, with simulated players.
##   godot --headless --path . --script res://tests/test_balance.gd

var failures := 0


func _init() -> void:
	test_staircase_steps()
	for true_b in [1.0, 0.5, 0.25, 0.1]:
		test_finds_balance(true_b)
	test_closed_weak_eye()
	test_same_answers()
	test_catch_schedule()
	test_contrasts()
	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1


func test_staircase_steps() -> void:
	print("staircase")
	var s := Staircase.new(0.0)
	s.update(true)    # saw fellow -> down 0.2
	check(is_equal_approx(s.x, -0.2), "seeing the good eye's shape lowers x by 0.2")
	s.update(false)   # reversal 1, up 0.2
	s.update(true)    # reversal 2, now 0.1 steps
	check(s.reversals.size() == 2, "two reversals counted")
	var before := s.x
	s.update(true)
	check(is_equal_approx(s.x, before - 0.1), "step is 0.1 after the 2nd reversal")
	var low := Staircase.new(-1.4)
	for i in 5:
		low.update(true)
	check(low.x >= Staircase.MIN_X, "x never goes below -1.5")


## A player who sees the good eye's shape with probability rising around log10(true_b).
## same: "none" never answers SAME; "unsure" answers it when p_fellow is between 0.25 and
## 0.75 (both shapes about equally strong); "always" presses it on every trial.
func simulate(lg: BalanceLogic, true_b: float, weak_eye_works := true, rng := RandomNumberGenerator.new(), same := "none") -> Dictionary:
	var center := log(true_b) / log(10.0)
	while not lg.finished() and lg.trial_count < 500:
		var t := lg.next_trial()
		var pick: int
		if t.kind == BalanceLogic.Kind.STAIR:
			var p_fellow := 1.0 / (1.0 + exp(-(t.x - center) / 0.08))
			if not weak_eye_works:
				p_fellow = 1.0
			pick = t.fellow_shape if rng.randf() < p_fellow else t.weak_shape
		elif t.kind == BalanceLogic.Kind.MONO_WEAK and not weak_eye_works:
			pick = t.choices[rng.randi_range(0, 1)]   # guesses
		else:
			pick = t.answer
		if same == "always" or (same == "unsure" and t.kind == BalanceLogic.Kind.STAIR
				and absf(1.0 / (1.0 + exp(-(t.x - center) / 0.08)) - 0.5) < 0.25):
			lg.answer(BalanceLogic.SAME_ANSWER)
			continue
		lg.answer(t.choices.find(pick))
	return lg.result()


func test_finds_balance(true_b: float) -> void:
	print("simulated player, true balance %.2f" % true_b)
	var ok := 0
	var runs := 20
	var trials := 0
	for i in runs:
		var rng := RandomNumberGenerator.new()
		rng.seed = 100 + i
		var r := simulate(BalanceLogic.new(i), true_b, true, rng)
		trials += r.trials
		if absf(r.log_balance - log(true_b) / log(10.0)) <= 0.15 and r.reliable:
			ok += 1
	check(ok >= runs * 0.85, "within 0.15 log and reliable in %d of %d runs" % [ok, runs])
	check(trials / runs <= 80, "about %d trials per run (2 to 3 minutes)" % (trials / runs))


func test_closed_weak_eye() -> void:
	print("weak eye closed")
	var rejected := 0
	for i in 10:
		var rng := RandomNumberGenerator.new()
		rng.seed = 7 + i
		var r := simulate(BalanceLogic.new(50 + i), 0.3, false, rng)
		if not r.reliable:
			rejected += 1
	check(rejected >= 8, "run rejected by the catch trials in %d of 10" % rejected)


func test_contrasts() -> void:
	print("contrasts")
	var c := BalanceLogic.contrasts(-1.0, 0.8)
	check(is_equal_approx(c.x, 0.8) and is_equal_approx(c.y, 0.08), "x = -1: weak 80 %, good eye 8 %")
	c = BalanceLogic.contrasts(0.3, 0.8)
	check(is_equal_approx(c.y, 0.8) and c.x < 0.8, "x > 0: the good eye at full, the weak eye lowered")


func test_same_answers() -> void:
	print("\"both / same\" answers")
	var ok := 0
	var used := 0.0
	for i in 20:
		var rng := RandomNumberGenerator.new()
		rng.seed = 300 + i
		var r := simulate(BalanceLogic.new(200 + i), 0.25, true, rng, "unsure")
		used += r.same_rate
		if absf(r.log_balance - log(0.25) / log(10.0)) <= 0.15 and r.reliable:
			ok += 1
	check(ok >= 17, "unsure near balance: within 0.15 log and reliable in %d of 20 runs" % ok)
	check(used / 20 > 0.1, "SAME was used on %d %% of staircase trials" % roundi(used / 20 * 100))
	var r2 := simulate(BalanceLogic.new(9), 0.25, true, RandomNumberGenerator.new(), "unsure")
	check(not is_nan(r2.same_log) and absf(r2.same_log - log(0.25) / log(10.0)) < 0.2,
		"SAME answers centre on the balance point (%.2f)" % r2.same_log)
	var rejected := 0
	for i in 10:
		var r := simulate(BalanceLogic.new(400 + i), 0.25, true, RandomNumberGenerator.new(), "always")
		if not r.reliable and r.reason.begins_with("\"both"):
			rejected += 1
	check(rejected >= 8, "always pressing SAME is rejected, with its own reason, in %d of 10" % rejected)


func test_catch_schedule() -> void:
	print("catch trials")
	var r := simulate(BalanceLogic.new(77), 0.3, true, RandomNumberGenerator.new())
	check(r.catch_counts == [8, 4, 4], "every run has 8 weak-only, 4 good-only, 4 same checks (%s)" % [r.catch_counts])
	# One blink per kind still passes.
	var lg := BalanceLogic.new(78)
	var missed := {}
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	while not lg.finished():
		var t := lg.next_trial()
		var pick: int = t.answer
		if t.kind == BalanceLogic.Kind.STAIR:
			var p := 1.0 / (1.0 + exp(-(t.x + 0.5) / 0.08))
			pick = t.fellow_shape if rng.randf() < p else t.weak_shape
		elif not missed.has(t.kind):
			missed[t.kind] = true
			pick = t.choices[0] if t.choices[1] == t.answer else t.choices[1]
		lg.answer(t.choices.find(pick))
	var r2 := lg.result()
	check(r2.reliable and is_equal_approx(r2.catch_weak, 0.875) and is_equal_approx(r2.catch_fellow, 0.75),
		"one miss of each kind (7 of 8, 3 of 4, 3 of 4): still reliable")
	# A weak eye that sees nothing (guessing) is rejected nearly always.
	var rejected := 0
	for i in 60:
		var g := RandomNumberGenerator.new()
		g.seed = 1000 + i
		if not simulate(BalanceLogic.new(2000 + i), 0.3, false, g).reliable:
			rejected += 1
	check(rejected >= 54, "a guessing weak eye is rejected in %d of 60 runs" % rejected)
