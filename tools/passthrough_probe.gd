extends Node3D
## Logs what the OpenXR runtime offers for passthrough, then quits. Run (SteamVR running):
##   godot --path . res://tools/passthrough_probe.tscn
## Add --verbose to also see Godot's list of the runtime's OpenXR extensions.
## On the Steam Frame: frame/frame.sh probe (runs it natively and prints the result).
##
## It also logs the head position once a second for 10 s (lean in and out while it runs), the
## render target size and the refresh rates, for the native build's open issues.

const NAMES := {0: "OPAQUE", 1: "ADDITIVE", 2: "ALPHA_BLEND"}
const RUN_FRAMES := 720
var frames := 0
var xr: OpenXRInterface
@onready var cam: XRCamera3D = $XROrigin3D/XRCamera3D


func _ready() -> void:
	xr = XRServer.find_interface("OpenXR")
	if xr == null or not xr.is_initialized():
		print("PROBE: OpenXR not initialised (is SteamVR running?)")
		get_tree().quit(1)
		return
	get_viewport().use_xr = true
	get_viewport().transparent_bg = true
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	print("PROBE: system = ", xr.get_system_info())
	print("PROBE: Passthrough.supported() = ", Passthrough.supported())
	print("PROBE: reference space setting = ", ProjectSettings.get_setting("xr/openxr/reference_space"))
	_report("at init")
	xr.session_begun.connect(func():
		_report("session begun")
		print("PROBE: render target size = ", xr.get_render_target_size())
		print("PROBE: refresh rate = %s, available = %s" % [xr.display_refresh_rate, xr.get_available_display_refresh_rates()]))


func _report(when: String) -> void:
	var modes: Array = xr.get_supported_environment_blend_modes()
	var names := []
	for m in modes:
		names.append(NAMES.get(m, str(m)))
	print("PROBE (%s): blend modes = %s" % [when, names])
	print("PROBE (%s): current blend mode = %s" % [when, NAMES.get(xr.environment_blend_mode, "?")])
	print("PROBE (%s): is_passthrough_supported = %s" % [when, xr.is_passthrough_supported()])
	if 2 in modes:
		var ok := xr.set_environment_blend_mode(XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND)
		print("PROBE (%s): set ALPHA_BLEND -> %s, now %s" % [when, ok, NAMES.get(xr.environment_blend_mode, "?")])


func _process(_delta: float) -> void:
	frames += 1
	if frames % 72 == 0:
		var conf := "?"
		var head := XRServer.get_tracker(&"head") as XRPositionalTracker
		if head:
			var pose := head.get_pose(&"default")
			if pose:
				conf = str(pose.tracking_confidence)
		print("PROBE: head position %s, confidence %s" % [cam.position, conf])
	if frames == RUN_FRAMES:
		_report("at the end")
		get_tree().quit(0)
