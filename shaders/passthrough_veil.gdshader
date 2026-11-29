// Dark veil over the fellow (good) eye's passthrough, for Calibrated passthrough.
//
// Drawn on a 2 x 2 quad that covers the whole view (POSITION is set straight in clip space).
// The runtime composites the app's image over the camera image using the app's alpha, one
// eye at a time (XR_ENVIRONMENT_BLEND_MODE_ALPHA_BLEND). So:
//   weak eye:   nothing drawn (alpha 0), the plain camera image shows through.
//   fellow eye: veil at alpha 1 - contrast, so it sees contrast * world + (1 - contrast) * veil.
// The veil is the board's dark background colour, like the stack's pivot in dichoptic.gdshader:
// the room fades towards dark the way the game's stack does, which is what the calibrated
// contrast was measured on. (Mid grey kept the brightness but looked white and foggy.)
shader_type spatial;
render_mode unshaded, blend_premul_alpha, depth_test_disabled, depth_draw_never, cull_disabled, shadows_disabled;

// 0 = left, 1 = right (Settings.weak_eye). Its own uniform, so the game's globals stay untouched.
uniform int weak_eye = 0;

// Fellow eye's contrast: 1 = untouched, 0 = flat veil colour.
uniform float contrast : hint_range(0.0, 1.0) = 1.0;
// The colour the room fades towards: the board's background (BACKGROUND in board_view.gd).
uniform vec3 veil : source_color = vec3(0.08, 0.08, 0.1);

void vertex() {
	POSITION = vec4(VERTEX.xy, 1.0, 1.0);
}
// Dithered: each pixel is either fully see-through (alpha 0) or fully veil (alpha 1), in an
// 8 x 8 ordered pattern whose share of veil pixels is 1 - contrast. The Steam Frame's
// compositor shows no camera at all once alpha is above about 0.8 (tested 2026-11-28: fine at
// contrast 0.20, nothing at 0.15), so partial alpha can't reach the low contrasts. At the
// headset's pixel density the pattern averages to the same mix. Its offset moves every
// frame so it doesn't look like a fixed screen.
uniform bool dither = true;

// The 8 x 8 Bayer threshold (0..63 / 64) for a pixel.
float bayer8(uvec2 p) {
	uint x = p.x & 7u;
	uint y = p.y & 7u;
	uint xy = x ^ y;
	uint v = ((xy & 1u) << 5u) | ((x & 1u) << 4u) | ((xy & 2u) << 2u) | ((x & 2u) << 1u)
		| ((xy & 4u) >> 1u) | ((x & 4u) >> 2u);
	return (float(v) + 0.5) / 64.0;
}

void fragment() {
	bool weak = int(VIEW_INDEX) == weak_eye;
	float a = weak ? 0.0 : clamp(1.0 - contrast, 0.0, 1.0);
	if (dither && !weak && a > 0.0 && a < 1.0) {
		uint f = uint(TIME * 72.0);
		uvec2 shift = uvec2((f * 5u) & 7u, (f * 3u + (f >> 3u)) & 7u);
		a = a > bayer8(uvec2(FRAGCOORD.xy) + shift) ? 1.0 : 0.0;
	}
	// Premultiplied: the framebuffer ends up holding (veil * a, a), which is what an
	// OpenXR compositor expects unless the layer is flagged as unpremultiplied.
	ALBEDO = veil * a;
	ALPHA = a;
}
