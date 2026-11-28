class_name EyeCheckView
extends Node3D
## A short check at the start of each session, fixed in the room like the balance check
## (a child of the XRCamera3D):
##   1. FIT: letters near the four corners of a 30-degree square; if they are not sharp the
##      headset or its lens spacing needs adjusting (otherwise the game tests the lenses).
##   2. NONIUS: a cross whose upper and left arms go to the weak eye and lower and right arms
##      to the good eye, inside a frame both eyes see (which holds the eyes together). The
##      player moves the weak eye's arms with the stick until the cross looks lined up; the
##      offset needed is a subjective measure of how far the eyes' aim differs (the ATS18
##      trial used a nonius cross to screen for misalignment). B: an arm keeps vanishing
##      (the weak eye is being switched off) or the frame doubles.
## Logged to eye_check_log.csv: offsets in degrees and prism dioptres, from the weak eye's view.

signal finished(result: Dictionary)   # {} if skipped, else see _result()

const DISTANCE := 2.0
const BG_LUMINANCE := 0.25
const ARM := 0.12          # arm length (m at 2 m: about 3.4 degrees)
const GAP := 0.012         # gap around the centre
const LINE := 0.006         # the good eye's arms
const WEAK_LINE := 0.016    # the weak eye's arms: thicker, so suppression blanks them less
const STEP := 0.0015       # one press moves the weak eye's arms this far (about 0.04 degrees)
const SPEED := 0.03        # m/s while held after REPEAT_DELAY
const REPEAT_DELAY := 0.3
const MAX_OFFSET := 0.35   # about 10 degrees
const SHADER := preload("res://shaders/dichoptic.gdshader")
const LOG_PATH := "user://eye_check_log.csv"

enum Step { IDLE, FIT, NONIUS, VANISH }

var step := Step.IDLE
var offset := Vector2.ZERO   # metres at DISTANCE, weak eye's arms relative to the good eye's

var _root: Node3D
var _fit: Node3D
var _nonius: Node3D
var _weak_arms: Node3D
var _good_mat: ShaderMaterial   # the good eye's arms, dimmed to the game's contrast in start()
var _text: Label3D
var _held := 0.0
var _prev := {}


func _ready() -> void:
	top_level = true
	_root = Node3D.new()
	_root.position = Vector3(0, 0, -DISTANCE)
	add_child(_root)
	var bg := _srgb(BG_LUMINANCE)
	_quad(_root, Vector3.ZERO, Vector2(1.6, 1.5), _mat(bg), -0.02)
	var dark := _srgb(0.02)

	# 1. Fit: an E near each corner of a 30-degree square, and one in the middle.
	_fit = Node3D.new()
	_root.add_child(_fit)
	var c := tan(deg_to_rad(15.0)) * DISTANCE
	for p in [Vector2(-c, c), Vector2(c, c), Vector2(-c, -c), Vector2(c, -c), Vector2.ZERO]:
		var l := _label(_fit, Vector3(p.x, p.y, 0.01), "E", 48)
		l.modulate = Color(0.02, 0.02, 0.02)

	# 2. Nonius: a frame both eyes see, arms split between the eyes.
	_nonius = Node3D.new()
	_root.add_child(_nonius)
	var frame := _mat(_srgb(0.9))
	var half := 0.3
	for s in [-1, 1]:
		_quad(_nonius, Vector3(s * half, 0, 0), Vector2(0.012, 2 * half), frame)
		_quad(_nonius, Vector3(0, s * half, 0), Vector2(2 * half, 0.012), frame)
	var weak := _mat(dark)
	weak.set_shader_parameter("fellow_alpha", 0.0)
	var good := _mat(dark)
	_good_mat = good
	good.set_shader_parameter("weak_alpha", 0.0)
	_weak_arms = Node3D.new()
	_nonius.add_child(_weak_arms)
	var mid := GAP + ARM / 2.0
	_quad(_weak_arms, Vector3(0, mid, 0.005), Vector2(WEAK_LINE, ARM), weak)     # up
	_quad(_weak_arms, Vector3(-mid, 0, 0.005), Vector2(ARM, WEAK_LINE), weak)    # left
	_quad(_nonius, Vector3(0, -mid, 0.005), Vector2(LINE, ARM), good)       # down
	_quad(_nonius, Vector3(mid, 0, 0.005), Vector2(ARM, LINE), good)        # right

	_text = _label(_root, Vector3(0, 0.68, 0.01), "", 32)
	_text.modulate = Color(0.02, 0.02, 0.02)
	_text.vertical_alignment = VERTICAL_ALIGNMENT_TOP
	visible = false


func active() -> bool:
	return step != Step.IDLE


func start() -> void:
	_place()
	# The good eye's arms at the same reduced contrast as the game's good-eye view (Weber
	# contrast against the grey), so the good eye competes less and the weak eye's arms stay.
	var c := clampf(Settings.fellow_contrast, 0.1, 1.0) * 0.92
	_good_mat.set_shader_parameter("albedo", _srgb(BG_LUMINANCE * (1.0 - c)))
	# Start the weak eye's arms 1 to 2 degrees off in a random direction, so lining up is
	# always an active choice and the starting place does not bias the answer.
	offset = Vector2.from_angle(randf() * TAU) * randf_range(0.035, 0.07)
	visible = true
	_go(Step.FIT)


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
	var confirm := input.rotate_cw
	var back := input.rotate_ccw
	match step:
		Step.FIT:
			if confirm:
				_go(Step.NONIUS)
			elif back:
				_close({})
		Step.NONIUS:
			_move(delta, input)
			if confirm:
				_close(_result(false))
			elif back:
				_go(Step.VANISH)
		Step.VANISH:
			if confirm:
				_close(_result(true))
			elif back:
				_go(Step.NONIUS)


## Stick / d-pad: one step per press, then smooth movement while held.
func _move(delta: float, input: GameInput) -> void:
	var dir := Vector2(
		(1.0 if input.right else 0.0) - (1.0 if input.left else 0.0),
		(1.0 if input.hard_drop_held else 0.0) - (1.0 if input.soft_drop else 0.0))
	if dir == Vector2.ZERO:
		_held = 0.0
		return
	if _held == 0.0:
		offset += dir * STEP
	_held += delta
	if _held > REPEAT_DELAY:
		offset += dir * SPEED * delta
	offset = offset.clamp(Vector2(-MAX_OFFSET, -MAX_OFFSET), Vector2(MAX_OFFSET, MAX_OFFSET))
	_weak_arms.position = Vector3(offset.x, offset.y, 0)


func _result(vanished: bool) -> Dictionary:
	var deg := Vector2(rad_to_deg(atan(offset.x / DISTANCE)), rad_to_deg(atan(offset.y / DISTANCE)))
	var r := {"offset_deg": deg, "prism": offset / DISTANCE * 100.0, "vanished": vanished}
	_log(r)
	return r


func _go(s: Step) -> void:
	step = s
	_held = 0.0
	_fit.visible = s == Step.FIT
	_nonius.visible = s == Step.NONIUS
	_weak_arms.position = Vector3(offset.x, offset.y, 0)
	match s:
		Step.FIT:
			_text.text = "HEADSET CHECK\n\nAre all five letters sharp?\nIf the corner ones are blurry, move the headset up\nor down on your face and set the lens spacing.\n\nA: they are sharp     B: skip the eye check"
		Step.NONIUS:
			_text.text = "EYE ALIGNMENT\n\nMove the thick arms with the stick until they line up\nwith the faint thin ones in one straight cross.\nKeep your head still.\n\nA: lined up     B: an arm keeps vanishing"
		Step.VANISH:
			_text.text = "An arm vanishing means the weak eye is being\nswitched off. That is useful to log: it is\nworth mentioning to an eye-care professional.\n\nA: log it and carry on     B: back"


func _close(r: Dictionary) -> void:
	visible = false
	step = Step.IDLE
	finished.emit(r)


func _log(r: Dictionary) -> void:
	var header := "date,weak_eye,offset_h_deg,offset_v_deg,offset_h_prism,offset_v_prism,arm_vanished"
	var text := FileAccess.get_file_as_string(LOG_PATH) if FileAccess.file_exists(LOG_PATH) else ""
	if not text.begins_with(header + "\n"):
		text = header + "\n"
	text += "%s,%s,%.2f,%.2f,%.1f,%.1f,%s\n" % [Time.get_datetime_string_from_system(),
		"left" if Settings.weak_eye == 0 else "right", r.offset_deg.x, r.offset_deg.y,
		r.prism.x, r.prism.y, "yes" if r.vanished else "no"]
	var f := FileAccess.open(LOG_PATH, FileAccess.WRITE)
	if f:
		f.store_string(text)


# --- building -------------------------------------------------------------------------

func _srgb(linear: float) -> Color:
	return Color(linear, linear, linear).linear_to_srgb()


func _mat(color: Color) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = SHADER
	m.render_priority = 1
	m.set_shader_parameter("albedo", color)
	return m


func _quad(parent: Node3D, pos: Vector3, size: Vector2, mat: ShaderMaterial, z := 0.0) -> void:
	var mi := MeshInstance3D.new()
	var q := QuadMesh.new()
	q.size = size
	mi.mesh = q
	mi.material_override = mat
	mi.position = pos + Vector3(0, 0, z)
	parent.add_child(mi)


func _label(parent: Node3D, pos: Vector3, text: String, size: int) -> Label3D:
	var l := Label3D.new()
	l.pixel_size = 0.0012
	l.font_size = size
	l.outline_size = 0
	l.position = pos
	l.text = text
	parent.add_child(l)
	return l
