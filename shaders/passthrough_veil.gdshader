// Grey veil over the fellow (good) eye's passthrough, for Calibrated passthrough.
//
// Drawn on a 2 x 2 quad that covers the whole view (POSITION is set straight in clip space).
// The runtime composites the app's image over the camera image using the app's alpha, one
// eye at a time (XR_ENVIRONMENT_BLEND_MODE_ALPHA_BLEND). So:
//   weak eye:   nothing drawn (alpha 0), the plain camera image shows through.
//   fellow eye: grey at alpha 1 - contrast, so it sees contrast * world + (1 - contrast) * grey.
// That keeps the mean brightness about the same and scales the world's contrast down.
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

// 0 = left, 1 = right (Settings.weak_eye). Its own uniform, so the game's globals stay untouched.
uniform int weak_eye = 0;

// Fellow eye's contrast: 1 = untouched, 0 = flat grey.
uniform float contrast : hint_range(0.0, 1.0) = 1.0;
// The colour contrast fades towards: mid grey, close to the average room brightness.
uniform vec3 veil : source_color = vec3(0.5);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}

void fragment() {
	bool weak = int(VIEW_INDEX) == weak_eye;
	float a = weak ? 0.0 : clamp(1.0 - contrast, 0.0, 1.0);
	// Premultiplied: the framebuffer ends up holding (veil * a, a), which is what an
	// OpenXR compositor expects unless the layer is flagged as unpremultiplied.
	ALBEDO = veil * a;
	ALPHA = a;
}
