extends SceneTree
## Headless checks of depth mode's staircase (scripts/game/depth_logic.gd):
##   godot --headless --xr-mode off --path . --script res://tests/test_depth.gd
## Simulated players with a known stereo threshold must end up near it; one who always peeks
## stays at the easiest depth, one who never peeks goes to the finest.

var failures := 0


func _init() -> void:
	test_shift()
	test_converges()
	test_extremes()
	test_log_line()
	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1


func test_shift() -> void:
	print("disparity to metres")
	var s := DepthLogic.shift_metres(1200.0, 0.75)
	check(absf(s - 0.004363) < 0.00001, "1200 arcsec at 0.75 m is a 4.36 mm offset (%.5f)" % s)


## Chance the player sees the piece at `arcsec` (threshold `t`, log10 arcsec), with a few
## lapses either way.
func p_seen(arcsec: float, t: float) -> float:
	return 0.03 + 0.94 / (1.0 + exp(-(DepthLogic.log10(arcsec) - t) / 0.08))


func run(t: float, seed: int, pieces := 300) -> DepthLogic:
	var d := DepthLogic.new()
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	for i in pieces:
		d.piece_done(rng.randf() >= p_seen(d.arcsec(), t))
	return d


func test_converges() -> void:
	print("simulated players")
	# 3-down / 1-up settles where 79 % are seen: t + 0.08 ln(0.79 / 0.21), about t + 0.11.
	for t in [3.0, 2.5, 2.0]:
		var err := 0.0
		for s in 20:
			err += absf(DepthLogic.log10(run(t, s).estimate()) - (t + 0.11))
		err /= 20.0
		check(err < 0.12, "threshold %d arcsec: estimate off by %.2f log on average" % [roundi(pow(10.0, t)), err])
	var d := run(2.5, 1)
	check(d.next_start() > d.estimate(), "the next game starts a step easier than this game's estimate")


func test_extremes() -> void:
	print("always / never peeking")
	var d := DepthLogic.new()
	for i in 30:
		d.piece_done(true)
	check(is_equal_approx(d.arcsec(), DepthLogic.EASIEST) and d.best < 0.0, "always peeking: the easiest depth, no best")
	d = DepthLogic.new()
	for i in 30:
		d.piece_done(false)
	check(is_equal_approx(d.arcsec(), DepthLogic.HARDEST) and is_equal_approx(d.best, DepthLogic.HARDEST),
		"never peeking: the finest depth")
	d = DepthLogic.new(5.0)
	check(is_equal_approx(d.arcsec(), DepthLogic.HARDEST), "a saved start below the range is clamped")


func test_log_line() -> void:
	print("log row")
	var d := DepthLogic.new()
	check(d.log_line("2026-12-01T10:00:00", "marathon", 0.12, "no") == "", "no pieces: no row")
	d.seconds = 90.0
	d.piece_done(false)
	d.piece_done(true)
	var line := d.log_line("2026-12-01T10:00:00", "marathon", 0.12, "no")
	check(line.split(",").size() == DepthLogic.HEADER.split(",").size(), "a column for every header field (%s)" % line)
	check(line.begins_with("2026-12-01T10:00:00,marathon,1.5,2,1,1200,"), "date, mode, minutes, pieces, peeks, start (%s)" % line)
