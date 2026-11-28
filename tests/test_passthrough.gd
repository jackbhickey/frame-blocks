extends SceneTree
## Headless checks of the Passthrough module (no headset, so it must refuse to start). Run:
##   godot --headless --path . --script res://tests/test_passthrough.gd

var failures := 0


func _init() -> void:
	var p := Passthrough.new()
	var hidden := Node3D.new()
	root.add_child(hidden)
	p.hide_while_running = [hidden]
	root.add_child(p)
	check(not Passthrough.supported(), "not supported without an XR runtime")
	check(not p.start(0.1, 0), "start refuses without ALPHA_BLEND")
	check(not p.running and hidden.visible, "nothing changed after a refused start")
	p.stop()
	check(hidden.visible, "stop when not running is harmless")
	# The veil itself: built, attached, uniforms set.
	p._weak_eye = 1
	p._make_veil(root)
	p.set_contrast(0.12)
	var mat := p._veil.material_override as ShaderMaterial
	check(mat.shader != null and mat.shader.code.contains("VIEW_INDEX"), "veil shader loaded")
	check(is_equal_approx(mat.get_shader_parameter(&"contrast"), 0.12), "contrast passed to the veil")
	check(mat.get_shader_parameter(&"weak_eye") == 1, "weak eye passed to the veil")
	p.set_contrast(3.0)
	check(is_equal_approx(mat.get_shader_parameter(&"contrast"), 1.0), "contrast clamped to 0..1")
	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		failures += 1
