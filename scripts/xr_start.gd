extends Node3D
## Starts OpenXR and hands the viewport to the headset.
## Based on Godot's "A better XR start script" (docs.godotengine.org, tutorials/xr).

signal focus_lost
signal focus_gained
signal pose_recentered

## Frame rate to ask the headset for (0 = keep the runtime's default).
@export var maximum_refresh_rate: int = 90

var xr_interface: OpenXRInterface
var xr_is_focussed := false


func _ready() -> void:
	xr_interface = XRServer.find_interface("OpenXR")
	if xr_interface and xr_interface.is_initialized():
		print("OpenXR initialised")
		var vp := get_viewport()
		vp.use_xr = true
		# The headset paces frames; vsync on the window would halve the rate.
		DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
		xr_interface.session_begun.connect(_on_session_begun)
		xr_interface.session_visible.connect(_on_session_visible)
		xr_interface.session_focussed.connect(_on_session_focussed)
		xr_interface.session_stopping.connect(_on_session_stopping)
		xr_interface.pose_recentered.connect(_on_pose_recentered)
	else:
		# No headset: the game runs flat in the window (useful on the desktop).
		push_warning("OpenXR not initialised; running flat")


func _on_session_begun() -> void:
	var current := xr_interface.display_refresh_rate
	print("OpenXR refresh rate: %s Hz" % current)
	var rates := xr_interface.get_available_display_refresh_rates()
	var best := current
	for r in rates:
		if r > best and (maximum_refresh_rate == 0 or r <= maximum_refresh_rate):
			best = r
	if best != current and best > 0:
		print("Switching refresh rate to %s Hz" % best)
		xr_interface.display_refresh_rate = best
		current = best
	if current > 0:
		Engine.physics_ticks_per_second = int(current)


func _on_session_visible() -> void:
	# Shown but not focussed (system menu open): pause the game.
	if xr_is_focussed:
		xr_is_focussed = false
		get_tree().paused = true
		focus_lost.emit()


func _on_session_focussed() -> void:
	xr_is_focussed = true
	get_tree().paused = false
	focus_gained.emit()


func _on_session_stopping() -> void:
	print("OpenXR session stopping")


func _on_pose_recentered() -> void:
	XRServer.center_on_hmd(XRServer.RESET_BUT_KEEP_TILT, true)
	pose_recentered.emit()
