class_name Controls
extends Node
## Turns devices into one GameInput a frame.
##
## VR (either controller): thumbstick left / right move, down soft drop, up hard drop;
##   trigger hard drop; grip or bumper hold (grip near the well's handle moves the well
##   instead); menu / view pauses.
##   Steam Frame controller (its own profile): left d-pad moves like the stick (up hard
##   drop); right A and Y rotate clockwise, B and X anticlockwise.
##   Oculus Touch (other headsets, or the Frame without its profile): A / X clockwise,
##   B / Y anticlockwise.
## Keyboard (desktop): arrows move / soft drop, Up or X rotate clockwise, Z or Ctrl
##   anticlockwise, Space hard drop, C or Shift hold, Esc / P pause.
## Gamepad (desktop): d-pad or left stick move / soft drop, A clockwise, B anticlockwise,
##   d-pad up or Y hard drop, a shoulder button hold, Start pause.

signal pause_pressed

## Thumbstick deflection that counts as pressed, and the one that releases it again.
@export var stick_press := 0.55
@export var stick_release := 0.35

@export var left_hand: XRController3D
@export var right_hand: XRController3D

## Hands whose grip should not count as hold (set by the board while a hand is at or
## holding its handle), by node name.
var grip_blocked := {}

var _prev := {}
var _stick := {}  # per-direction latch for hysteresis


func read() -> GameInput:
	var held := {
		"left": false, "right": false, "down": false,
		"cw": false, "ccw": false, "hard": false, "hold": false, "pause": false,
	}
	_keyboard(held)
	_pad(held)
	for hand in [left_hand, right_hand]:
		if hand and hand.get_is_active():
			_xr(hand, held)

	var g := GameInput.new()
	g.left = held.left
	g.right = held.right
	g.soft_drop = held.down
	g.rotate_cw = _edge("cw", held.cw)
	g.rotate_ccw = _edge("ccw", held.ccw)
	g.hard_drop = _edge("hard", held.hard)
	g.hard_drop_held = held.hard
	g.hold = _edge("hold", held.hold)
	g.hold_held = held.hold
	g.trigger_left = _edge("tl", left_hand != null and left_hand.get_is_active() \
		and left_hand.get_float("trigger") > 0.7)
	g.trigger_right = _edge("tr", right_hand != null and right_hand.get_is_active() \
		and right_hand.get_float("trigger") > 0.7)
	if _edge("pause", held.pause):
		pause_pressed.emit()
	return g


func _edge(key: String, now: bool) -> bool:
	var was: bool = _prev.get(key, false)
	_prev[key] = now
	return now and not was


func _key(k: Key) -> bool:
	return Input.is_physical_key_pressed(k)


func _keyboard(h: Dictionary) -> void:
	h.left = h.left or _key(KEY_LEFT)
	h.right = h.right or _key(KEY_RIGHT)
	h.down = h.down or _key(KEY_DOWN)
	h.cw = h.cw or _key(KEY_UP) or _key(KEY_X)
	h.ccw = h.ccw or _key(KEY_Z) or _key(KEY_CTRL)
	h.hard = h.hard or _key(KEY_SPACE)
	h.hold = h.hold or _key(KEY_C) or _key(KEY_SHIFT)
	h.pause = h.pause or _key(KEY_ESCAPE) or _key(KEY_P)


func _pad(h: Dictionary) -> void:
	for id in Input.get_connected_joypads():
		var lx := Input.get_joy_axis(id, JOY_AXIS_LEFT_X)
		var ly := Input.get_joy_axis(id, JOY_AXIS_LEFT_Y)
		h.left = h.left or Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_LEFT) or _latch("p%dl" % id, -lx)
		h.right = h.right or Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_RIGHT) or _latch("p%dr" % id, lx)
		h.down = h.down or Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_DOWN) or _latch("p%dd" % id, ly)
		h.cw = h.cw or Input.is_joy_button_pressed(id, JOY_BUTTON_A)
		h.ccw = h.ccw or Input.is_joy_button_pressed(id, JOY_BUTTON_B)
		h.hard = h.hard or Input.is_joy_button_pressed(id, JOY_BUTTON_DPAD_UP) \
			or Input.is_joy_button_pressed(id, JOY_BUTTON_Y)
		h.hold = h.hold or Input.is_joy_button_pressed(id, JOY_BUTTON_LEFT_SHOULDER) \
			or Input.is_joy_button_pressed(id, JOY_BUTTON_RIGHT_SHOULDER)
		h.pause = h.pause or Input.is_joy_button_pressed(id, JOY_BUTTON_START)


func _xr(hand: XRController3D, h: Dictionary) -> void:
	var n := hand.name
	var stick := hand.get_vector2("primary")  # y is up on OpenXR thumbsticks
	h.left = h.left or _latch(n + "l", -stick.x)
	h.right = h.right or _latch(n + "r", stick.x)
	h.down = h.down or _latch(n + "d", -stick.y)
	# Up hard-drops, but only when pushed nearly all the way, so a sloppy sideways push
	# does not drop the piece.
	h.hard = h.hard or _latch(n + "u", stick.y, 0.8, 0.4)
	# Steam Frame d-pad (left controller; only bound in the Frame's own profile).
	h.left = h.left or hand.is_button_pressed("dpad_left")
	h.right = h.right or hand.is_button_pressed("dpad_right")
	h.down = h.down or hand.is_button_pressed("dpad_down")
	h.hard = h.hard or hand.is_button_pressed("dpad_up")
	h.cw = h.cw or hand.is_button_pressed("ax_button") or hand.is_button_pressed("y_button")
	h.ccw = h.ccw or hand.is_button_pressed("by_button") or hand.is_button_pressed("x_button")
	h.hard = h.hard or hand.get_float("trigger") > 0.7
	if not grip_blocked.get(n, false):
		h.hold = h.hold or hand.get_float("grip") > 0.7
	h.hold = h.hold or hand.is_button_pressed("bumper")
	h.pause = h.pause or hand.is_button_pressed("menu_button")


## An analogue value as a button, with hysteresis so a stick near the threshold
## does not flicker (each flicker would be a new press and a new move).
func _latch(key: String, v: float, press := -1.0, release := -1.0) -> bool:
	if press < 0.0:
		press = stick_press
	if release < 0.0:
		release = stick_release
	var on: bool = _stick.get(key, false)
	on = v > release if on else v > press
	_stick[key] = on
	return on
