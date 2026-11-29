class_name HistoryView
extends Node3D
## The history screen (both eyes), in the menus' block style: pages for days of play,
## balance checks, eye checks and personal bests, read from the logs (play_log.csv,
## balance_log.csv, eye_check_log.csv) and progress.cfg. Charts are columns of blocks.
## Left / right turns the page, B closes. The origin is the backboard's centre.

const WIDTH := 0.78
const HEIGHT := 0.62
const PAD := 0.032
const PAGES := ["Play", "Balance", "Vision", "Eye checks", "Records"]
const ROW := 0.031
const MONTHS := ["Jan", "Feb", "Mar", "Apr", "May", "Jun", "Jul", "Aug", "Sep", "Oct", "Nov", "Dec"]
const L := HORIZONTAL_ALIGNMENT_LEFT
const R := HORIZONTAL_ALIGNMENT_RIGHT

var page := 0
var progress: Progress
var _prev := {}
var _body: Node3D


func _ready() -> void:
	visible = false


func open(p_progress: Progress, start_page := 0) -> void:
	progress = p_progress
	page = start_page
	_prev = {"left": true, "right": true}
	visible = true
	_build()


func close() -> void:
	visible = false


## Returns "close" when B is pressed, else "".
func handle(input: GameInput) -> String:
	if input.rotate_ccw:
		return "close"
	var l := _edge("left", input.left)
	var r := _edge("right", input.right)
	if l or r:
		page = wrapi(page + (1 if r else -1), 0, PAGES.size())
		_build()
	return ""


func _edge(key: String, held: bool) -> bool:
	var was: bool = _prev.get(key, false)
	_prev[key] = held
	return held and not was


# --- data -----------------------------------------------------------------------------

static func read_csv(path: String) -> Array:
	var out := []
	if not FileAccess.file_exists(path):
		return out
	var lines := FileAccess.get_file_as_string(path).split("\n", false)
	if lines.is_empty():
		return out
	var head := lines[0].split(",")
	for i in range(1, lines.size()):
		var v := lines[i].split(",")
		var row := {}
		for j in head.size():
			row[head[j]] = v[j] if j < v.size() else ""
		out.append(row)
	return out


static func short_date(s: String) -> String:
	if s.length() < 10:
		return s
	var m := s.substr(5, 2).to_int()
	return "%d %s" % [s.substr(8, 2).to_int(), MONTHS[clampi(m - 1, 0, 11)]]


## Finest disparity placed three pieces running without a peek, over all depth mode games.
func _depth_best() -> String:
	var path := _play_path().get_base_dir().path_join(DepthLogic.LOG_PATH.get_file())
	var best := -1.0
	for r in read_csv(path):
		var b: float = r.get("best_run_arcsec", "").to_float()
		if b > 0.0 and (best < 0.0 or b < best):
			best = b
	return "-" if best < 0.0 else "%d arcsec" % roundi(best)


func _play_path() -> String:
	return progress.csv_path if progress else "user://play_log.csv"


# --- drawing --------------------------------------------------------------------------

func _build() -> void:
	UI.clear(self)
	UI.frame(self, WIDTH, HEIGHT)
	var left := -WIDTH / 2.0 + PAD
	var top := HEIGHT / 2.0 - PAD
	UI.text(self, "History", 64, UI.TEXT, Vector3(left, top - 0.02, 0.001))
	# Tabs: blocks; the current page lit in a piece colour and pulled out.
	var x := WIDTH / 2.0 - PAD
	for i in range(PAGES.size() - 1, -1, -1):
		var w: float = 0.03 + PAGES[i].length() * 0.0118
		var sel := i == page
		var s := UI.slab(self, Vector3(w, 0.032, 0.01), Vector3(x - w / 2.0, top - 0.02, 0.01 if sel else 0.0),
			UI.PIECES[(i * 2) % UI.PIECES.size()] if sel else UI.SLAB)
		UI.text(s, PAGES[i], 30, UI.INK if sel else UI.DIM, Vector3(0, 0.0005, 0.0055), HORIZONTAL_ALIGNMENT_CENTER)
		x -= w + 0.008

	_body = Node3D.new()
	_body.position = Vector3(0, top - 0.065, 0)
	add_child(_body)
	match page:
		0: _page_play()
		1: _page_balance()
		2: _page_vision()
		3: _page_eye()
		4: _page_records()

	UI.hints(self, [["B", "back"], ["stick", "page"]], Vector3(left, -HEIGHT / 2.0 + PAD - 0.002, 0.002))


func _empty(msg: String) -> void:
	UI.text(_body, msg, 36, UI.DIM, Vector3(0, -0.2, 0.002), HORIZONTAL_ALIGNMENT_CENTER)


## Columns of blocks for `values` (oldest first), one block per `per` units; `labels`
## under them, `tops` over them, `colors` per column; `ref` marks a level at the side.
func _chart(values: Array, labels: Array, tops: Array, colors: Array, per: float,
		caption: String, ref := -1.0, ref_label := "") -> float:
	var w := WIDTH - 2 * PAD
	var cell := 0.0095
	var max_blocks := 12
	var y0 := -0.036 - max_blocks * cell       # the chart's floor
	UI.text(_body, caption, 28, UI.FAINT, Vector3(-w / 2.0, -0.006, 0.002))
	UI.slab(_body, Vector3(w, 0.004, 0.01), Vector3(0, y0 - 0.002, 0), UI.FRAME)
	if ref > 0.0:
		var ry := y0 + minf(ref / per, max_blocks) * cell
		UI.panel(_body, Vector2(w, 0.0012), Vector3(0, ry, -0.001), UI.FAINT.darkened(0.3))
		UI.text(_body, ref_label, 24, UI.FAINT, Vector3(w / 2.0, ry + 0.008, 0.002), R)
	var n := values.size()
	var slot := w / maxf(n, 10)
	var cells := []
	var cols := []
	for i in n:
		var cx := -w / 2.0 + slot * (i + 0.5)
		var blocks := clampi(ceili(values[i] / per - 0.01), 1 if values[i] > 0.0 else 0, max_blocks)
		for b in blocks:
			for c in [-0.5, 0.5]:
				cells.append(Vector3(cx + c * cell, y0 + (b + 0.5) * cell, 0.004))
				cols.append(colors[i])
		UI.text(_body, tops[i], 24, UI.TEXT, Vector3(cx, y0 + blocks * cell + 0.01, 0.002), HORIZONTAL_ALIGNMENT_CENTER)
		UI.text(_body, labels[i], 22, UI.FAINT, Vector3(cx, y0 - 0.014, 0.002), HORIZONTAL_ALIGNMENT_CENTER)
	if not cells.is_empty():
		UI.cubes(_body, cells, cols, cell)
	return y0 - 0.034


## A table: cols [[title, x (from the left edge), align]], rows of strings, newest first.
func _table(cols: Array, rows: Array, y: float, colors := []) -> void:
	var left := -(WIDTH - 2 * PAD) / 2.0
	for c in cols:
		if c[0] != "":
			UI.text(_body, c[0], 24, UI.FAINT, Vector3(left + c[1], y, 0.002), c[2])
	y -= 0.022
	for r in rows.size():
		var yc := y - ROW / 2.0
		if r % 2 == 0:
			UI.panel(_body, Vector2(WIDTH - 2 * PAD + 0.012, ROW), Vector3(0, yc, -0.0005), UI.STRIPE)
		for j in cols.size():
			var col: Color = colors[r][j] if r < colors.size() and colors[r] is Array else UI.TEXT
			UI.text(_body, rows[r][j], 28, col, Vector3(left + cols[j][1], yc, 0.002), cols[j][2])
		y -= ROW


func _page_play() -> void:
	var days := read_csv(_play_path())
	if days.is_empty():
		_empty("No days played yet.")
		return
	var recent := days.slice(maxi(0, days.size() - 14))
	var values := []
	var labels := []
	var tops := []
	var colors := []
	for d in recent:
		var m: float = d.minutes.to_float()
		values.append(m)
		labels.append(d.date.substr(8, 2).trim_prefix("0"))
		tops.append(str(roundi(m)))
		colors.append(UI.GOOD if d.did_well == "yes" else (UI.WARN if d.did_well == "no" else UI.ACCENT))
	var y := _chart(values, labels, tops, colors, 5.0,
		"MINUTES A DAY, ONE BLOCK = 5 MIN   green: did well (contrast up)   orange: contrast down",
		Progress.DECIDE_MINUTES, "30 min")
	var rows := []
	var tint := []
	for i in range(days.size() - 1, maxi(-1, days.size() - 6), -1):
		var d: Dictionary = days[i]
		var next := ""
		if d.next_contrast != "":
			next = "%s to %d %%" % ["up" if d.did_well == "yes" else "down", roundi(d.next_contrast.to_float() * 100)]
		rows.append([short_date(d.date), "%.0f" % d.minutes.to_float(), d.lines,
			"%.1f" % d.lines_per_minute.to_float(), "%d %%" % roundi(d.good_eye_contrast.to_float() * 100),
			next, (d.gaze_in_well_pct + " %") if d.gaze_in_well_pct != "" else ""])
		tint.append([UI.TEXT, UI.TEXT, UI.TEXT, UI.TEXT, UI.TEXT,
			UI.GOOD if d.did_well == "yes" else UI.WARN, UI.DIM])
	_table([["Day", 0.0, L], ["Minutes", 0.19, R], ["Lines", 0.28, R], ["Lines/min", 0.4, R],
		["Good eye", 0.5, R], ["Tomorrow", 0.52, L], ["Gaze", 0.716, R]], rows, y, tint)


func _page_balance() -> void:
	var tests := read_csv(Settings.LOG_PATH)
	if tests.is_empty():
		_empty("No balance checks yet.")
		return
	var recent := tests.slice(maxi(0, tests.size() - 12))
	var values := []
	var labels := []
	var tops := []
	var colors := []
	for t in recent:
		var b: float = t.balance.to_float() * 100.0
		values.append(b)
		labels.append(short_date(t.date))
		tops.append("%d %%" % roundi(b))
		colors.append(UI.PIECES[0] if t.reliable == "true" else UI.FAINT)
	var y := _chart(values, labels, tops, colors, 2.5 if values.max() <= 30.0 else 10.0,
		"BALANCE: HOW STRONG THE WEAK EYE IS NEXT TO THE GOOD EYE   grey: unreliable")
	var rows := []
	var tint := []
	for i in range(tests.size() - 1, maxi(-1, tests.size() - 6), -1):
		var t: Dictionary = tests[i]
		var ok: bool = t.reliable == "true"
		var gaze: String = t.get("gaze_samples", "")
		rows.append([short_date(t.date) + "  " + t.date.substr(11, 5), "%d %%" % roundi(t.balance.to_float() * 100),
			"yes" if ok else "no", "%d %%" % roundi(t.fellow_contrast_set.to_float() * 100),
			"yes" if gaze != "" and gaze.to_int() > 0 else "", t.reason.replace(";", ",").left(34)])
		tint.append([UI.TEXT, UI.TEXT, UI.GOOD if ok else UI.WARN, UI.TEXT, UI.DIM, UI.DIM])
	_table([["When", 0.0, L], ["Balance", 0.24, R], ["Reliable", 0.36, R], ["Good eye", 0.47, R],
		["Gaze", 0.55, R], ["Note", 0.58, L]], rows, y, tint)


## Sharpness (both eyes) and depth results. The chart counts the weak eye's chart lines
## above 6/120 (logMAR 1.3): one block per line, so taller is sharper.
func _page_vision() -> void:
	var acuity := read_csv(VisionTestView.ACUITY_LOG)
	var stereo := read_csv(VisionTestView.STEREO_LOG)
	if acuity.is_empty() and stereo.is_empty():
		_empty("No sharpness or depth tests yet.\nThey're on the start screen, under EYES.")
		return
	var y := -0.012
	var weak := acuity.filter(func(r): return r.eye == "weak")
	if not weak.is_empty():
		var recent := weak.slice(maxi(0, weak.size() - 12))
		var values := []
		var labels := []
		var tops := []
		var colors := []
		for r in recent:
			values.append(maxf(0.0, (AcuityLogic.EASIEST - r.logmar.to_float()) * 10.0))
			labels.append(short_date(r.date))
			tops.append(r.snellen_6)
			colors.append(UI.PIECES[2] if r.at_limit != "yes" else UI.FAINT)
		y = _chart(values, labels, tops, colors, 1.0,
			"WEAK EYE SHARPNESS, ONE BLOCK = ONE CHART LINE   taller is sharper; grey: at the headset's limit")
	var rows := []
	var tint := []
	for i in range(acuity.size() - 1, maxi(-1, acuity.size() - 5), -1):
		var r: Dictionary = acuity[i]
		var lim: bool = r.at_limit == "yes"
		rows.append([short_date(r.date) + "  " + r.date.substr(11, 5),
			("Weak" if r.eye == "weak" else "Good") + " (" + r.side + ")", r.snellen_6,
			"%.2f" % r.logmar.to_float(), "headset limit" if lim else ""])
		tint.append([UI.TEXT, UI.TEXT, UI.TEXT, UI.DIM, UI.FAINT])
	if not rows.is_empty():
		_table([["Sharpness", 0.0, L], ["Eye", 0.20, L], ["Chart", 0.42, R], ["logMAR", 0.53, R],
			["", 0.56, L]], rows, y, tint)
		y -= 0.022 + ROW * rows.size() + 0.03
	rows = []
	tint = []
	for i in range(stereo.size() - 1, maxi(-1, stereo.size() - 3), -1):
		var s: Dictionary = stereo[i]
		var none: bool = s.none_seen == "yes"
		rows.append([short_date(s.date) + "  " + s.date.substr(11, 5),
			"none seen" if none else "%s seconds of arc" % s.arcsec,
			"headset limit" if s.at_limit == "yes" else ""])
		tint.append([UI.TEXT, UI.WARN if none else UI.TEXT, UI.FAINT])
	if not rows.is_empty():
		_table([["Depth", 0.0, L], ["Finest depth seen", 0.20, L], ["", 0.56, L]], rows, y, tint)


func _page_eye() -> void:
	var checks := read_csv(EyeCheckView.LOG_PATH)
	if checks.is_empty():
		_empty("No eye checks yet.")
		return
	UI.text(_body, "WHERE THE CROSS LINED UP   0 = straight; a few tenths of a degree is normal",
		28, UI.FAINT, Vector3(-(WIDTH - 2 * PAD) / 2.0, -0.006, 0.002))
	var rows := []
	for i in range(checks.size() - 1, maxi(-1, checks.size() - 12), -1):
		var c: Dictionary = checks[i]
		rows.append([short_date(c.date) + "  " + c.date.substr(11, 5),
			"%+.2f°" % c.offset_h_deg.to_float(), "%+.2f°" % c.offset_v_deg.to_float(),
			"%+.1f" % c.offset_h_prism.to_float(), "%+.1f" % c.offset_v_prism.to_float(),
			"yes" if c.arm_vanished == "yes" else ""])
	_table([["When", 0.0, L], ["Sideways", 0.30, R], ["Up / down", 0.44, R],
		["Prism side", 0.58, R], ["Prism up", 0.716, R]], rows, -0.04)


func _page_records() -> void:
	var rec: Dictionary = progress.records if progress else {}
	var days := read_csv(_play_path())
	var minutes := 0.0
	var lines := 0
	for d in days:
		minutes += d.minutes.to_float()
		lines += d.lines.to_int()
	var sprint := "-"
	if rec.has("sprint"):
		sprint = "%d:%04.1f" % [floori(rec.sprint / 60.0), fmod(rec.sprint, 60.0)]
	var rows := [
		["Marathon", "best score", str(int(rec.get("marathon", 0))) if rec.has("marathon") else "-"],
		["Sprint (40 lines)", "fastest", sprint],
		["Ultra (2 minutes)", "best score", str(int(rec.get("ultra", 0))) if rec.has("ultra") else "-"],
		["Zen", "most lines", str(int(rec.get("zen", 0))) if rec.has("zen") else "-"],
		["Depth mode", "finest depth", _depth_best()],
	]
	UI.text(_body, "PERSONAL BESTS", 28, UI.FAINT, Vector3(-(WIDTH - 2 * PAD) / 2.0, -0.006, 0.002))
	_table([["", 0.0, L], ["", 0.40, R], ["", 0.716, R]], rows, -0.012)
	var streak := progress.streak() if progress else 0
	var y := -0.012 - 0.022 - ROW * rows.size() - 0.036
	UI.text(_body, "ALL TIME", 28, UI.FAINT, Vector3(-(WIDTH - 2 * PAD) / 2.0, y, 0.002))
	_table([["", 0.0, L], ["", 0.716, R]], [
		["Days played", str(days.size())],
		["Time played", "%d h %02d min" % [floori(minutes / 60.0), roundi(fmod(minutes, 60.0))]],
		["Lines cleared", str(lines)],
		["Daily goal streak", "%d day%s" % [streak, "" if streak == 1 else "s"]],
	], y - 0.006)
