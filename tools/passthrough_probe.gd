extends Node3D
## Logs what the OpenXR runtime offers for passthrough, then quits. Run (SteamVR running):
##   godot --path . res://tools/passthrough_probe.tscn
## Add --verbose to also see Godot's list of the runtime's OpenXR extensions.

const NAMES := {0: "OPAQUE", 1: "ADDITIVE", 2: "ALPHA_BLEND"}
var frames := 0
var xr: OpenXRInterface


func _ready() -> void:
	xr = XRServer.find_interface("OpenXR")
	if xr == null or not xr.is_initialized():
		print("PROBE: OpenXR not initialised (is SteamVR running?)")
		get_tree().quit(1)
		return
	get_viewport().use_xr = true
	get_viewport().transparent_bg = true
	print("PROBE: system = ", xr.get_system_info())
	print("PROBE: Passthrough.supported() = ", Passthrough.supported())
	_report("at init")
	xr.session_begun.connect(func(): _report("session begun"))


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
	if frames == 300:
		_report("after 300 frames")
		get_tree().quit(0)
