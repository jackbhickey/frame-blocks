class_name VisionTestView
extends Node3D
## The sharpness (acuity) and depth (stereo) tests, fixed in the room 2 m ahead like the
## balance check (a child of the XRCamera3D). See scripts/vision/acuity_logic.gd and
## stereo_logic.gd for what they measure.
##   Sharpness: the weak eye, then the good eye; the other eye sees black (like a patch).
##     Push the stick the way the E's arms point; B: can't tell.
##   Depth: dots on a grey card for both eyes; push the stick towards the square that
##     floats in front; B: can't see one.
## The menu button stops a test (board_view.gd calls cancel()). Results go to
## acuity_log.csv / stereo_log.csv in the user folder, and back in finished().

signal finished(result: Dictionary)   # {} if skipped or stopped

const DISTANCE := 2.0
const SHADER := preload("res://shaders/vision.gdshader")
const ACUITY_LOG := "user://acuity_log.csv"
const STEREO_LOG := "user://stereo_log.csv"
const GAP_TIME := 0.35        # blank between trials, so one press can't answer two
const FIELD := 0.27           # depth test: half-width of the dot field (m at 2 m: about 15 degrees across)
const PATCH := 0.065          # half-width of the floating square
const PATCH_OFFSET := 0.13    # its centre's distance from the middle
const DOT := 0.0045           # dot diameter (about 8 arcminutes)
const SPACING := 0.0105       # mean distance between dots

enum Step {IDLE, INTRO, EYE_INTRO, TRIAL, GAP, RESULT}

var kind := "acuity"          # or "stereo"
var step := Step.IDLE
var ppd := 20.0               # pixels per degree of the display, measured in start()
var results := {}             # acuity: {"weak": {...}, "good": {...}}; stereo: {"stereo": {...}}

var _root: Node3D
var _card: MeshInstance3D
var _card_mat: ShaderMaterial
var _letter: MeshInstance3D
var _letter_mat: ShaderMaterial
var _cross: Node3D
var _dots := {}               # "left" / "right" -> MultiMeshInstance3D
var _text: Label3D
var _eyes: Array = []         # acuity: eyes still to test, "weak" / "good"
var _eye := ""
var _logic: RefCounted
var _timer := 0.0
var _prev := {}


func _ready() -> void:
	top_level = true
	_root = Node3D.new()
	_root.position = Vector3(0, 0, -DISTANCE)
	add_child(_root)
	_card_mat = _mat(0, Color(0.85, 0.85, 0.85))
	_card = _quad(_root, Vector2(0.9, 0.9), Vector3(0, 0, -0.01), _card_mat)
	_letter_mat = _mat(1, Color(0.02, 0.02, 0.02))
	_letter_mat.set_shader_parameter("background", Color(0.85, 0.85, 0.85))
	_letter = _quad(_root, Vector2.ONE, Vector3.ZERO, _letter_mat)
	_cross = Node3D.new()
	_root.add_child(_cross)
	var cm := _mat(0, Color(0.05, 0.05, 0.05))
	_quad(_cross, Vector2(0.03, 0.004), Vector3(0, 0, 0.002), cm)
	_quad(_cross, Vector2(0.004, 0.03), Vector3(0, 0, 0.002), cm)
	for e in ["left", "right"]:
		var m := _mat(2, Color.WHITE)
		m.set_shader_parameter("eye", 0 if e == "left" else 1)
		var q := QuadMesh.new()
		q.size = Vector2(DOT, DOT)
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = q
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.material_override = m
		mmi.position.z = 0.001
		_root.add_child(mmi)
		_dots[e] = mmi
	_text = Label3D.new()
	_text.font = UI.font()
	_text.font_size = 40
	_text.pixel_size = 0.0011
	_text.outline_size = 0
	_text.modulate = Color(0.92, 0.93, 0.96)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	_text.position = Vector3(0, 0.5, 0)
	_root.add_child(_text)
	visible = false


func active() -> bool:
	return step != Step.IDLE


## Opens the test: "acuity" or "stereo".
func start(p_kind: String) -> void:
	kind = p_kind
	results = {}
	ppd = measure_ppd(get_viewport())
	_place()
	visible = true
	_go(Step.INTRO)


## Screenshots: "trial" shows a mid-size letter or an easy dot pattern; "result" a
## simulated finished test.
func debug_show(what: String) -> void:
	if kind == "acuity":
		_eyes = ["weak", "good"]
		_go(Step.EYE_INTRO)
		_logic = AcuityLogic.new(ppd, 1)
	else:
		_logic = StereoLogic.new(ppd, 1)
	if what == "trial":
		_logic.stair.value = 1.3 if kind == "acuity" else 3.2
		_next_trial()
		return
	if kind == "acuity":
		results = {"weak": {"logmar": 0.62, "snellen6": "6/25", "snellen20": "20/83", "at_limit": false, "limit": 0.45},
			"good": {"logmar": 0.45, "snellen6": "6/17", "snellen20": "20/56", "at_limit": true, "limit": 0.45}}
	else:
		results = {"stereo": {"arcsec": 400.0, "none": false, "at_limit": false}}
	_go(Step.RESULT)


func cancel() -> void:
	if active():
		_close({})


## The display's pixels per degree across the middle of the view: the render target's
## width over the horizontal field of view (the headset in VR, else the window).
static func measure_ppd(vp: Viewport) -> float:
	var xr := XRServer.primary_interface
	if xr and xr.is_initialized():
		var size := xr.get_render_target_size()
		var proj := xr.get_projection_for_view(0, size.x / size.y, 0.1, 100.0)
		var fov := rad_to_deg(atan(1.0 / proj.x.x) * 2.0)
		return size.x / maxf(fov, 1.0)
	var cam := vp.get_camera_3d() if vp else null
	var fov_v := cam.fov if cam else 75.0
	var w := vp.get_visible_rect().size if vp else Vector2(1152, 648)
	var fov_h := rad_to_deg(2.0 * atan(tan(deg_to_rad(fov_v) / 2.0) * w.x / w.y))
	return w.x / fov_h


func _place() -> void:
	var cam := get_parent() as Node3D
	if cam == null:
		return
	var head := cam.global_transform
	var fwd := -head.basis.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		fwd = Vector3.FORWARD
	global_transform = Transform3D(Basis.looking_at(fwd.normalized(), Vector3.UP), head.origin)


func handle(delta: float, input: GameInput) -> void:
	var a := _edge("a", input.rotate_cw)
	var b := _edge("b", input.rotate_ccw)
	var dir := -1
	if _edge("right", input.right):
		dir = AcuityLogic.Dir.RIGHT
	elif _edge("up", input.hard_drop_held):
		dir = AcuityLogic.Dir.UP
	elif _edge("left", input.left):
		dir = AcuityLogic.Dir.LEFT
	elif _edge("down", input.soft_drop):
		dir = AcuityLogic.Dir.DOWN
	match step:
		Step.INTRO:
			if a:
				if kind == "acuity":
					_eyes = ["weak", "good"]
					_go(Step.EYE_INTRO)
				else:
					_logic = StereoLogic.new(ppd)
					_next_trial()
			elif b:
				_close({})
		Step.EYE_INTRO:
			if a:
				_logic = AcuityLogic.new(ppd)
				_next_trial()
		Step.TRIAL:
			if dir >= 0 or b:
				_logic.answer(dir)       # B = -1: can't tell, counted as a miss
				_timer = GAP_TIME
				_go(Step.GAP)
		Step.GAP:
			_timer -= delta
			if _timer <= 0.0:
				if _logic.finished():
					_finish_part()
				else:
					_next_trial()
		Step.RESULT:
			if a or b:
				_close(results)


func _edge(key: String, held: bool) -> bool:
	var was: bool = _prev.get(key, true)
	_prev[key] = held
	return held and not was


func _next_trial() -> void:
	var t: Dictionary = _logic.next_trial()
	if kind == "acuity":
		var stroke := DISTANCE * tan(deg_to_rad(t.stroke_deg))
		(_letter.mesh as QuadMesh).size = Vector2.ONE * stroke * 5.0
		_letter_mat.set_shader_parameter("dir", t.dir)
	else:
		_fill_dots(t)
	_go(Step.TRIAL)


func _fill_dots(t: Dictionary) -> void:
	var offs: Vector2 = [Vector2(1, 0), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)][t.dir]
	var shift := DISTANCE * tan(deg_to_rad(t.arcsec / 3600.0))
	var d := StereoLogic.dots(t.seed, FIELD, offs * PATCH_OFFSET, PATCH, shift, SPACING)
	for e in ["left", "right"]:
		var pts: PackedVector3Array = d[e]
		var mm: MultiMesh = _dots[e].multimesh
		mm.instance_count = pts.size()
		for i in pts.size():
			mm.set_instance_transform(i, Transform3D(Basis(), Vector3(pts[i].x, pts[i].y, 0)))
			mm.set_instance_color(i, Color(0.95, 0.95, 0.95) if pts[i].z > 0.5 else Color(0.03, 0.03, 0.03))


func _finish_part() -> void:
	var r: Dictionary = _logic.result()
	if kind == "acuity":
		results[_eye] = r
		_log_acuity(_eye, r)
		if not _eyes.is_empty():
			_go(Step.EYE_INTRO)
			return
	else:
		results["stereo"] = r
		_log_stereo(r)
	_go(Step.RESULT)


func _go(s: Step) -> void:
	step = s
	var weak := Settings.weak_eye
	var tested := -1
	if kind == "acuity" and s == Step.EYE_INTRO:
		_eye = _eyes.pop_front()
	if kind == "acuity" and _eye != "":
		tested = weak if _eye == "weak" else 1 - weak
	var trial := s == Step.TRIAL or s == Step.GAP
	_card.visible = s != Step.RESULT and s != Step.INTRO
	_card_mat.set_shader_parameter("eye", tested if kind == "acuity" else -1)
	_card_mat.set_shader_parameter("color", Color(0.85, 0.85, 0.85) if kind == "acuity" else Color(0.45, 0.45, 0.45))
	_letter.visible = kind == "acuity" and s == Step.TRIAL
	_letter_mat.set_shader_parameter("eye", tested)
	_cross.visible = kind == "stereo" and trial
	for e in _dots:
		_dots[e].visible = kind == "stereo" and s == Step.TRIAL
	var side := ["LEFT", "RIGHT"]
	match s:
		Step.INTRO:
			_text.position.y = 0.0
			_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			if kind == "acuity":
				_text.text = "SHARPNESS TEST\n\nOne eye at a time sees a letter E; the other sees black.\nPush the stick the way the E's arms point.\nIt gets smaller until it's hard to see: guessing is fine.\nB: can't tell.   About 2 minutes per eye.\n\nA: start     B: back"
			else:
				_text.text = "DEPTH TEST\n\nBoth eyes see a field of dots. One square of dots\nfloats in front of the rest (above, below, left or right\nof the cross). Push the stick towards it.\nIt gets flatter until it's hard to see: guessing is fine.\nB: can't see one.   About 2 minutes.\n\nA: start     B: back"
		Step.EYE_INTRO:
			_text.position.y = 0.0
			_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_text.text = "%s EYE (%s)\n\nThe other eye sees black.\nKeep both eyes open.\n\nA: start" % [side[tested],
				"your weak eye" if _eye == "weak" else "your good eye, for comparison"]
		Step.TRIAL, Step.GAP:
			_text.position.y = 0.5
			_text.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
			_text.text = ("Which way do the arms point?   B: can't tell" if kind == "acuity"
				else "Which square floats?   B: can't see one")
		Step.RESULT:
			_text.position.y = 0.0
			_text.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			_text.text = _result_text() + "\n\nA: done"
	# Label3D drops empty lines with this font: a space keeps the gaps between paragraphs.
	_text.text = _text.text.replace("\n\n", "\n \n")


func _result_text() -> String:
	if kind == "acuity":
		var t := "SHARPNESS\n"
		for e in ["weak", "good"]:
			if not results.has(e):
				continue
			var r: Dictionary = results[e]
			t += "\n%s eye: %s  (%s, logMAR %.2f)%s" % ["Weak" if e == "weak" else "Good", r.snellen6,
				r.snellen20, r.logmar, "  - at the headset's limit" if r.at_limit else ""]
		t += "\n\nThe headset can't show letters smaller than about %s,\nso a good eye usually scores there. Measured without glasses." % \
			AcuityLogic.snellen(results.values()[0].limit, 6)
		return t
	var s: Dictionary = results.stereo
	if s.none:
		return "DEPTH\n\nNo floating square seen, even at the largest depth.\nThat's common with amblyopia; it can change with training."
	return "DEPTH\n\n%d seconds of arc%s\n\nLower is better: 40 or less is typical; a few hundred is reduced." % [
		roundi(s.arcsec), "  (at the headset's limit)" if s.at_limit else ""]


func _close(r: Dictionary) -> void:
	visible = false
	step = Step.IDLE
	_eye = ""
	finished.emit(r)


# --- logs -----------------------------------------------------------------------------

func _log_acuity(e: String, r: Dictionary) -> void:
	var tested := Settings.weak_eye if e == "weak" else 1 - Settings.weak_eye
	CsvLog.append(ACUITY_LOG, "date,eye,side,logmar,snellen_6,snellen_20,at_limit,limit_logmar,ppd,trials,reversals,corrected",
		"%s,%s,%s,%.2f,%s,%s,%s,%.2f,%.1f,%d,%d,%s" % [Time.get_datetime_string_from_system(), e,
		"left" if tested == 0 else "right", r.logmar, r.snellen6, r.snellen20,
		"yes" if r.at_limit else "no", r.limit, ppd, r.trials, r.reversals, Settings.corrected_text()])


func _log_stereo(r: Dictionary) -> void:
	CsvLog.append(STEREO_LOG, "date,arcsec,none_seen,at_limit,limit_arcsec,ppd,trials,reversals,corrected",
		"%s,%.0f,%s,%s,%.0f,%.1f,%d,%d,%s" % [Time.get_datetime_string_from_system(), r.arcsec,
		"yes" if r.none else "no", "yes" if r.at_limit else "no", r.limit, ppd, r.trials, r.reversals,
		Settings.corrected_text()])


# --- building -------------------------------------------------------------------------

func _mat(mode: int, color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.set_shader_parameter("mode", mode)
	m.set_shader_parameter("color", color)
	return m


func _quad(parent: Node3D, size: Vector2, pos: Vector3, mat: ShaderMaterial) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi
