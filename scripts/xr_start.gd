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
	# `-- --probe` opens the passthrough probe instead (release builds can't take a scene
	# path on the command line). frame/frame.sh probe uses it on the Steam Frame.
	if "--probe" in OS.get_cmdline_user_args():
		get_tree().change_scene_to_file.call_deferred("res://tools/passthrough_probe.tscn")
		return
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
	_apply_foveation()
	if not Settings.changed.is_connected(_apply_foveation):
		Settings.changed.connect(_apply_foveation)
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
	print("OpenXR available refresh rates: %s" % [rates])
	print("OpenXR render target size: %s" % xr_interface.get_render_target_size())
	print("OpenXR blend modes: %s" % [xr_interface.get_supported_environment_blend_modes()])
	_log_head()


## Foveated rendering from the player's setting (start screen > Headset), applied live.
## Passthrough turns it off while it runs and puts it back afterwards.
func _apply_foveation() -> void:
	if xr_interface == null or not xr_interface.is_initialized():
		return
	var level := clampi(Settings.foveation, 0, 3)
	if xr_interface.foveation_level != level:
		xr_interface.foveation_level = level
		xr_interface.foveation_dynamic = level > 0
		print("Foveation: level %d" % level)


# For the logs: where the head is, once every 2 s for the first 30 s of the session. If the
# position never changes while you move, the game gets rotation only (no positional tracking).
func _log_head() -> void:
	var cam := get_node_or_null("XRCamera3D") as Node3D
	if cam == null:
		return
	for i in 15:
		await get_tree().create_timer(2.0, true).timeout
		var conf := -1
		var head := XRServer.get_tracker(&"head") as XRPositionalTracker
		if head and head.get_pose(&"default"):
			conf = head.get_pose(&"default").tracking_confidence
		print("head: position %s, confidence %d" % [cam.position, conf])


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
