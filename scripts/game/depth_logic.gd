class_name DepthLogic
extends RefCounted
## Depth mode's difficulty: the disparity (how far the falling piece floats in front of the
## dot field, in seconds of arc) follows a 3-down / 1-up staircase on log10 arcseconds
## (scripts/vision/log_staircase.gd), one step per piece. A piece placed without peeking
## counts as seen; a peek (grip held) as not seen. Three unpeeked pieces in a row make the
## next ones a step harder, a peek makes them a step easier, so the disparity settles near
## the finest depth the player places about four pieces in five at without help.
##
## Peeking is the player's own report: a piece dropped blindly also counts as seen. The
## start screen's hint asks players to peek whenever they lose the piece.

const START := 1200.0      # 20 minutes of arc: easy to see for most people with some 3D vision
const EASIEST := 2400.0
## Below a quarter of a pixel at the Steam Frame's ~20 pixels a degree (180 arcsec a pixel)
## the smoothed dot edges barely move.
const HARDEST := 40.0
const RUN := 3             # unpeeked pieces in a row for one step down
const LOG_PATH := "user://depth_log.csv"
const HEADER := "date,mode,minutes,pieces,peeks,start_arcsec,end_arcsec,estimate_arcsec,best_run_arcsec,good_eye_contrast,corrected"

var stair: LogStaircase
var start_arcsec := START
var pieces := 0
var peeks := 0
var seconds := 0.0
## Finest disparity at which RUN pieces in a row were placed without a peek, -1 if none.
var best := -1.0
var _run := 0


func _init(start := START) -> void:
	start_arcsec = clampf(start, HARDEST, EASIEST)
	stair = LogStaircase.new(log10(start_arcsec), log10(HARDEST), log10(EASIEST), 0.2, 0.1, RUN)
	stair.max_trials = 1 << 30
	stair.max_reversals = 1 << 30


static func log10(v: float) -> float:
	return log(v) / log(10.0)


## The disparity now, seconds of arc.
func arcsec() -> float:
	return pow(10.0, stair.value)


## A piece locked; `peeked` if grip was held at any time while it fell.
func piece_done(peeked: bool) -> void:
	pieces += 1
	if peeked:
		peeks += 1
		_run = 0
	else:
		_run += 1
		if _run >= RUN:
			best = arcsec() if best < 0.0 else minf(best, arcsec())
	stair.update(not peeked)


## Mean of the recent reversals (the staircase's threshold), or the current value.
func estimate() -> float:
	return pow(10.0, stair.estimate())


## Where the next game starts: a step easier than this game's threshold, so it opens with a
## few successes.
func next_start() -> float:
	return clampf(pow(10.0, stair.estimate() + stair.small_step), HARDEST, EASIEST)


## Sideways offset (metres) that makes `arcsec` of disparity at `distance` metres.
static func shift_metres(p_arcsec: float, distance: float) -> float:
	return distance * tan(deg_to_rad(p_arcsec / 3600.0))


## The log row for this game ("" when no piece was placed).
func log_line(date: String, mode: String, contrast: float, corrected: String) -> String:
	if pieces == 0:
		return ""
	return "%s,%s,%.1f,%d,%d,%.0f,%.0f,%.0f,%s,%.3f,%s" % [date, mode, seconds / 60.0, pieces, peeks,
		start_arcsec, arcsec(), estimate(), "%.0f" % best if best > 0.0 else "", contrast, corrected]
