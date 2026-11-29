class_name Passthrough
extends Node
## Calibrated passthrough: the headset's camera view of the room, with the fellow (good)
## eye's contrast turned down to the player's calibrated value. See docs/passthrough.md.
##
## How: the OpenXR runtime is switched to the ALPHA_BLEND environment blend mode, so it shows
## the camera image wherever the game draws nothing. A full-view quad then draws mid grey over
## the fellow eye only, at alpha 1 - contrast. The weak eye sees the plain camera image.
##
## Use:
##   if Passthrough.supported(): passthrough.start(Settings.fellow_contrast, Settings.weak_eye)
##   passthrough.stop()
## `hide_while_running` lists the nodes (well, HUD, ...) hidden while it runs.

signal started
signal stopped

## Nodes hidden while passthrough runs, and shown again by stop().
@export var hide_while_running: Array[Node3D] = []
## The camera the veil is attached to. Empty: the viewport's current camera.
@export var camera: Camera3D

const VEIL_SHADER := preload("res://shaders/passthrough_veil.gdshader")

var running := false
var _veil: MeshInstance3D
var _saved_blend_mode := XRInterface.XR_ENV_BLEND_MODE_OPAQUE
var _saved_transparent_bg := false
var _saved_env: Dictionary = {}
var _saved_visible: Dictionary = {}
var _weak_eye := 0


## True when the running OpenXR runtime can composite the game over the camera
## (it lists ALPHA_BLEND). SteamVR 2.18.4 over Steam Link only lists OPAQUE, so this is false
## there. Note: Godot's is_passthrough_supported() wrongly says true on that runtime.
static func supported() -> bool:
	var xr := XRServer.find_interface("OpenXR")
	if xr == null or not xr.is_initialized():
		return false
	return XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND in xr.get_supported_environment_blend_modes()


## Shows the room. `contrast` is the fellow eye's contrast (0..1, Settings.fellow_contrast);
## `weak_eye` is 0 for left, 1 for right (Settings.weak_eye). Returns false if not supported.
func start(contrast: float, weak_eye: int) -> bool:
	if running:
		_weak_eye = weak_eye
		(_veil.material_override as ShaderMaterial).set_shader_parameter(&"weak_eye", weak_eye)
		set_contrast(contrast)
		return true
	if not supported():
		push_warning("Passthrough: the XR runtime has no ALPHA_BLEND mode; not started")
		return false
	var xr := XRServer.find_interface("OpenXR")
	_saved_blend_mode = xr.environment_blend_mode
	if not xr.set_environment_blend_mode(XRInterface.XR_ENV_BLEND_MODE_ALPHA_BLEND):
		push_warning("Passthrough: runtime refused ALPHA_BLEND")
		return false
	var vp := get_viewport()
	_saved_transparent_bg = vp.transparent_bg
	vp.transparent_bg = true
	_clear_background(vp)
	_weak_eye = weak_eye
	_saved_visible.clear()
	for n in hide_while_running:
		if is_instance_valid(n):
			_saved_visible[n] = n.visible
			n.visible = false
	_make_veil(vp)
	set_veil(veil_brightness)
	set_dither(dither)
	# Foveation renders the edges at a lower resolution, which would turn the dither pattern
	# into coarse blocks there: off while passthrough runs.
	_saved_foveation = xr.foveation_level
	xr.foveation_level = 0
	set_contrast(contrast)
	running = true
	print("Passthrough on: fellow contrast %.2f, weak eye %s" % [contrast, "left" if weak_eye == 0 else "right"])
	started.emit()
	return true


## Back to the game: opaque rendering, hidden nodes shown again.
func stop() -> void:
	if not running:
		return
	running = false
	if is_instance_valid(_veil):
		_veil.queue_free()
	_veil = null
	var xr := XRServer.find_interface("OpenXR")
	if xr and xr.is_initialized():
		xr.set_environment_blend_mode(_saved_blend_mode)
		xr.foveation_level = _saved_foveation
	var vp := get_viewport()
	vp.transparent_bg = _saved_transparent_bg
	_restore_background()
	for n in _saved_visible:
		if is_instance_valid(n):
			n.visible = _saved_visible[n]
	_saved_visible.clear()
	print("Passthrough off")
	stopped.emit()


## Changes the fellow eye's contrast while running (e.g. after a new balance check).
func set_contrast(contrast: float) -> void:
	if _veil:
		(_veil.material_override as ShaderMaterial).set_shader_parameter(&"contrast", clampf(contrast, 0.0, 1.0))


## Dithered veil (see passthrough_veil.gdshader): on by default, because the Frame's
## compositor drops the camera entirely above about 80 % alpha.
var dither := true
var _saved_foveation := 0

func set_dither(on: bool) -> void:
	dither = on
	if _veil:
		(_veil.material_override as ShaderMaterial).set_shader_parameter(&"dither", on)


## How light the grey is that the fellow eye's room fades towards: 0 = black, 1 = white
## (a screen grey level, sRGB). Kept for the next start too.
var veil_brightness := 0.3

func set_veil(brightness: float) -> void:
	veil_brightness = clampf(brightness, 0.0, 1.0)
	if _veil:
		var b := veil_brightness
		(_veil.material_override as ShaderMaterial).set_shader_parameter(&"veil", Color(b, b, b))


func _exit_tree() -> void:
	stop()


func _make_veil(vp: Viewport) -> void:
	var cam := camera if camera else vp.get_camera_3d()
	var quad := QuadMesh.new()
	quad.size = Vector2(2, 2)
	var mat := ShaderMaterial.new()
	mat.shader = VEIL_SHADER
	mat.set_shader_parameter(&"weak_eye", _weak_eye)
	mat.render_priority = 127  # over everything else that is still drawn (controllers)
	_veil = MeshInstance3D.new()
	_veil.name = "PassthroughVeil"
	_veil.mesh = quad
	_veil.material_override = mat
	_veil.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_veil.extra_cull_margin = 16384.0  # clip-space quad: never frustum-cull it
	_veil.position = Vector3(0, 0, -1)
	if cam:
		cam.add_child(_veil)
	else:
		add_child(_veil)


# The camera only shows where the game's alpha is 0, so the sky must be transparent.
func _clear_background(vp: Viewport) -> void:
	var env := _environment(vp)
	_saved_env.clear()
	if env:
		_saved_env = {"env": env, "mode": env.background_mode, "color": env.background_color}
		env.background_mode = Environment.BG_COLOR
		env.background_color = Color(0, 0, 0, 0)


func _restore_background() -> void:
	if _saved_env.has("env") and is_instance_valid(_saved_env.env):
		_saved_env.env.background_mode = _saved_env.mode
		_saved_env.env.background_color = _saved_env.color
	_saved_env.clear()


func _environment(vp: Viewport) -> Environment:
	var cam := camera if camera else vp.get_camera_3d()
	if cam and cam.environment:
		return cam.environment
	return vp.world_3d.environment if vp.world_3d and vp.world_3d.environment else vp.find_world_3d().environment
