class_name BalanceView
extends Node3D
## The balance check, fixed in the room in front of where the head looks when it starts
## (make this a child of the XRCamera3D: it reads the head pose from it).
## A shape is flashed to each eye for 250 ms, then the two shapes are shown left and
## right and the player picks the one they saw. BalanceLogic does the bookkeeping.
## The board drives it: start(), then handle(input) once a frame; `finished` at the end.

signal finished(result: Dictionary)   # empty if skipped; {"double": true} if stopped for double vision

const DISTANCE := 2.0
const CELL := 0.035                    # 3-cell shapes are about 3 degrees across at 2 m
const BG_LUMINANCE := 0.25             # linear; mid-grey, well above black
const MAX_CONTRAST := 0.8              # darkest shape = 0.05 linear, still above black
const FIXATE_TIME := 0.6
const FLASH_TIME := 0.25
const GAP_TIME := 0.15
const SHADER := preload("res://shaders/dichoptic.gdshader")

enum Step { IDLE, INTRO, FIXATE, FLASH, GAP, CHOOSE, RESULT, STOPPED }

var step := Step.IDLE
var logic: BalanceLogic
var result := {}

var _timer := 0.0
var _root: Node3D
var _text: Label3D
var _cross: Node3D
var _weak_shape: Node3D
var _fellow_shape: Node3D
var _choices: Array[Node3D] = []
var _same_label: Node3D     # the button hints under the choices
var _mat_weak: ShaderMaterial
var _mat_fellow: ShaderMaterial
var _mat_choice: ShaderMaterial
var _prev_left := false
var _prev_right := false

## Eye tracking (scripts/gaze.gd), when the headset gives gaze: a shape flashes only after
## the gaze has rested within FIX_TOL of the cross for FIXATE_TIME, and a flash during
## which the gaze strays past FLASH_TOL is shown again (up to MAX_REDOS times) without
## counting the answer. Without gaze the check runs as before, on timing alone.
const FIX_TOL := 3.0
const FLASH_TOL := 4.0
const FIX_GIVE_UP := 6.0     # seconds without fixation before flashing anyway
const MAX_REDOS := 3
var gaze_samples := 0        # valid gaze samples during flashes
var fixation_breaks := 0     # flashes repeated because the gaze strayed
var _flash_max := -1.0       # largest gaze angle during this flash, -1 = no samples
var _redos := 0
var _wait := 0.0             # time in FIXATE in total (for FIX_GIVE_UP)
## The gaze must stay off target this long to count as looking away: a blink or one noisy
## sample (common on the native Frame build) is shorter, a real look away is longer.
const STRAY_TIME := 0.08
var _stray := 0.0            # how long the gaze has been off target without a break
var _flash_broke := false    # the gaze left the cross for STRAY_TIME during this flash


func _ready() -> void:
	top_level = true   # placed once per run (see _place), not carried by the camera
	_root = Node3D.new()
	_root.position = Vector3(0, 0, -DISTANCE)
	add_child(_root)
	var bg := _srgb(BG_LUMINANCE)
	_quad(Vector3.ZERO, Vector2(1.2, 0.9), _both(bg), -0.02)
	# Fusion frame (about 20 degrees) and corner dots, seen by both eyes.
	var frame := _both(_srgb(0.9))
	var half := 0.35
	for s in [-1, 1]:
		_quad(Vector3(s * half, 0, 0), Vector2(0.012, 2 * half), frame)
		_quad(Vector3(0, s * half, 0), Vector2(2 * half, 0.012), frame)
		for t in [-1, 1]:
			_quad(Vector3(s * half * 0.75, t * half * 0.75, 0), Vector2(0.02, 0.02), frame)
	_cross = Node3D.new()
	_root.add_child(_cross)
	var cross_mat := _both(_srgb(0.02))
	_quad(Vector3.ZERO, Vector2(0.04, 0.006), cross_mat, 0.0, _cross)
	_quad(Vector3.ZERO, Vector2(0.006, 0.04), cross_mat, 0.0, _cross)

	_mat_weak = _material()
	_mat_weak.set_shader_parameter("fellow_alpha", 0.0)
	_mat_fellow = _material()
	_mat_fellow.set_shader_parameter("weak_alpha", 0.0)
	_mat_choice = _both(_srgb(BG_LUMINANCE * (1.0 - MAX_CONTRAST)))
	_weak_shape = _shape_node()
	_fellow_shape = _shape_node()
	for i in 2:
		var n := _shape_node()
		n.position = Vector3((-1 if i == 0 else 1) * 0.2, -0.02, 0)
		_choices.append(n)

	_text = Label3D.new()
	_text.pixel_size = 0.0012
	_text.font_size = 32
	_text.outline_size = 0
	_text.modulate = Color(0.02, 0.02, 0.02)
	_text.position = Vector3(0, 0.22, 0.01)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	_root.add_child(_text)
	# The answers' buttons under each choice; the middle answer means both shapes were seen
	# at once, or there was no way to tell which.
	_same_label = Node3D.new()
	_root.add_child(_same_label)
	for spec in [[-0.2, "left trigger"], [0.0, "both / same\n\nA"], [0.2, "right trigger"]]:
		var l := Label3D.new()
		l.pixel_size = 0.0012
		l.font_size = 28
		l.outline_size = 0
		l.modulate = Color(0.02, 0.02, 0.02)
		l.vertical_alignment = VERTICAL_ALIGNMENT_TOP
		l.position = Vector3(spec[0], -0.02 if spec[0] == 0.0 else -0.07, 0.01)
		if spec[0] == 0.0:
			l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			l.position.y = -0.04
		l.text = spec[1]
		_same_label.add_child(l)
	visible = false


func start() -> void:
	_place()
	logic = BalanceLogic.new()
	result = {}
	gaze_samples = 0
	fixation_breaks = 0
	visible = true
	_go(Step.INTRO)


## Fixes the check in the room where the head is looking now (level, at eye height), so it
## stays put instead of following the head.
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


func active() -> bool:
	return step != Step.IDLE


## One frame of input. left / right (stick, d-pad, keys) and the two triggers pick a side;
## A confirms, and while choosing means "both / same"; B means "I see two shapes side by
## side" and stops the check.
func handle(delta: float, input: GameInput) -> void:
	var left := (input.left and not _prev_left) or input.trigger_left
	var right := (input.right and not _prev_right) or input.trigger_right
	_prev_left = input.left
	_prev_right = input.right
	var confirm := input.rotate_cw
	var see_two := input.rotate_ccw
	if see_two and step in [Step.FIXATE, Step.FLASH, Step.GAP, Step.CHOOSE]:
		_go(Step.STOPPED)
		return
	_timer += delta
	match step:
		Step.INTRO:
			if left or right:
				Settings.weak_eye = 0 if left else 1
				RenderingServer.global_shader_parameter_set("dichoptic_weak_eye", Settings.weak_eye)
				_intro_text()
			elif confirm:
				Settings.save_settings()
				_next_trial()
			elif see_two and Settings.has_balance():
				_close({})   # skip: keep the saved setting
		Step.FIXATE:
			_wait += delta
			var a := Gaze.angle_to(_origin(), _cross.global_position)
			_stray = _stray + delta if a > FIX_TOL else 0.0
			if _stray >= STRAY_TIME and _wait < FIX_GIVE_UP:
				_timer = 0.0   # wait until the eyes rest on the cross
			if _timer >= FIXATE_TIME:
				_flash_max = -1.0
				_stray = 0.0
				_flash_broke = false
				_go(Step.FLASH)
		Step.FLASH:
			var a := Gaze.angle_to(_origin(), _cross.global_position)
			if a >= 0.0:
				gaze_samples += 1
				_flash_max = maxf(_flash_max, a)
			_stray = _stray + delta if a > FLASH_TOL else 0.0
			_flash_broke = _flash_broke or _stray >= STRAY_TIME
			if _timer >= FLASH_TIME:
				if _flash_broke and _redos < MAX_REDOS:
					_redos += 1
					fixation_breaks += 1
					_wait = 0.0
					_go(Step.FIXATE)
					_text.text = "Your eyes moved during the flash: once more\nKeep looking at the cross"
				else:
					_go(Step.GAP)
		Step.GAP:
			if _timer >= GAP_TIME:
				_go(Step.CHOOSE)
		Step.CHOOSE:
			if left or right or confirm:
				logic.answer(BalanceLogic.SAME_ANSWER if confirm else (0 if left else 1))
				if logic.finished():
					result = logic.result()
					result.gaze_samples = gaze_samples
					result.fixation_breaks = fixation_breaks
					_go(Step.RESULT)
				else:
					_next_trial()
		Step.RESULT:
			if confirm:
				_close(result)
			elif see_two and not result.reliable:
				start()   # one rerun
		Step.STOPPED:
			if confirm:
				_close({"double": true})   # logged as a double-vision report


func _close(r: Dictionary) -> void:
	visible = false
	step = Step.IDLE
	finished.emit(r)


func _next_trial() -> void:
	var t := logic.next_trial()
	var c := BalanceLogic.contrasts(t.x, MAX_CONTRAST)
	_mat_weak.set_shader_parameter("albedo", _srgb(BG_LUMINANCE * (1.0 - c.x)))
	_mat_fellow.set_shader_parameter("albedo", _srgb(BG_LUMINANCE * (1.0 - c.y)))
	_fill(_weak_shape, t.weak_shape, _mat_weak)
	_fill(_fellow_shape, t.fellow_shape, _mat_fellow)
	for i in 2:
		_fill(_choices[i], t.choices[i], _mat_choice)
	_redos = 0
	_wait = 0.0
	_go(Step.FIXATE)


## The XROrigin3D (the gaze pose is relative to it): the camera's parent.
func _origin() -> Node3D:
	var cam := get_parent()
	return cam.get_parent() as Node3D if cam else null


func _go(s: Step) -> void:
	step = s
	_timer = 0.0
	_cross.visible = s == Step.FIXATE
	_weak_shape.visible = s == Step.FLASH
	_fellow_shape.visible = s == Step.FLASH
	for c in _choices:
		c.visible = s == Step.CHOOSE
	_same_label.visible = s == Step.CHOOSE
	match s:
		Step.INTRO:
			_intro_text()
		Step.CHOOSE:
			_text.text = "Which shape did you see?"
		Step.FIXATE, Step.FLASH, Step.GAP:
			_text.text = "Look at the cross\n%d / about 60" % (logic.trial_count + 1)
		Step.RESULT:
			_text.text = _result_text()
		Step.STOPPED:
			_text.text = "Stopped: you saw double (two crosses or frames, or\ntwo shapes side by side).\n\nDouble vision means the per-eye settings need\nan eye-care professional's advice first.\n\nA: back to the game"


func _intro_text() -> void:
	_text.text = "BALANCE CHECK  (2 to 3 minutes)\n\nWeaker eye:  %s   (left / right to change)\n\nA shape flashes in the middle. Then pick the one\nyou saw with the left or right trigger.\nIf you saw both at once or could not tell, press A.\nIf you ever see double (two crosses, or shapes side\nby side), press B.\n\nA: start" % ("LEFT" if Settings.weak_eye == 0 else "RIGHT")
	if Settings.has_balance():
		_text.text += "     B: skip (keep good-eye contrast %d %%)" % roundi(Settings.fellow_contrast * 100)


func _result_text() -> String:
	var r := result
	var lines := "BALANCE CHECK DONE\n\nBalance point: %d %%\n(the good eye's contrast at which both eyes count equally)\n\n" % roundi(r.balance * 100)
	if r.reliable:
		lines += "Good-eye contrast in the game: %d %%\n" % roundi(r.fellow_contrast * 100)
		if r.large_imbalance:
			lines += "\nLarge imbalance: please see an eye-care professional.\n"
		lines += "\nA: play"
	else:
		lines += "Not reliable: %s.\nThe game setting is unchanged.\n\nB: try once more     A: back to the game" % r.reason
	return lines


# --- building -------------------------------------------------------------------------

func _srgb(linear: float) -> Color:
	# albedo is a source_color uniform: it takes sRGB and converts to linear itself.
	return Color(linear, linear, linear).linear_to_srgb()


func _material() -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.render_priority = 1
	return m


func _both(color: Color) -> ShaderMaterial:
	var m := _material()
	m.set_shader_parameter("albedo", color)
	return m


func _quad(pos: Vector3, size: Vector2, mat: ShaderMaterial, z := 0.0, parent: Node3D = null) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos + Vector3(0, 0, z)
	(parent if parent else _root).add_child(mi)


func _shape_node() -> Node3D:
	var n := Node3D.new()
	n.position.z = 0.005
	_root.add_child(n)
	return n


## Replaces `n`'s squares with piece `type` (spawn orientation), centred; -1 = empty.
func _fill(n: Node3D, type: int, mat: ShaderMaterial) -> void:
	for c in n.get_children():
		c.queue_free()
	if type < 0:
		return
	var cells := PieceData.cells(type, 0)
	var lo := Vector2(99, 99)
	var hi := Vector2(-99, -99)
	for c in cells:
		lo = Vector2(minf(lo.x, c.x), minf(lo.y, c.y))
		hi = Vector2(maxf(hi.x, c.x), maxf(hi.y, c.y))
	var mid := (lo + hi) / 2.0
	for c in cells:
		_quad(Vector3((c.x - mid.x) * CELL, (c.y - mid.y) * CELL, 0), Vector2(CELL, CELL), mat, 0.0, n)
