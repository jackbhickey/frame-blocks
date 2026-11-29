extends SceneTree
## Headless checks of the play log and the daily contrast step (scripts/progress/progress.gd).
##   godot --headless --path . --script res://tests/test_progress.gd
## Writes only to user://tests/ (deleted first).

const DIR := "user://tests"
var failures := 0


func _init() -> void:
	DirAccess.make_dir_recursive_absolute(DIR)
	test_good_day()
	test_bad_day()
	test_breaks_and_cap()
	test_balance_replaces_step()
	test_csv()
	test_gaze()
	test_goal_and_records()
	test_depth_mode()
	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func check(cond: bool, what: String) -> void:
	print("  ok   " if cond else "  FAIL ", what)
	if not cond:
		failures += 1


func fresh(name: String) -> Progress:
	var cfg := DIR.path_join(name + ".cfg")
	DirAccess.remove_absolute(cfg)
	DirAccess.remove_absolute(DIR.path_join("play_log.csv"))
	return Progress.new(cfg)


## Plays `minutes` in one-second steps, clearing `lpm` lines a minute. Returns the events.
func play(p: Progress, minutes: float, lpm: float) -> Array:
	var events := []
	var acc := 0.0
	for s in int(minutes * 60):
		acc += lpm / 60.0
		if acc >= 1.0:
			acc -= 1.0
			p.add_lines(1)
		var e := p.add_play(1.0)
		if e != "":
			events.append(e)
	return events


func near(a: float, b: float) -> bool:
	return absf(a - b) < 0.0005


func test_good_day() -> void:
	print("a good day raises the good eye next day")
	var p := fresh("good")
	check(is_equal_approx(p.open("2026-12-01", 0.1), 0.1), "first day keeps the measured contrast")
	var ev := play(p, 31, 4.0)
	check("decided" in ev and p.did_well, "4 lines a minute on day 1 counts as doing well")
	check(near(p.next_contrast, 0.1259), "next day: 10 % -> 12.6 % (one 0.1 log step)")
	var p2 := Progress.new(p.cfg_path)
	check(is_equal_approx(p2.open("2026-12-01", 0.1), 0.1), "same day: today's contrast stays")
	var p3 := Progress.new(p.cfg_path)
	check(near(p3.open("2026-12-02", 0.1), 0.1259), "next day: the step takes effect")
	check(p3.minutes() == 0.0 and not p3.decided, "next day starts from zero")


func test_bad_day() -> void:
	print("a worse day lowers it, never below 10 %")
	var p := fresh("bad")
	p.open("2026-12-01", 0.3)
	play(p, 30, 5.0)
	check(p.did_well and near(p.next_contrast, 0.3777), "day 1: 5 lines a minute, up to 37.8 %")
	var q := Progress.new(p.cfg_path)
	q.open("2026-12-02", 0.3)
	play(q, 30, 4.0)   # under 90 % of 5
	check(not q.did_well and near(q.next_contrast, 0.3), "day 2: 4 lines a minute (under 90 % of 5), back to 30 %")
	var c := fresh("capped")
	c.open("2026-12-01", 0.15)
	c.set_balance(0.104)    # cap: 0.104 x 10^0.2 = 16.5 %
	play(c, 31, 4.0)
	check(c.did_well and near(c.next_contrast, 0.1648), "a step up stops 0.2 log above the last balance point (15 % -> 16.5 %, not 18.9 %)")
	var r := fresh("floor")
	r.open("2026-12-01", 0.1)
	play(r, 30, 0.5)
	check(is_equal_approx(r.next_contrast, 0.1), "a poor first day at 10 % stays at 10 %")


func test_breaks_and_cap() -> void:
	print("breaks and the daily notice")
	var p := fresh("breaks")
	p.open("2026-12-01", 0.2)
	var ev := play(p, 65, 3.0)
	check(ev.count("break") == 2, "a break reminder at 20 and 40 minutes (%s)" % [ev])
	check(ev.count("cap") == 1 and ev.count("decided") == 1, "one 60-minute notice, one decision")
	var q := Progress.new(p.cfg_path)
	q.open("2026-12-01", 0.2)
	check(play(q, 5, 3.0).count("cap") == 0, "the 60-minute notice is not repeated after a restart")


func test_balance_replaces_step() -> void:
	print("a balance check replaces the chosen step")
	var p := fresh("bal")
	p.open("2026-12-01", 0.1)
	play(p, 30, 4.0)
	p.contrast_measured(0.15)
	check(p.next_contrast < 0.0, "no step after a new measurement")
	var q := Progress.new(p.cfg_path)
	check(is_equal_approx(q.open("2026-12-02", 0.15), 0.15), "next day uses the measured contrast")


func test_csv() -> void:
	print("play_log.csv")
	var p := fresh("csv")
	p.open("2026-12-01", 0.1)
	play(p, 31, 4.0)
	p.game_over(1234)
	p.report_double()
	var q := Progress.new(p.cfg_path)
	q.open("2026-12-02", 0.1)
	play(q, 2, 3.0)
	q.save()
	var rows := FileAccess.get_file_as_string(DIR.path_join("play_log.csv")).split("\n", false)
	check(rows.size() == 3 and rows[0] == Progress.HEADER, "a header and one line per day (%d lines)" % rows.size())
	check(rows[1].begins_with("2026-12-01,31.0,1,") and ",1234," in rows[1] and ",yes,0.126,1," in rows[1],
		"day 1: minutes, games, best score, did well, next contrast, double vision (%s)" % rows[1])
	check(rows[2].begins_with("2026-12-02,2.0,0,6,"), "day 2 (%s)" % rows[2])


func test_gaze() -> void:
	print("gaze on the piece")
	var p := fresh("gaze")
	p.open("2026-12-01", 0.2)
	for i in 600:          # 10 s of play: half with no gaze, then 3 s on the piece, 2 s away
		p.add_play(1.0 / 60.0)
		var a := -1.0 if i < 300 else (2.0 if i < 480 else 20.0)
		p.add_gaze(1.0 / 60.0, a, i < 540)
	p.note_corrected(false)
	p.save()
	var row: String = FileAccess.get_file_as_string(DIR.path_join("play_log.csv")).split("\n", false)[1]
	check(row.ends_with(",50,60,80,no,0.0"), "tracked 50 %% of play; of that, piece or landing spot 60 %%, in the well 80 %%, not corrected, no depth mode (%s)" % row)
	p.note_corrected(true)
	check(p.corrected == "mixed", "correction switched on during the day: logged as mixed")
	var q := fresh("nogaze")
	q.open("2026-12-01", 0.2)
	play(q, 1, 3.0)
	q.save()
	row = FileAccess.get_file_as_string(DIR.path_join("play_log.csv")).split("\n", false)[1]
	check(row.ends_with(",,,,0.0"), "no eye tracking: the gaze columns stay empty (%s)" % row)


func test_depth_mode() -> void:
	print("depth mode play")
	var p := fresh("depth")
	p.open("2026-12-01", 0.2)
	# 40 minutes of depth mode at 1 line a minute: counts for breaks and the goal, not the step.
	var ev := []
	for s in 40 * 60:
		if s % 60 == 0:
			p.add_lines(1, 100, true)
		var e := p.add_play(1.0, true)
		if e != "":
			ev.append(e)
	check(not p.decided and ev.count("break") == 2, "40 depth minutes: two break reminders, no decision yet (%s)" % [ev])
	check(p.lines == 40 and p.lines_per_minute() == 0.0, "depth lines count for the goal, not the pace")
	var ev2 := play(p, 30, 4.0)
	check("decided" in ev2 and p.did_well and absf(p.lines_per_minute() - 4.0) < 0.1,
		"after 30 normal minutes it decides on their pace alone (%.2f a minute)" % p.lines_per_minute())
	p.save()
	var row: String = FileAccess.get_file_as_string(DIR.path_join("play_log.csv")).split("\n", false)[1]
	check(row.ends_with(",40.0"), "the play log has the depth minutes (%s)" % row)


func test_goal_and_records() -> void:
	print("daily goal, streak, records")
	var p := fresh("goal")
	p.open("2026-12-01", 0.2)
	check(not p.add_lines(60, 100) and not p.goal_met, "60 of 100 lines: not yet")
	check(p.add_lines(40, 100) and p.streak() == 1, "100 lines: goal reached, streak 1")
	check(not p.add_lines(10, 100), "reported once a day")
	var q := Progress.new(p.cfg_path)
	q.open("2026-12-02", 0.2)
	check(q.streak() == 1 and not q.goal_met, "next day: yesterday's streak still shows, goal not met yet")
	q.add_lines(100, 100)
	check(q.streak() == 2, "two days in a row: streak 2")
	var r := Progress.new(p.cfg_path)
	r.open("2026-12-05", 0.2)
	check(r.streak() == 0, "a missed day resets the streak shown")
	r.add_lines(150, 100)
	check(r.streak() == 1, "and it starts again at 1")

	check(r.record_game("marathon", 5000, 30, 200.0, false), "first marathon score is a best")
	check(not r.record_game("marathon", 4000, 30, 200.0, false), "a lower score is not")
	check(not r.record_game("sprint", 9000, 22, 50.0, false), "an unfinished sprint never counts")
	check(r.record_game("sprint", 9000, 40, 95.5, true), "first finished sprint is a best")
	check(r.record_game("sprint", 9000, 40, 80.0, true) and r.records.sprint == 80.0, "a faster sprint is a best")
	check(not r.record_game("sprint", 9000, 40, 90.0, true), "a slower one is not")
	var s := Progress.new(p.cfg_path)
	s.open("2026-12-05", 0.2)
	check(s.records.get("sprint", 0.0) == 80.0 and s.records.get("marathon", 0.0) == 5000.0, "records are saved")
