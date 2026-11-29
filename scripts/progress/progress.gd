class_name Progress
extends RefCounted
## Play time, the daily contrast step and break reminders, following the ATS18 trial's
## schedule (docs/dichoptic-research.md section 3):
##   - after DECIDE_MINUTES of play in a day, decide once: if the player did well, the good
##     eye's contrast goes one STEP_LOG step up for the next day (x1.26, capped at CAP_LOG above
##     the last balance point), otherwise one step down (10..100 %);
##   - a break reminder every BREAK_MINUTES of play, and a notice at CAP_MINUTES a day
##     (the dose used in the studies; play can go on).
## Depth mode play (scripts/game/depth_logic.gd) counts towards breaks, the daily notice and
## the goal, but not towards "did well": the piece is harder to see there, so its pace says
## nothing about the contrast. The decision waits for DECIDE_MINUTES of normal play.
## "Did well" = lines per minute today at least WELL_FRACTION of the last decided day's
## (at least MIN_LPM on the first day): holding your pace while the good eye gets
## stronger means the weak eye is keeping up.
##
## Files: <cfg_path> keeps today's running totals and the pending contrast; play_log.csv
## next to it has one line per day for a clinician.

const DECIDE_MINUTES := 30.0
const BREAK_MINUTES := 20.0
const CAP_MINUTES := 60.0
const STEP_LOG := 0.1       # the daily step, in log10 units (a factor of about 1.26)
## The step up never goes more than this far (log10 units, a factor of about 1.58) above the
## last balance check's balance point (docs/balance-test-research.md section 3).
const CAP_LOG := 0.2
const MIN_CONTRAST := 0.1
const MAX_CONTRAST := 1.0
const MIN_LPM := 2.0
const WELL_FRACTION := 0.9
const HEADER := "date,minutes,games,lines,best_score,lines_per_minute,good_eye_contrast,did_well,next_contrast,double_vision_reports,gaze_tracked_pct,gaze_piece_or_landing_pct,gaze_in_well_pct,corrected,depth_minutes"
## Gaze within this many degrees of the falling piece or of where it will land (the
## ghost) counts as looking at it: players mostly watch the landing spot.
const PIECE_TOL := 6.0

var cfg_path: String
var csv_path: String

var day := ""                # YYYY-MM-DD of the totals below
var seconds := 0.0           # played today (not paused, not in the balance check)
var games := 0
var lines := 0
var best_score := 0
var contrast := 0.2          # good-eye contrast in use today
var decided := false         # today's step already chosen
var did_well := false
var next_contrast := -1.0    # contrast for the next day, -1 = none chosen
var ref_lpm := -1.0          # lines per minute on the last decided day
var double_reports := 0      # "I see double" presses in the balance check today
var gaze_tracked := 0.0      # play seconds with a valid gaze sample (eye tracking)
var gaze_on_piece := 0.0     # of those, seconds within PIECE_TOL of the piece or its landing spot
var gaze_in_well := 0.0      # of those, seconds looking anywhere in the well
var corrected := ""          # "yes" / "no" (Settings.corrected while playing), "mixed" if it changed
var depth_seconds := 0.0     # of `seconds`, played in depth mode
var depth_lines := 0         # of `lines`, cleared in depth mode

var goal_met := false        # today's daily goal (lines) reached
var goal_streak := 0         # days in a row the goal was reached, up to last_goal_day
var last_goal_day := ""
## Personal bests: marathon / ultra / zen best score or lines, sprint best time (seconds).
var records := {}

## Highest contrast a step up may reach: the last balance point x 10^CAP_LOG, or -1 for no
## cap (no balance check yet). Not saved: the game sets it from Settings (set_balance).
var balance_cap := -1.0
var since_break := 0.0       # not saved: play since the last break reminder
var cap_shown := false


func _init(cfg := "user://progress.cfg") -> void:
	cfg_path = cfg
	csv_path = cfg.get_base_dir().path_join("play_log.csv")
	DirAccess.make_dir_recursive_absolute(cfg.get_base_dir())


## Loads the saved totals and moves to `today`. If the saved day is over, its line is
## final and a chosen next contrast takes effect: returns the contrast to use now.
func open(today: String, current_contrast: float) -> float:
	var c := ConfigFile.new()
	if c.load(cfg_path) == OK:
		day = c.get_value("today", "day", "")
		seconds = c.get_value("today", "seconds", 0.0)
		games = c.get_value("today", "games", 0)
		lines = c.get_value("today", "lines", 0)
		best_score = c.get_value("today", "best_score", 0)
		contrast = c.get_value("today", "contrast", current_contrast)
		decided = c.get_value("today", "decided", false)
		did_well = c.get_value("today", "did_well", false)
		next_contrast = c.get_value("today", "next_contrast", -1.0)
		double_reports = c.get_value("today", "double_reports", 0)
		gaze_tracked = c.get_value("today", "gaze_tracked", 0.0)
		gaze_on_piece = c.get_value("today", "gaze_on_piece", 0.0)
		gaze_in_well = c.get_value("today", "gaze_in_well", 0.0)
		corrected = c.get_value("today", "corrected", "")
		depth_seconds = c.get_value("today", "depth_seconds", 0.0)
		depth_lines = c.get_value("today", "depth_lines", 0)
		ref_lpm = c.get_value("history", "ref_lpm", -1.0)
		goal_met = c.get_value("today", "goal_met", false)
		goal_streak = c.get_value("history", "goal_streak", 0)
		last_goal_day = c.get_value("history", "last_goal_day", "")
		records = c.get_value("history", "records", {})
		cap_shown = seconds >= CAP_MINUTES * 60.0
	var use := current_contrast
	if day != today:
		if day != "" and next_contrast > 0.0:
			use = next_contrast
		_new_day(today, use)
	else:
		contrast = current_contrast
	save()
	return use


func _new_day(today: String, c: float) -> void:
	day = today
	seconds = 0.0
	games = 0
	lines = 0
	best_score = 0
	contrast = c
	decided = false
	did_well = false
	next_contrast = -1.0
	double_reports = 0
	gaze_tracked = 0.0
	gaze_on_piece = 0.0
	gaze_in_well = 0.0
	corrected = ""
	depth_seconds = 0.0
	depth_lines = 0
	goal_met = false
	since_break = 0.0
	cap_shown = false


func minutes() -> float:
	return seconds / 60.0


## Lines per minute of normal (not depth mode) play today.
func lines_per_minute() -> float:
	var s := seconds - depth_seconds
	return 0.0 if s < 1.0 else (lines - depth_lines) / (s / 60.0)


## Adds play time (`depth`: in depth mode). Returns "" or one event: "break", "cap" or
## "decided".
func add_play(delta: float, depth := false) -> String:
	seconds += delta
	since_break += delta
	if depth:
		depth_seconds += delta
	if not decided and seconds - depth_seconds >= DECIDE_MINUTES * 60.0:
		_decide()
		return "decided"
	if not cap_shown and seconds >= CAP_MINUTES * 60.0:
		cap_shown = true
		since_break = 0.0
		return "cap"
	if since_break >= BREAK_MINUTES * 60.0:
		since_break = 0.0
		return "break"
	return ""


func _decide() -> void:
	decided = true
	var lpm := lines_per_minute()
	var target := MIN_LPM if ref_lpm < 0.0 else maxf(MIN_LPM, ref_lpm * WELL_FRACTION)
	did_well = lpm >= target
	next_contrast = step_contrast(contrast, did_well, balance_cap)
	ref_lpm = lpm
	save()


## The next day's contrast: one STEP_LOG step up or down (a factor of 10^0.1, about 1.26:
## 10 % -> 12.6 %, 50 % -> 63 %), never above `cap` (when > 0) and within 10..100 %.
## Proportional steps keep a low contrast from jumping far past the balance point: at 10 %
## a fixed +10 points would double it (docs/research-review.md).
static func step_contrast(c: float, up: bool, cap := -1.0) -> float:
	var n := c * pow(10.0, STEP_LOG if up else -STEP_LOG)
	if up and cap > 0.0:
		n = minf(n, maxf(cap, c))
	return clampf(n, MIN_CONTRAST, MAX_CONTRAST)


## A balance check set a new contrast: it replaces today's and any step already chosen.
func contrast_measured(c: float) -> void:
	contrast = c
	if decided:
		next_contrast = -1.0
	save()


## The last balance check's balance point (Settings.balance; <= 0 for none): sets the cap
## a step up can reach.
func set_balance(balance: float) -> void:
	balance_cap = balance * pow(10.0, CAP_LOG) if balance > 0.0 else -1.0


## One frame of gaze while playing: `angle` is degrees from the nearer of the piece and
## its landing spot (-1 = no sample); `in_well` whether the gaze falls inside the well.
func add_gaze(delta: float, angle: float, in_well: bool) -> void:
	if angle < 0.0:
		return
	gaze_tracked += delta
	if angle <= PIECE_TOL:
		gaze_on_piece += delta
	if in_well:
		gaze_in_well += delta


## Adds cleared lines (`depth`: in depth mode). Returns true the moment today's total
## reaches `goal` (once a day).
func add_lines(n: int, goal := 0, depth := false) -> bool:
	lines += n
	if depth:
		depth_lines += n
	if goal <= 0 or goal_met or lines < goal:
		return false
	goal_met = true
	goal_streak = (goal_streak + 1) if last_goal_day == _yesterday() else 1
	last_goal_day = day
	save()
	return true


## Days in a row the goal was reached, counting today if reached, else up to yesterday.
func streak() -> int:
	return goal_streak if last_goal_day == day or last_goal_day == _yesterday() else 0


func _yesterday() -> String:
	if day == "":
		return ""
	var t := Time.get_unix_time_from_datetime_string(day + "T12:00:00")
	return Time.get_date_string_from_unix_time(t - 86400)


func game_over(score: int) -> void:
	games += 1
	best_score = maxi(best_score, score)
	save()


## Records a finished game; returns true if it is a new personal best for its mode
## ("sprint": fastest completed time; "marathon", "ultra": score; "zen": lines).
func record_game(mode_key: String, score: int, game_lines: int, time: float, completed: bool) -> bool:
	var value: float
	var better: bool
	match mode_key:
		"sprint":
			if not completed:
				return false
			value = time
			better = not records.has(mode_key) or value < records[mode_key]
		"zen":
			value = game_lines
			better = value > records.get(mode_key, 0.0)
		_:
			value = score
			better = value > records.get(mode_key, 0.0)
	if better and value > 0.0:
		records[mode_key] = value
		save()
		return true
	return false


func report_double() -> void:
	double_reports += 1
	save()


## Whether the player's eyes are corrected while playing now (Settings.corrected); call
## while playing. The day's value turns "mixed" if it changes during the day.
func note_corrected(c: bool) -> void:
	var v := "yes" if c else "no"
	if corrected == "":
		corrected = v
	elif corrected != v:
		corrected = "mixed"


func save() -> void:
	var c := ConfigFile.new()
	c.set_value("today", "day", day)
	c.set_value("today", "seconds", seconds)
	c.set_value("today", "games", games)
	c.set_value("today", "lines", lines)
	c.set_value("today", "best_score", best_score)
	c.set_value("today", "contrast", contrast)
	c.set_value("today", "decided", decided)
	c.set_value("today", "did_well", did_well)
	c.set_value("today", "next_contrast", next_contrast)
	c.set_value("today", "double_reports", double_reports)
	c.set_value("today", "gaze_tracked", gaze_tracked)
	c.set_value("today", "gaze_on_piece", gaze_on_piece)
	c.set_value("today", "gaze_in_well", gaze_in_well)
	c.set_value("today", "corrected", corrected)
	c.set_value("today", "depth_seconds", depth_seconds)
	c.set_value("today", "depth_lines", depth_lines)
	c.set_value("history", "ref_lpm", ref_lpm)
	c.set_value("today", "goal_met", goal_met)
	c.set_value("history", "goal_streak", goal_streak)
	c.set_value("history", "last_goal_day", last_goal_day)
	c.set_value("history", "records", records)
	c.save(cfg_path)
	_write_csv()


## play_log.csv: today's line replaced (or added), other days kept.
func _write_csv() -> void:
	if day == "":
		return
	var out := HEADER + "\n"
	if FileAccess.file_exists(csv_path):
		var rows := FileAccess.get_file_as_string(csv_path).split("\n", false)
		for i in range(1, rows.size()):
			if not rows[i].begins_with(day + ","):
				out += rows[i] + "\n"
	if seconds >= 1.0 or games > 0 or double_reports > 0:
		var tracked := "" if gaze_tracked <= 0.0 else "%.0f" % (gaze_tracked / maxf(seconds, 1.0) * 100.0)
		var on_piece := "" if gaze_tracked <= 0.0 else "%.0f" % (gaze_on_piece / gaze_tracked * 100.0)
		var in_well := "" if gaze_tracked <= 0.0 else "%.0f" % (gaze_in_well / gaze_tracked * 100.0)
		out += "%s,%.1f,%d,%d,%d,%.2f,%.3f,%s,%s,%d,%s,%s,%s,%s,%.1f\n" % [day, minutes(), games, lines, best_score,
			lines_per_minute(), contrast, ("yes" if did_well else "no") if decided else "",
			"%.3f" % next_contrast if next_contrast > 0.0 else "", double_reports, tracked, on_piece, in_well, corrected,
			depth_seconds / 60.0]
	var f := FileAccess.open(csv_path, FileAccess.WRITE)
	if f:
		f.store_string(out)
