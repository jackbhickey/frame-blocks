extends Node3D
## Draws a GameRules game in 3D and runs it: the well, the stack, the falling piece, its
## ghost, the next queue, the hold slot and the score. Each part has its own per-eye
## material (shaders/dichoptic.gdshader). This node sits at the bottom centre of the well.

const CELL := 0.03        # metres per cell: the well is 0.3 m wide, 0.6 m tall
const PREVIEW := 0.7      # next / hold cells relative to CELL
const BACKGROUND := Color(0.08, 0.08, 0.1)
const SHADER := preload("res://shaders/dichoptic.gdshader")
const DEPTH_SHADER := preload("res://shaders/depth_dots.gdshader")

@export var controls: Controls

@export_group("Per-eye contrast")
## Which eye is the weak (amblyopic) one.
@export_enum("Left", "Right") var weak_eye := 0:
	set(v):
		weak_eye = v
		RenderingServer.global_shader_parameter_set("dichoptic_weak_eye", v)
## Off: everything at full contrast in both eyes.
@export var dichoptic := true:
	set(v):
		dichoptic = v
		RenderingServer.global_shader_parameter_set("dichoptic_enabled", v)
## Contrast of the settled stack in the fellow (good) eye. Trials started at 0.2.
@export_range(0.0, 1.0, 0.05) var fellow_stack_contrast := 0.2:
	set(v):
		fellow_stack_contrast = v
		_apply_contrast()
## Also show the stack to the weak eye (easier; the game then no longer needs both eyes).
@export var stack_to_weak_eye := false:
	set(v):
		stack_to_weak_eye = v
		_apply_contrast()
@export var show_ghost := true

@export_group("Placement")
## Where the well goes relative to the head when the game starts or the view is recentred:
## metres in front, and how far the well's middle sits below eye level (seated play).
@export var distance := 0.75
## How close (metres) a hand must be to the handle under the well to grab it with grip.
@export var grab_reach := 0.15
@export var below_eye := 0.12
@export var camera: XRCamera3D

## The balance check (scripts/balance/balance_view.gd), a child of the camera.
@export var balance: BalanceView
## The session-start eye check (headset fit, nonius alignment), also a camera child.
@export var eye_check: EyeCheckView
## The sharpness and depth tests (scripts/vision/vision_test_view.gd), also a camera child.
@export var vision: VisionTestView

var rules := GameRules.new()
var paused := false

var _stack: MultiMeshInstance3D
var _piece: MultiMeshInstance3D
var _ghost: MultiMeshInstance3D
var _next: MultiMeshInstance3D
var _hold: MultiMeshInstance3D
var _mat_stack: ShaderMaterial
var _mat_ghost: ShaderMaterial
var _mat_weak: ShaderMaterial
var _mat_both: ShaderMaterial
var _hud: Label3D
var _banner: Label3D
var _over_time := 0.0

## Play time and the daily contrast step (scripts/progress/progress.gd). Only in the
## headset, or on the desktop with FB_PROGRESS_FILE=<cfg path> (tests), so desktop runs
## never touch the player's log.
var progress: Progress
var _notice := ""          # shown while paused for a break or the daily notice
var _menu: GameMenu
var _new_best := false     # the game that just ended set a personal best
var _toast := ""           # a short message over the well (daily goal reached)
var _toast_time := 0.0
var _save_timer := 0.0
const RETEST_DAYS := 7     # the start screen asks for a balance check when the last is older
const RETEST_VISION_DAYS := 14   # sharpness and depth tests: "due" after two weeks
var _game: Node3D          # the well, pieces, HUD: hidden on the start screen
var _history: HistoryView
## "title" (start screen), "history" (from the start screen) or "game".
var _screen := "title"
var _play_after_eye := false   # Play ran the day's eye check first: start the game after it
## Calibrated passthrough (scripts/passthrough.gd): the room through the cameras, the good
## eye's contrast lowered. Started from the start screen; _screen is "passthrough" meanwhile.
var _passthrough: Passthrough
var _pt_contrast := 1.0        # the contrast shown now (left / right nudge it; not saved)
var _pt_note: Label3D          # how to leave, head-locked; fades after a few seconds
var _pt_note_time := 0.0
var _pt_prev := {}
const PT_NOTE_SECONDS := 6.0
## Depth mode (scripts/game/depth_logic.gd, shaders/depth_dots.gdshader): the falling piece
## is hidden in a field of dots and stands out only in 3D. Grip held peeks (shows it as in
## normal play) instead of holding a piece; each piece moves the disparity staircase.
var depth_on := false
var depth: DepthLogic
var _depth_quad: MeshInstance3D
var _depth_mat: ShaderMaterial
var _depth_img: Image
var _depth_tex: ImageTexture
var _depth_key := ""          # piece type, place and turn when the dots were last renewed
var _depth_seed := 0
var _peek := false            # grip held now
var _peeked := false          # grip held at some point while this piece fell
var _depth_view := -1         # FB_DEPTH_VIEW: draw the dots as this eye on the desktop


func _ready() -> void:
	_mat_both = _material()
	_mat_weak = _material()
	_mat_weak.set_shader_parameter("fellow_alpha", 0.0)
	_mat_stack = _material()
	_mat_ghost = _material()
	# Saved settings (weak eye, good-eye contrast from the last balance check).
	weak_eye = Settings.weak_eye
	var xr_on := XRServer.find_interface("OpenXR") != null and XRServer.find_interface("OpenXR").is_initialized()
	var progress_file := OS.get_environment("FB_PROGRESS_FILE")
	if xr_on or progress_file != "":
		progress = Progress.new(progress_file if progress_file != "" else "user://progress.cfg")
		var c := progress.open(Time.get_date_string_from_system(), Settings.fellow_contrast)
		progress.set_balance(Settings.balance)   # caps the daily step up (docs/research-review.md)
		if not is_equal_approx(c, Settings.fellow_contrast):
			Settings.fellow_contrast = c   # yesterday's step takes effect today
			Settings.save_settings()
	fellow_stack_contrast = Settings.fellow_contrast
	_apply_contrast()
	if balance:
		balance.finished.connect(_on_balance_finished)
	if eye_check:
		eye_check.finished.connect(_on_eye_check_finished)
	if vision:
		vision.finished.connect(_on_vision_finished)

	_game = Node3D.new()
	add_child(_game)
	_build_well()
	_stack = _multimesh(GameRules.COLS * GameRules.VISIBLE_ROWS + 40, CELL, _mat_stack)
	_ghost = _multimesh(4, CELL, _mat_ghost)
	_piece = _multimesh(4, CELL, _mat_weak)
	_next = _multimesh(4 * GameRules.NEXT_COUNT, CELL * PREVIEW, _mat_weak)
	_hold = _multimesh(4, CELL * PREVIEW, _mat_weak)
	_build_depth()
	_build_hud()
	_passthrough = Passthrough.new()
	_passthrough.camera = camera
	_passthrough.hide_while_running = [self]   # the well, the menus, the history
	add_child(_passthrough)

	if controls:
		controls.pause_pressed.connect(_toggle_pause)
	# On the desktop there is only one view (the left eye's), so show everything.
	var xr := XRServer.find_interface("OpenXR")
	if not (xr and xr.is_initialized()):
		dichoptic = false
	elif camera:
		# Place the well once tracking runs, and again whenever the view is recentred.
		var origin := camera.get_parent()
		if origin.has_signal("focus_gained"):
			origin.focus_gained.connect(_place_soon, CONNECT_ONE_SHOT)
		if origin.has_signal("pose_recentered"):
			origin.pose_recentered.connect(_place_soon)
	rules.spawned.connect(_draw_previews)
	rules.locked.connect(_draw_stack)
	rules.locked.connect(_on_piece_locked)
	rules.lines_cleared.connect(_on_lines_cleared)
	rules.game_over.connect(_on_game_over)
	rules.mode = Settings.mode
	rules.start_level = Settings.start_level
	# FB_DEPTH=1 plays depth mode on the desktop; FB_DEPTH_VIEW=0|1 draws its dots as that
	# eye (the desktop shows one view, so the piece is invisible there, as to one eye).
	if OS.get_environment("FB_DEPTH") == "1":
		Settings.depth_mode = true
	if OS.has_environment("FB_DEPTH_VIEW"):
		_depth_view = OS.get_environment("FB_DEPTH_VIEW").to_int()
	_setup_depth()
	rules.start()
	_draw_stack()
	_draw_previews()

	# Test hooks (desktop): FB_EYE=weak|fellow shows that eye's view with the per-eye
	# contrast on; FB_DEMO=1 plays random moves; FB_SHOT=<file.png> saves a screenshot
	# after FB_SHOT_AFTER seconds (default 4) and quits.
	match OS.get_environment("FB_EYE"):
		"weak":
			dichoptic = true
			weak_eye = 0  # the desktop shows view 0, the left eye
		"fellow":
			dichoptic = true
			weak_eye = 1
	_demo = OS.get_environment("FB_DEMO") == "1"
	_shot = OS.get_environment("FB_SHOT")
	if OS.has_environment("FB_SHOT_AFTER"):
		_shot_after = OS.get_environment("FB_SHOT_AFTER").to_float()
	# FB_BALANCE=intro|trial|choose|result opens the balance check at that step
	# (for screenshots; result shows a simulated run).
	if OS.has_environment("FB_BALANCE"):
		_debug_balance.call_deferred(OS.get_environment("FB_BALANCE"))
	# The start screen opens at launch, except for the desktop test hooks that show the game.
	# FB_TITLE=history opens the history (FB_TITLE_PAGE=n its page).
	var to_game := _demo or OS.has_environment("FB_BALANCE") or OS.has_environment("FB_MENU") \
		or OS.has_environment("FB_OVER") or OS.has_environment("FB_EYECHECK") or OS.has_environment("FB_EYE")
	if to_game:
		_screen = "game"
	else:
		_show_title()
		if OS.get_environment("FB_TITLE") == "history":
			_menu_action("history")
			_history.page = OS.get_environment("FB_TITLE_PAGE").to_int()
			_history._build()
	# FB_MENU=1 opens the pause menu; FB_OVER=1 ends the game at once (screenshots).
	if OS.get_environment("FB_MENU") == "1":
		_toggle_pause.call_deferred()
	if OS.get_environment("FB_OVER") == "1":
		(func(): rules._end()).call_deferred()
	# FB_VISION=acuity|stereo[:trial|result] opens a sharpness / depth test (screenshots).
	if OS.has_environment("FB_VISION") and vision:
		(func():
			var v := OS.get_environment("FB_VISION").split(":")
			start_vision(v[0])
			if v.size() > 1:
				vision.debug_show(v[1])).call_deferred()
	# FB_EYECHECK=fit|nonius opens the eye check at that step (nonius: weak arms offset).
	if OS.has_environment("FB_EYECHECK") and eye_check:
		(func():
			start_eye_check()
			if OS.get_environment("FB_EYECHECK") == "nonius":
				eye_check.offset = Vector2(0.02, -0.01)
				eye_check._go(EyeCheckView.Step.NONIUS)).call_deferred()


func _debug_balance(at: String) -> void:
	start_balance_test()
	if at == "intro":
		return
	balance._next_trial()
	match at:
		"trial":
			balance._go(BalanceView.Step.FLASH)
			balance.set_process(false)
			set_process(false)
			await get_tree().create_timer(_shot_after).timeout
			get_viewport().get_texture().get_image().save_png(_shot)
			print("screenshot: ", _shot)
			get_tree().quit()
		"choose":
			balance._go(BalanceView.Step.CHOOSE)
		"result":
			var lg: BalanceLogic = balance.logic
			while not lg.finished():
				var t := lg.next_trial()
				# Simulated player whose true balance is 0.3 (about -0.52 log).
				var p_fellow := 1.0 / (1.0 + exp(-(t.x + 0.52) / 0.08))
				var pick: int = t.answer if t.answer >= 0 else (t.fellow_shape if randf() < p_fellow else t.weak_shape)
				lg.answer(t.choices.find(pick))
			balance.result = lg.result()
			balance._go(BalanceView.Step.RESULT)


## Hides the board and runs the balance check; the game resumes when it ends.
func start_balance_test() -> void:
	if balance == null:
		return
	paused = true
	visible = false
	RenderingServer.global_shader_parameter_set("dichoptic_enabled", true)
	balance.start()


func _on_balance_finished(r: Dictionary) -> void:
	visible = true
	RenderingServer.global_shader_parameter_set("dichoptic_enabled", dichoptic)
	weak_eye = Settings.weak_eye
	if r.get("double", false):
		if progress:
			progress.report_double()
	elif r.has("balance"):
		Settings.record_balance(r)
		fellow_stack_contrast = Settings.fellow_contrast
		if progress and r.reliable:
			progress.contrast_measured(Settings.fellow_contrast)
			progress.set_balance(Settings.balance)
	if _screen == "title":
		_show_title("balance")
	else:
		paused = false


## Hides the board and runs the eye check; the game resumes when it ends.
func start_eye_check() -> void:
	if eye_check == null:
		return
	paused = true
	visible = false
	RenderingServer.global_shader_parameter_set("dichoptic_enabled", true)
	eye_check.start()


func _on_eye_check_finished(_r: Dictionary) -> void:
	visible = true
	RenderingServer.global_shader_parameter_set("dichoptic_enabled", dichoptic)
	Settings.eye_check_date = Time.get_date_string_from_system()
	Settings.save_settings()
	if _play_after_eye:
		_play_after_eye = false
		_begin_game()
	elif _screen == "title":
		_show_title("eye")
	else:
		paused = false


## Hides the board and runs the sharpness ("acuity") or depth ("stereo") test, from the
## start screen; it returns there afterwards.
func start_vision(kind: String) -> void:
	if vision == null:
		return
	paused = true
	visible = false
	_menu.close()
	vision.start(kind)


func _on_vision_finished(_r: Dictionary) -> void:
	visible = true
	_show_title("acuity" if vision.kind == "acuity" else "stereo")


func _on_lines_cleared(_rows, n: int, _kind) -> void:
	_draw_stack()
	if progress and progress.add_lines(n, Settings.daily_goal, depth_on):
		_toast = "DAILY GOAL REACHED\n%d lines today\nstreak: %d day%s" % [
			progress.lines, progress.streak(), "" if progress.streak() == 1 else "s"]
		_toast_time = 4.0


const MODE_KEYS := ["marathon", "sprint", "ultra", "zen"]


func _on_game_over() -> void:
	_over_time = 0.0
	_new_best = false
	if progress:
		progress.game_over(rules.score)
		# Depth mode scores aren't comparable (the piece is harder to see, no hold).
		if not depth_on:
			_new_best = progress.record_game(MODE_KEYS[rules.mode], rules.score, rules.lines,
				rules.time, rules.completed)
	_end_depth_game()


## Starts a game with the mode and level chosen in the menu.
func new_game() -> void:
	_end_depth_game()
	rules.mode = Settings.mode
	rules.start_level = Settings.start_level
	_setup_depth()
	rules.start()
	_new_best = false
	paused = false
	_notice = ""
	if _menu:
		_menu.close()
	_draw_stack()
	_draw_previews()


const MODE_HINTS := [
	"Endless. The speed goes up every 10 lines, from the start level.",
	"Clear 40 lines as fast as you can.",
	"Score as much as you can in 2 minutes.",
	"No game over and no speed-up: topping out just clears the board.",
]
const BALANCE_HINT := "Measures how much your weak eye is behind and sets the good eye's contrast to match. About 3 minutes."
const EYE_HINT := "Headset fit, then lining up the cross (eye alignment). About a minute."
const FOVEATION_NAMES := ["Off", "Low", "Medium", "High"]
const DEPTH_HINT := "On: the falling piece hides in a field of dots and only stands out in 3D, with both eyes working together. Hold grip to peek whenever you lose it (grip doesn't hold pieces here). The 3D effect gets finer while you place pieces without peeking."
const PASSTHROUGH_HINT := "See your room through the cameras, with your good eye at your calibrated contrast (%d %%). Stay seated while it's on. B or menu comes back."


func _open_menu() -> void:
	var over := rules.state == GameRules.State.OVER
	var mode_name: String = GameRules.MODE_NAMES[rules.mode] + (" (depth)" if depth_on else "")
	_menu.open("GAME OVER" if over else "PAUSED", [
		{"id": "resume", "label": "Back" if over else "Resume", "hint": "Back to the game."},
		{"id": "restart", "label": "Play again" if over else "Restart",
			"hint": "A new %s game from the start." % mode_name},
		{"id": "move", "label": "Move the board in front of me",
			"hint": "Puts the board straight ahead of where you are looking. (Or hold grip on the bar under it.)"},
		{"header": "EYES"},
		{"id": "balance", "label": "Balance check", "hint": BALANCE_HINT},
		{"id": "eye", "label": "Eye check", "hint": EYE_HINT},
		{"header": ""},
		{"id": "title", "label": "Main menu", "hint": "Change the mode, look at your history, or quit." +
			("" if over else " This game ends.")},
	], {"subtitle": "%s  ·  %d points  ·  %d lines" % [mode_name, rules.score, rules.lines],
		"cursor": "restart" if over else "resume"})


## The start screen: mode and options, the calibration state, the eye checks, history.
func _show_title(cursor := "") -> void:
	_screen = "title"
	paused = true
	_notice = ""
	_game.visible = false
	_history.close()
	var levels := []
	for i in range(1, 16):
		levels.append(i)
	var goals := [50, 100, 150, 200, 300]
	var status := []
	var balance_tag := ""
	if not Settings.has_balance():
		status.append({"warn": true, "text": "No balance check yet: the good eye's contrast is a guess."})
		status.append({"warn": true, "text": "Do the balance check first (about 3 minutes)."})
		balance_tag = "needed"
		if cursor == "":
			cursor = "balance"
	else:
		var when := HistoryView.short_date(Settings.balance_date)
		if _retest_due():
			status.append({"warn": true, "text": "Balance check due: the last one was on %s." % when})
			balance_tag = "due"
		else:
			status.append({"text": "Balance %d %% on %s  ·  good eye contrast %d %%" % [
				roundi(Settings.balance * 100), when, roundi(Settings.fellow_contrast * 100)]})
	if progress:
		var s := "Today  %d / %d min  ·  %d / %d lines" % [floori(progress.minutes()),
			roundi(Progress.CAP_MINUTES), progress.lines, Settings.daily_goal]
		if progress.streak() > 0:
			s += "  ·  streak %d" % progress.streak()
		status.append({"text": s})
	var eye_today := Settings.eye_check_date == Time.get_date_string_from_system()
	var items := [
		{"id": "play", "label": "Play", "hint": "Start a %s game%s.%s" % [GameRules.MODE_NAMES[Settings.mode],
			" in depth mode" if Settings.depth_mode else "",
			"" if eye_today else " The eye check comes first, once a day (B skips it)."]},
		{"id": "mode", "label": "Mode", "choices": GameRules.MODE_NAMES, "index": Settings.mode, "hints": MODE_HINTS},
		{"id": "depth", "label": "Depth mode", "choices": ["Off", "On"], "index": 1 if Settings.depth_mode else 0,
			"hint": DEPTH_HINT},
		{"id": "level", "label": "Start level", "choices": levels, "index": Settings.start_level - 1,
			"hint": "The speed a Marathon or Zen game starts at."},
		{"id": "goal", "label": "Daily goal", "choices": goals.map(func(g): return "%d lines" % g),
			"index": maxi(0, goals.find(Settings.daily_goal)),
			"hint": "Lines to clear each day. Reaching it keeps your streak going."},
		{"header": "EYES"},
		{"id": "balance", "label": "Balance check", "tag": balance_tag, "tag_warn": true, "hint": BALANCE_HINT},
		{"id": "eye", "label": "Eye check", "tag": "done today" if eye_today else "", "hint": EYE_HINT},
		{"id": "acuity", "label": "Sharpness test", "tag": _due_tag(VisionTestView.ACUITY_LOG, RETEST_VISION_DAYS),
			"tag_warn": true, "hint": "How small a letter each eye can read, one eye at a time. About 4 minutes. Every two weeks is enough to see progress."},
		{"id": "stereo", "label": "Depth test", "tag": _due_tag(VisionTestView.STEREO_LOG, RETEST_VISION_DAYS),
			"tag_warn": true, "hint": "How fine a depth difference your two eyes can see together (3D vision). About 2 minutes. Every two weeks."},
	]
	# Only where the headset lets the game show the room (the Frame's own runtime, not
	# SteamVR streaming from the PC). FB_PT_ROW=1 shows it on the desktop, for screenshots.
	if Passthrough.supported() or OS.get_environment("FB_PT_ROW") == "1":
		items.append({"id": "passthrough", "label": "Calibrated passthrough",
			"hint": PASSTHROUGH_HINT % roundi(Settings.fellow_contrast * 100)})
	items.append_array([
		{"header": "HEADSET"},
		{"id": "foveation", "label": "Foveated rendering", "choices": FOVEATION_NAMES,
			"index": clampi(Settings.foveation, 0, 3),
			"hint": "Draws the edges of your view in less detail to save power. Off is sharpest; if the picture warps or swims when you turn your head, keep it off."},
		{"id": "corrected", "label": "Wearing my correction", "choices": ["No", "Yes"], "index": 1 if Settings.corrected else 0,
			"hint": "Glasses, contacts or headset lens inserts for your prescription. Saved with every day and test, so results with and without correction aren't mixed up."},
		{"header": "PROGRESS"},
		{"id": "history", "label": "History and records",
			"hint": "Your days of play, balance checks, eye checks and personal bests."},
		{"id": "quit", "label": "Quit", "hint": "Close Frame Blocks. Today's play is saved."},
	])
	_menu.open("FRAME BLOCKS", items, {"subtitle": "A block puzzle with a different view for each eye", "status": status,
		"cursor": cursor if cursor != "" else "play", "closable": false, "logo": true})


## Leaves the start screen and starts a game with the chosen mode and level.
func _begin_game() -> void:
	_screen = "game"
	_game.visible = true
	new_game()


## Calibrated passthrough: the room with the good eye at the calibrated contrast. The board
## and menu are hidden; B or the menu button comes back to the start screen. Left / right
## change the contrast for this time only (Settings is not changed).
func _start_passthrough() -> void:
	_menu.close()
	_pt_contrast = Settings.fellow_contrast
	if not _passthrough.start(_pt_contrast, Settings.weak_eye):
		_show_title("passthrough")
		return
	_screen = "passthrough"
	_pt_prev = {"left": true, "right": true, "up": true, "down": true}   # no repeat of a held stick
	_show_pt_note()


func _stop_passthrough() -> void:
	_passthrough.stop()
	if _pt_note:
		_pt_note.visible = false
	_show_title("passthrough")


func _passthrough_input(delta: float, input: GameInput) -> void:
	if input.rotate_ccw:
		_stop_passthrough()
		return
	var step := 0
	var shade := 0
	var held_now := {"left": input.left, "right": input.right, "up": input.hard_drop_held, "down": input.soft_drop}
	for key in held_now:
		var held: bool = held_now[key]
		if held and not _pt_prev.get(key, false):
			match key:
				"left": step -= 1
				"right": step += 1
				"up": shade += 1
				"down": shade -= 1
		_pt_prev[key] = held
	if step != 0:
		# 1 % steps in the range that matters (calibrated values are low), 5 % above it
		var size := 0.01 if _pt_contrast + step * 0.01 <= 0.25 else 0.05
		_pt_contrast = clampf(snappedf(_pt_contrast + step * size, 0.01), 0.0, 1.0)
		_passthrough.set_contrast(_pt_contrast)
	if shade != 0:
		_passthrough.set_veil(snappedf(_passthrough.veil_brightness + shade * 0.05, 0.01))
	if input.rotate_cw:
		_passthrough.set_dither(not _passthrough.dither)
	if step != 0 or shade != 0 or input.rotate_cw:
		print("Passthrough: fellow contrast %.2f, fade grey %.2f, pattern %s (not saved)" % [
			_pt_contrast, _passthrough.veil_brightness, "on" if _passthrough.dither else "off"])
		_show_pt_note()
	_pt_note_time += delta
	if _pt_note and _pt_note.visible:
		_pt_note.modulate.a = clampf(PT_NOTE_SECONDS + 1.0 - _pt_note_time, 0.0, 1.0)
		_pt_note.outline_modulate.a = _pt_note.modulate.a
		if _pt_note_time > PT_NOTE_SECONDS + 1.0:
			_pt_note.visible = false


## The reminder of how to leave, a little below the middle of the view; shown again on a
## contrast change.
func _show_pt_note() -> void:
	if _pt_note == null:
		var parent: Node = camera if camera else self
		_pt_note = UI.text(parent, "", 30, UI.TEXT, Vector3(0, -0.11, -0.6),
			HORIZONTAL_ALIGNMENT_CENTER)
		_pt_note.outline_size = 10
		_pt_note.outline_modulate = Color(0, 0, 0, 1)
		_pt_note.no_depth_test = true
		_pt_note.render_priority = 10
	var changed := not is_equal_approx(_pt_contrast, Settings.fellow_contrast)
	_pt_note.text = "Good eye contrast %d %%%s    grey %d %%    pattern %s\nleft / right: contrast    up / down: grey    A: pattern on / off    B or menu: back\nStay seated" % [
		roundi(_pt_contrast * 100), "  (calibrated %d %%, not saved)" % roundi(Settings.fellow_contrast * 100) if changed else "",
		roundi(_passthrough.veil_brightness * 100), "on" if _passthrough.dither else "off"]
	_pt_note.visible = true
	_pt_note.modulate.a = 1.0
	_pt_note.outline_modulate.a = 1.0
	_pt_note_time = 0.0


func _menu_action(action: String) -> void:
	match action:
		"resume", "close":
			_toggle_pause()
		"restart":
			new_game()
		"move":
			place_in_front()
		"balance":
			_menu.close()
			start_balance_test()
		"eye":
			_menu.close()
			start_eye_check()
		"acuity", "stereo":
			start_vision(action)
		"title":
			if progress and rules.state != GameRules.State.OVER:
				progress.save()
			_end_depth_game()
			_show_title()
		"play":
			_menu.close()
			if eye_check and Settings.eye_check_date != Time.get_date_string_from_system():
				_play_after_eye = true
				start_eye_check()
			else:
				_begin_game()
		"passthrough":
			_start_passthrough()
		"history":
			_menu.close()
			_screen = "history"
			_history.open(progress)
		"quit":
			if progress:
				progress.save()
			_end_depth_game()
			get_tree().quit()
		"changed:depth":
			Settings.depth_mode = _menu.choice("depth") == "On"
			Settings.save_settings()
		"changed:mode":
			Settings.mode = GameRules.MODE_NAMES.find(_menu.choice("mode"))
			Settings.save_settings()
		"changed:level":
			Settings.start_level = _menu.choice("level")
			Settings.save_settings()
		"changed:goal":
			Settings.daily_goal = str(_menu.choice("goal")).to_int()
			Settings.save_settings()
		"changed:corrected":
			Settings.corrected = _menu.choice("corrected") == "Yes"
			Settings.save_settings()
		"changed:foveation":
			Settings.foveation = FOVEATION_NAMES.find(_menu.choice("foveation"))
			Settings.save_settings()    # xr_start.gd applies it at once (Settings.changed)


## Counts play time; pauses for a break reminder or the daily notice.
func _count_play(delta: float) -> void:
	if progress == null:
		return
	if rules.piece >= 0 and camera:
		var origin := camera.get_parent() as Node3D
		var a := Gaze.angle_to(origin, to_global(_cells_mid(rules.piece_cells())))
		var b := Gaze.angle_to(origin, to_global(_cells_mid(rules.piece_cells(rules.ghost_pos()))))
		var angle := a if b < 0.0 else minf(a, b)
		progress.add_gaze(delta, angle, _gaze_in_well(origin, angle))
	progress.note_corrected(Settings.corrected)
	if depth_on and depth:
		depth.seconds += delta
	match progress.add_play(delta, depth_on):
		"break":
			paused = true
			_notice = "BREAK TIME\n\n%d minutes played. Look at something far\naway for a minute, then carry on.\n\nmenu: resume" % roundi(Progress.BREAK_MINUTES)
		"cap":
			paused = true
			_notice = "60 MINUTES TODAY\n\nThat is the daily amount used in the studies;\nmore is not known to help.\n\nmenu: keep playing anyway"
	_save_timer += delta
	if _save_timer > 30.0:
		_save_timer = 0.0
		progress.save()


func _cells_mid(cells: Array) -> Vector3:
	var mid := Vector3.ZERO
	for c in cells:
		mid += _cell_pos(c.x, c.y)
	return mid / maxf(cells.size(), 1)


## Whether the gaze ray meets the well's front plane inside the well (plus one cell).
func _gaze_in_well(origin: Node3D, sim_angle: float) -> bool:
	if OS.has_environment("FB_GAZE_SIM"):
		return sim_angle <= Progress.PIECE_TOL
	var r := Gaze.ray(origin)
	if r.is_empty():
		return false
	var from := to_local(r.from)
	var dir := to_local(r.from + r.dir) - from
	if absf(dir.z) < 1e-4:
		return false
	var t := -from.z / dir.z
	if t <= 0.0:
		return false
	var hit := from + dir * t
	var w := GameRules.COLS * CELL / 2.0 + CELL
	return absf(hit.x) <= w and hit.y >= -CELL and hit.y <= GameRules.VISIBLE_ROWS * CELL + CELL


func _exit_tree() -> void:
	if progress:
		progress.save()
	_end_depth_game()


var _demo := false
var _demo_timer := 0.0
var _demo_rng := RandomNumberGenerator.new()
var _shot := ""
var _shot_after := 4.0
var _time := 0.0
var _gaze_seen := false   # "eye gaze: tracking" printed once, for the logs


## FB_DEPTH_VIEW=pair with FB_SHOT: saves the right eye's and the left eye's dots side by
## side (cross your eyes to fuse them and the piece stands out), then quits.
func _shot_pair() -> void:
	var path := _shot
	set_process(false)
	# FB_DEPTH_ARCSEC pins the disparity for the picture (the demo never peeks, so its own
	# staircase runs down to the finest depth).
	if depth and OS.has_environment("FB_DEPTH_ARCSEC"):
		depth = DepthLogic.new(OS.get_environment("FB_DEPTH_ARCSEC").to_float())
	# Crop to the well, so the two halves sit close enough to fuse.
	var cam := get_viewport().get_camera_3d()
	var h := GameRules.VISIBLE_ROWS * CELL
	var a0 := cam.unproject_position(to_global(Vector3(-0.2, h + 0.02, 0)))
	var a1 := cam.unproject_position(to_global(Vector3(0.2, -0.02, 0)))
	var rect := Rect2i(Vector2i(a0), Vector2i(a1 - a0))
	var halves := []
	for view in [1, 0]:
		_depth_view = view
		_draw_depth(rules.piece >= 0 and rules.state == GameRules.State.PLAYING)
		await RenderingServer.frame_post_draw
		await RenderingServer.frame_post_draw
		halves.append(get_viewport().get_texture().get_image().get_region(rect))
	var a: Image = halves[0]
	var out := Image.create(a.get_width() * 2, a.get_height(), false, a.get_format())
	out.blit_rect(halves[0], Rect2i(Vector2i.ZERO, a.get_size()), Vector2i.ZERO)
	out.blit_rect(halves[1], Rect2i(Vector2i.ZERO, a.get_size()), Vector2i(a.get_width(), 0))
	out.save_png(path)
	print("screenshot: ", path)
	get_tree().quit()


func _demo_input(delta: float) -> GameInput:
	var g := GameInput.new()
	_demo_timer += delta
	if _demo_timer > 0.12:
		_demo_timer = 0.0
		match _demo_rng.randi_range(0, 5):
			0, 1:
				g.left = true
			2, 3:
				g.right = true
			4:
				g.rotate_cw = true
			5:
				g.hard_drop = true
	return g


func _process(delta: float) -> void:
	_time += delta
	if _shot != "" and _time >= _shot_after and OS.get_environment("FB_DEPTH_VIEW") == "pair":
		_shot_pair()
		_shot = ""
		return
	if _shot != "" and _time >= _shot_after:
		get_viewport().get_texture().get_image().save_png(_shot)
		print("screenshot: ", _shot)
		_shot = ""
		get_tree().quit()
	if not _gaze_seen and camera and not Gaze.ray(camera.get_parent()).is_empty():
		_gaze_seen = true
		print("eye gaze: tracking")
	var input := controls.read() if controls else GameInput.new()
	if balance and balance.active():
		balance.handle(delta, input)
		return
	if vision and vision.active():
		vision.handle(delta, input)
		return
	if eye_check and eye_check.active():
		eye_check.handle(delta, input)
		return
	if _screen == "passthrough":
		_passthrough_input(delta, input)
		return
	_update_grab()
	if _demo:
		input = _demo_input(delta)
	_toast_time = maxf(0.0, _toast_time - delta)
	if _screen == "history":
		if _history.handle(input) == "close":
			_show_title("history")
		return
	if _screen == "title":
		_menu_action(_menu.handle(input))
		return
	if paused:
		if _notice == "" and _menu.visible:
			_menu_action(_menu.handle(input))
	elif rules.state == GameRules.State.OVER:
		_over_time += delta
		if _over_time > 1.0 and (input.rotate_cw or input.hard_drop):
			new_game()
	else:
		var was_clearing := rules.state == GameRules.State.CLEARING
		if depth_on:
			_peek = input.hold_held
			_peeked = _peeked or (_peek and rules.piece >= 0)
			input.hold = false    # grip peeks in depth mode
		_count_play(delta)
		rules.step(delta, input)
		if was_clearing and rules.state != GameRules.State.CLEARING:
			_draw_stack()
	_draw_piece()
	_draw_hud()


## Desktop testing keys: F1 per-eye contrast on / off, F2 swap the weak eye (on the
## desktop you see the left eye: F2 shows what the other eye gets), F3 / F4 fellow-eye
## stack contrast down / up.
func _unhandled_input(event: InputEvent) -> void:
	var k := event as InputEventKey
	if k == null or not k.pressed or k.echo:
		return
	match k.physical_keycode:
		KEY_F1:
			dichoptic = not dichoptic
		KEY_F2:
			weak_eye = 1 - weak_eye
		KEY_F3:
			fellow_stack_contrast = maxf(0.0, fellow_stack_contrast - 0.05)
		KEY_F4:
			fellow_stack_contrast = minf(1.0, fellow_stack_contrast + 0.05)
		KEY_F5:
			start_balance_test()


func _place_soon() -> void:
	# A moment after focus / recentring, so the head pose is current.
	await get_tree().create_timer(0.3).timeout
	place_in_front()


func _retest_due() -> bool:
	if not Settings.has_balance() or Settings.balance_date == "":
		return true
	var last := Time.get_unix_time_from_datetime_string(Settings.balance_date)
	var now := Time.get_unix_time_from_datetime_string(Time.get_datetime_string_from_system())
	return now - last >= RETEST_DAYS * 86400


## "due" when the newest row of the log at `path` is `days` old or more, "not done yet"
## when there is none, else "".
func _due_tag(path: String, days: int) -> String:
	var rows := HistoryView.read_csv(path)
	if rows.is_empty():
		return "not done yet"
	var last := Time.get_unix_time_from_datetime_string(rows.back().date)
	var now := Time.get_unix_time_from_datetime_string(Time.get_datetime_string_from_system())
	return "due" if now - last >= days * 86400 else ""


## Puts the well in front of the head: `distance` ahead along where the head faces
## (level, ignoring pitch), its middle `below_eye` under eye level, turned to face you.
func place_in_front() -> void:
	if camera == null:
		return
	var head := camera.global_transform
	var fwd := -head.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		return  # looking straight up or down: keep the old place
	fwd = fwd.normalized()
	var mid_height := GameRules.VISIBLE_ROWS * CELL / 2.0
	var p := head.origin + fwd * distance
	p.y = head.origin.y - below_eye - mid_height
	# looking_at points -Z along fwd, so the well's front (+Z) faces the head.
	global_transform = Transform3D(Basis.looking_at(fwd, Vector3.UP), p)


## The menu button: opens the menu (also after a game over), or closes it.
func _toggle_pause() -> void:
	if vision and vision.active():
		vision.cancel()    # the menu button stops a sharpness / depth test
		return
	if (balance and balance.active()) or (eye_check and eye_check.active()):
		return
	if _screen == "history":
		_show_title("history")
		return
	if _screen == "passthrough":
		_stop_passthrough()
		return
	if _screen != "game":
		return
	paused = not paused
	if not paused:
		_notice = ""
		_menu.close()
	else:
		if _notice == "":
			_open_menu()
		if progress:
			progress.save()


# --- materials and meshes -------------------------------------------------------------

func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("pivot", BACKGROUND)
	return m


func _apply_contrast() -> void:
	if _mat_stack == null:
		return
	_mat_stack.set_shader_parameter("fellow_contrast", fellow_stack_contrast)
	_mat_stack.set_shader_parameter("weak_alpha", 1.0 if stack_to_weak_eye else 0.0)
	# The ghost shows the falling piece's shape, so it goes to the weak eye only (dimmer
	# than the piece): otherwise the good eye could read the shape from it.
	_mat_ghost.set_shader_parameter("weak_contrast", 0.35)
	_mat_ghost.set_shader_parameter("fellow_alpha", 0.0)


func _multimesh(count: int, size: float, mat: ShaderMaterial) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size * 0.92
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = count
	mm.visible_instance_count = 0
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = mat
	_game.add_child(mmi)
	return mmi


func _set_cells(mmi: MultiMeshInstance3D, cells: Array, colors: Array) -> void:
	var mm := mmi.multimesh
	var n := mini(cells.size(), mm.instance_count)
	for i in n:
		mm.set_instance_transform(i, Transform3D(Basis(), cells[i]))
		mm.set_instance_color(i, colors[i])
	mm.visible_instance_count = n


func _cell_pos(x: float, y: float) -> Vector3:
	return Vector3((x - GameRules.COLS / 2.0 + 0.5) * CELL, (y + 0.5) * CELL, 0.0)


func _build_well() -> void:
	var w := GameRules.COLS * CELL
	var h := GameRules.VISIBLE_ROWS * CELL
	var t := CELL * 0.3
	for side in [-1, 1]:
		_box(Vector3(side * (w + t) / 2, h / 2, 0), Vector3(t, h + t, CELL), _mat_both, Color(0.6, 0.6, 0.7))
	_box(Vector3(0, -t / 2, 0), Vector3(w + 2 * t, t, CELL), _mat_both, Color(0.6, 0.6, 0.7))
	# Back panel in the background colour, a little behind the blocks.
	_box(Vector3(0, h / 2, -CELL * 0.6), Vector3(w, h, CELL * 0.1), _mat_both, BACKGROUND * 1.6)
	# Handle under the well: squeeze grip near it to move the well (both eyes see it).
	_handle_mat = _mat_both.duplicate() as ShaderMaterial
	_handle_mat.set_shader_parameter("albedo", HANDLE_COLOR)
	var bar := CapsuleMesh.new()
	bar.radius = 0.014
	bar.height = w * 0.8
	_handle = MeshInstance3D.new()
	_handle.mesh = bar
	_handle.material_override = _handle_mat
	_handle.rotation_degrees = Vector3(0, 0, 90)
	_handle.position = Vector3(0, -0.05, CELL)
	_game.add_child(_handle)


const HANDLE_COLOR := Color(0.45, 0.45, 0.55)
const HANDLE_LIT := Color(0.95, 0.85, 0.4)
var _handle: MeshInstance3D
var _handle_mat: ShaderMaterial
var _grab_hand: XRController3D
var _grab_offset := Vector3.ZERO
var _grip_was := {}


## Grabbing the handle: squeeze grip within `grab_reach` of it, then the well follows the
## hand (staying upright and turned towards your head) until grip is released.
func _update_grab() -> void:
	if controls == null or _handle == null:
		return
	var lit := false
	for hand in [controls.left_hand, controls.right_hand]:
		if hand == null or not hand.get_is_active():
			continue
		var gripping: bool = hand.get_float("grip") > 0.7
		var near: bool = hand.global_position.distance_to(_handle.global_position) < grab_reach
		var was: bool = _grip_was.get(hand, false)
		if _grab_hand == null and gripping and not was and near:
			_grab_hand = hand
			_grab_offset = global_position - hand.global_position
		elif _grab_hand == hand and not gripping:
			_grab_hand = null
		_grip_was[hand] = gripping
		controls.grip_blocked[hand.name] = near or _grab_hand == hand
		lit = lit or near or _grab_hand == hand
	_handle_mat.set_shader_parameter("albedo", HANDLE_LIT if lit else HANDLE_COLOR)
	if _grab_hand and camera:
		var p := _grab_hand.global_position + _grab_offset
		var fwd := p - camera.global_position
		fwd.y = 0.0
		if fwd.length() > 0.1:
			global_transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), p)


func _box(pos: Vector3, size: Vector3, mat: ShaderMaterial, color: Color) -> void:
	var m := mat.duplicate() as ShaderMaterial
	m.set_shader_parameter("albedo", color)
	var mi := MeshInstance3D.new()
	var box := BoxMesh.new()
	box.size = size
	mi.mesh = box
	mi.material_override = m
	mi.position = pos
	_game.add_child(mi)


func _build_hud() -> void:
	var w := GameRules.COLS * CELL
	var h := GameRules.VISIBLE_ROWS * CELL
	_hud = _label(Vector3(-w / 2 - 0.17, h * 0.55, 0), HORIZONTAL_ALIGNMENT_LEFT)
	_label(Vector3(-w / 2 - 0.09, h - 0.01, 0), HORIZONTAL_ALIGNMENT_CENTER).text = "HOLD"
	_label(Vector3(w / 2 + 0.09, h - 0.01, 0), HORIZONTAL_ALIGNMENT_CENTER).text = "NEXT"
	_banner = _label(Vector3(0, h * 0.6, CELL), HORIZONTAL_ALIGNMENT_CENTER)
	_banner.font_size = 48
	# Menus and the history screen are not part of _game: they stay when it is hidden.
	_menu = GameMenu.new()
	_menu.position = Vector3(0, h * 0.58, CELL * 2)
	add_child(_menu)
	_history = HistoryView.new()
	_history.position = Vector3(0, h * 0.5, CELL * 2)
	add_child(_history)


func _label(pos: Vector3, align: HorizontalAlignment) -> Label3D:
	var l := Label3D.new()
	l.position = pos
	l.pixel_size = 0.0006
	l.font_size = 32
	l.outline_size = 8
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_game.add_child(l)
	return l


# --- drawing --------------------------------------------------------------------------

func _draw_stack() -> void:
	var cells := []
	var colors := []
	var flash := {}
	for y in rules.clearing_rows:
		flash[y] = true
	for y in GameRules.VISIBLE_ROWS + 2:
		for x in GameRules.COLS:
			var v := rules.cell(x, y)
			if v != 0:
				cells.append(_cell_pos(x, y))
				colors.append(Color.WHITE if flash.has(y) else PieceData.COLORS[v - 1])
	_set_cells(_stack, cells, colors)
	if depth_on and _depth_img:
		for y in GameRules.VISIBLE_ROWS:
			for x in GameRules.COLS:
				_depth_img.set_pixel(x, y, Color(1, 0, 0) if rules.cell(x, y) != 0 else Color(0, 0, 0))
		_depth_tex.update(_depth_img)


func _draw_piece() -> void:
	var playing := rules.piece >= 0 and rules.state == GameRules.State.PLAYING
	if depth_on:
		_draw_depth(playing)
	if not playing:
		_piece.multimesh.visible_instance_count = 0
		_ghost.multimesh.visible_instance_count = 0
		return
	if depth_on and not _peek:
		_piece.multimesh.visible_instance_count = 0   # only the dots show it
		_ghost.multimesh.visible_instance_count = 0
		return
	var color: Color = PieceData.COLORS[rules.piece]
	var cells := []
	var colors := []
	for c in rules.piece_cells():
		cells.append(_cell_pos(c.x, c.y))
		colors.append(color)
	_set_cells(_piece, cells, colors)
	if show_ghost and not depth_on:
		var ghost := []
		for c in rules.piece_cells(rules.ghost_pos()):
			ghost.append(_cell_pos(c.x, c.y))
		_set_cells(_ghost, ghost, colors)
	else:
		_ghost.multimesh.visible_instance_count = 0


func _draw_previews() -> void:
	var w := GameRules.COLS * CELL
	var h := GameRules.VISIBLE_ROWS * CELL
	var s := CELL * PREVIEW
	var cells := []
	var colors := []
	for i in rules.queue.size():
		var t: int = rules.queue[i]
		var origin := Vector3(w / 2 + 0.09, h - 0.07 - i * 3.0 * s, 0)
		_preview_cells(t, origin, s, cells, colors)
	_set_cells(_next, cells, colors)
	cells = []
	colors = []
	if rules.hold_piece >= 0:
		var c: Color = PieceData.COLORS[rules.hold_piece]
		_preview_cells(rules.hold_piece, Vector3(-w / 2 - 0.09, h - 0.07, 0), s, cells, colors)
		if rules.hold_used:
			for i in colors.size():
				colors[i] = c.darkened(0.6)
	_set_cells(_hold, cells, colors)


## Cells of piece `t` centred on `origin` (spawn orientation).
func _preview_cells(t: int, origin: Vector3, s: float, cells: Array, colors: Array) -> void:
	var shape := PieceData.cells(t, 0)
	var lo := Vector2(99, 99)
	var hi := Vector2(-99, -99)
	for c in shape:
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
		hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
	var mid := (lo + hi) / 2.0
	for c in shape:
		cells.append(origin + Vector3((c.x - mid.x) * s, (c.y - mid.y) * s, 0))
		colors.append(PieceData.COLORS[t])


static func _clock(t: float) -> String:
	return "%d:%04.1f" % [floori(t / 60.0), fmod(t, 60.0)]


func _draw_hud() -> void:
	var text := "%s\n\nSCORE\n%d\n" % [GameRules.MODE_NAMES[rules.mode].to_upper(), rules.score]
	match rules.mode:
		GameRules.Mode.SPRINT:
			text += "\nLINES\n%d / %d\n\nTIME\n%s\n" % [rules.lines, GameRules.SPRINT_LINES, _clock(rules.time)]
		GameRules.Mode.ULTRA:
			text += "\nLINES\n%d\n\nTIME LEFT\n%s\n" % [rules.lines, _clock(GameRules.ULTRA_TIME - rules.time)]
		_:
			text += "\nLEVEL\n%d\n\nLINES\n%d\n" % [rules.level, rules.lines]
	text += "\n%s" % rules.last_clear
	if depth_on and depth:
		text += "\n\nDEPTH\n%d arcsec\n%s" % [roundi(depth.arcsec()), "peeking" if _peek else "grip: peek"]
	if progress:
		text += "\n\nTODAY\n%d / %d min\n%d / %d lines" % [floori(progress.minutes()),
			roundi(Progress.CAP_MINUTES), progress.lines, Settings.daily_goal]
		if progress.streak() > 0:
			text += "\nstreak %d" % progress.streak()
		text += "\n\nGOOD EYE\n%d %%" % roundi(fellow_stack_contrast * 100)
		if progress.next_contrast > 0.0:
			text += "\ntomorrow %d %%" % roundi(progress.next_contrast * 100)
	_hud.text = text
	if paused and _notice != "":
		_banner.text = _notice
	elif paused:
		_banner.text = ""   # the menu is showing
	elif rules.state == GameRules.State.OVER:
		_banner.text = _over_text()
	elif _toast_time > 0.0:
		_banner.text = _toast
	else:
		_banner.text = ""


## The dot field (shaders/depth_dots.gdshader) on a quad just in front of the back panel,
## behind the blocks; shown only in depth mode.
func _build_depth() -> void:
	var w := GameRules.COLS * CELL
	var h := GameRules.VISIBLE_ROWS * CELL
	_depth_img = Image.create(GameRules.COLS, GameRules.VISIBLE_ROWS, false, Image.FORMAT_R8)
	_depth_tex = ImageTexture.create_from_image(_depth_img)
	_depth_mat = ShaderMaterial.new()
	_depth_mat.shader = DEPTH_SHADER
	_depth_mat.set_shader_parameter("stack", _depth_tex)
	_depth_mat.set_shader_parameter("grid", Vector2(GameRules.COLS, GameRules.VISIBLE_ROWS))
	_depth_mat.set_shader_parameter("cell_size", CELL)
	_depth_mat.set_shader_parameter("background", BACKGROUND * 1.6)
	var quad := QuadMesh.new()
	quad.size = Vector2(w, h)
	_depth_quad = MeshInstance3D.new()
	_depth_quad.mesh = quad
	_depth_quad.material_override = _depth_mat
	_depth_quad.position = Vector3(0, h / 2, -CELL * 0.5)
	_depth_quad.visible = false
	_game.add_child(_depth_quad)


## Turns depth mode on or off for the game about to start (Settings.depth_mode) and starts a
## new staircase where the last depth game left off.
func _setup_depth() -> void:
	depth_on = Settings.depth_mode
	_depth_quad.visible = depth_on
	_peek = false
	_peeked = false
	_depth_key = ""
	depth = DepthLogic.new(Settings.depth_arcsec) if depth_on else null
	_depth_logged = false


var _depth_logged := false


## A piece locked: one step of the depth staircase.
func _on_piece_locked() -> void:
	if depth_on and depth:
		depth.piece_done(_peeked)
	_peeked = _peek    # still holding grip: the next piece starts peeked


## Writes the depth game's row (depth_log.csv) and keeps where the next one starts. Once
## per game; only where the play log is kept (headset, or tests with FB_PROGRESS_FILE).
func _end_depth_game() -> void:
	if depth == null or _depth_logged or progress == null:
		return
	var line := depth.log_line(Time.get_datetime_string_from_system(), MODE_KEYS[rules.mode],
		fellow_stack_contrast, Settings.corrected_text())
	if line == "":
		return
	_depth_logged = true
	var path := progress.cfg_path.get_base_dir().path_join(DepthLogic.LOG_PATH.get_file())
	CsvLog.append(path, DepthLogic.HEADER, line)
	Settings.depth_arcsec = depth.next_start()
	Settings.save_settings()


## Depth mode: the piece's cells, the disparity and fresh dots whenever the piece moves.
func _draw_depth(playing: bool) -> void:
	var cells := PackedVector2Array()
	var key := "none"
	if playing:
		for c in rules.piece_cells():
			cells.append(Vector2(c.x, c.y))
		key = "%d %s %d" % [rules.piece, rules.pos, rules.rot]
	if key != _depth_key:
		_depth_key = key
		_depth_seed = (_depth_seed + 1) % 1000000
		_depth_mat.set_shader_parameter("seed", _depth_seed)
	while cells.size() < 4:
		cells.append(Vector2(-99, -99))
	_depth_mat.set_shader_parameter("cells", cells)
	_depth_mat.set_shader_parameter("cell_count", 4)
	var dist := distance
	if camera and dichoptic:
		dist = clampf(camera.global_position.distance_to(_depth_quad.global_position), 0.3, 3.0)
	var shift := DepthLogic.shift_metres(depth.arcsec(), dist) if depth else 0.0
	_depth_mat.set_shader_parameter("half_shift", shift / CELL / 2.0)
	_depth_mat.set_shader_parameter("fellow_contrast", fellow_stack_contrast)
	_depth_mat.set_shader_parameter("force_view", _depth_view)


func _over_text() -> String:
	var t := ""
	match rules.mode:
		GameRules.Mode.SPRINT:
			t = ("SPRINT DONE\n%s" % _clock(rules.time)) if rules.completed else "TOPPED OUT\n%d / %d lines" % [rules.lines, GameRules.SPRINT_LINES]
		GameRules.Mode.ULTRA:
			t = "TIME UP\n%d points" % rules.score if rules.completed else "TOPPED OUT\n%d points" % rules.score
		_:
			t = "GAME OVER\n%d points" % rules.score
	if depth_on and depth:
		t += "\n%d pieces, %d peeks" % [depth.pieces, depth.peeks]
		if depth.best > 0.0:
			t += "\nfinest depth: %d arcsec" % roundi(depth.best)
	elif _new_best:
		t += "\nNEW PERSONAL BEST!"
	elif progress and progress.records.has(MODE_KEYS[rules.mode]):
		var best: float = progress.records[MODE_KEYS[rules.mode]]
		t += "\nbest: %s" % (_clock(best) if rules.mode == GameRules.Mode.SPRINT else str(int(best)))
	return t + "\n\nA: play again   menu: options"
