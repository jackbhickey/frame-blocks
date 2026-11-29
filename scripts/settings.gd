extends Node
## Player settings that persist between runs (autoload "Settings"), plus a log of balance
## test results a clinician can read. Files, in Godot's user folder
## (Windows: %APPDATA%\Godot\app_userdata\Frame Blocks; Linux: ~/.local/share/godot/...):
##   settings.cfg       weak eye, good-eye contrast, last balance result
##   balance_log.csv    one line per balance test

signal changed

const PATH := "user://settings.cfg"
const LOG_PATH := "user://balance_log.csv"

## 0 = left eye is the weak eye, 1 = right.
var weak_eye := 0
## Contrast of what only the good (fellow) eye sees, 0..1. Trials started at 0.2.
var fellow_contrast := 0.2
## Last measured balance point (fellow / weak contrast ratio), or -1 if never measured.
var balance := -1.0
var balance_date := ""
## Game options from the menu.
var mode := 0              # GameRules.Mode
var start_level := 1
var daily_goal := 100      # lines a day
## Day (YYYY-MM-DD) of the last eye check, done or skipped: Play runs it once a day.
var eye_check_date := ""
## Foveated rendering (lower detail at the edges of the view): 0 off, 1 low, 2 medium,
## 3 high. Off by default: the native Steam Frame build warped on head turns, and the GPU
## has headroom without it. Applied by xr_start.gd.
var foveation := 0
## Whether the player wears their correction (glasses, contacts or headset lens inserts)
## while playing. Logged with every day and test, so results with and without correction
## aren't mixed up (docs/research-review.md section 5).
var corrected := false
## Depth mode (scripts/game/depth_logic.gd): the falling piece shown only in 3D, in a field of
## dots. The disparity the next depth game starts at, seconds of arc.
var depth_mode := false
var depth_arcsec := DepthLogic.START


func _ready() -> void:
	load_settings()


func has_balance() -> bool:
	return balance > 0.0


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		return
	weak_eye = cfg.get_value("eyes", "weak_eye", weak_eye)
	fellow_contrast = cfg.get_value("eyes", "fellow_contrast", fellow_contrast)
	balance = cfg.get_value("balance", "value", balance)
	balance_date = cfg.get_value("balance", "date", balance_date)
	mode = cfg.get_value("game", "mode", mode)
	start_level = cfg.get_value("game", "start_level", start_level)
	daily_goal = cfg.get_value("game", "daily_goal", daily_goal)
	eye_check_date = cfg.get_value("eyes", "eye_check_date", eye_check_date)
	foveation = cfg.get_value("display", "foveation", foveation)
	corrected = cfg.get_value("eyes", "corrected", corrected)
	depth_mode = cfg.get_value("game", "depth_mode", depth_mode)
	depth_arcsec = cfg.get_value("game", "depth_arcsec", depth_arcsec)
	changed.emit()


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("eyes", "weak_eye", weak_eye)
	cfg.set_value("eyes", "fellow_contrast", fellow_contrast)
	cfg.set_value("balance", "value", balance)
	cfg.set_value("balance", "date", balance_date)
	cfg.set_value("game", "mode", mode)
	cfg.set_value("game", "start_level", start_level)
	cfg.set_value("game", "daily_goal", daily_goal)
	cfg.set_value("eyes", "eye_check_date", eye_check_date)
	cfg.set_value("display", "foveation", foveation)
	cfg.set_value("eyes", "corrected", corrected)
	cfg.set_value("game", "depth_mode", depth_mode)
	cfg.set_value("game", "depth_arcsec", depth_arcsec)
	cfg.save(PATH)
	changed.emit()


## Stores a finished balance test. Reliable results also set the game's good-eye contrast.
func record_balance(result: Dictionary) -> void:
	var now := Time.get_datetime_string_from_system()
	if result.reliable:
		balance = result.balance
		balance_date = now
		fellow_contrast = result.fellow_contrast
		save_settings()
	var same_log := "" if is_nan(result.same_log) else "%.3f" % result.same_log
	CsvLog.append(LOG_PATH, "date,weak_eye,balance,log_balance,staircase_gap,reversals_a,reversals_b,catch_weak,catch_fellow,catch_same,trials,reliable,reason,fellow_contrast_set,same_rate,same_log,gaze_samples,fixation_breaks,corrected",
		"%s,%s,%.3f,%.3f,%.3f,%d,%d,%.2f,%.2f,%.2f,%d,%s,%s,%.3f,%.2f,%s,%d,%d,%s" % [
		now, "left" if weak_eye == 0 else "right", result.balance, result.log_balance,
		result.gap, result.reversals[0], result.reversals[1], result.catch_weak,
		result.catch_fellow, result.catch_same, result.trials, result.reliable,
		result.reason.replace(",", ";"), fellow_contrast, result.same_rate, same_log,
		result.get("gaze_samples", 0), result.get("fixation_breaks", 0), corrected_text()])


## "yes" / "no": whether the player said their eyes are corrected (glasses, contacts or
## headset lens inserts) while playing; a column in every log.
func corrected_text() -> String:
	return "yes" if corrected else "no"
