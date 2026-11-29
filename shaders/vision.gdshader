shader_type spatial;
// The sharpness and depth tests (scripts/vision/): flat colour, a tumbling E, or dots,
// shown to one eye or both. VIEW_INDEX picks the eye (0 left, 1 right); on the desktop
// there is only view 0.
//   mode 0: flat `color` (cards, frames, the fixation cross)
//   mode 1: the letter E in `color` on `background`, arms pointing along `dir`
//           (0 right, 1 up, 2 left, 3 down); edges smoothed to the pixel, so letters a
//           few pixels tall keep their shape instead of breaking up
//   mode 2: a round dot in `color` (MultiMesh instance colour multiplies it)
render_mode unshaded, cull_disabled, shadows_disabled, fog_disabled;

uniform int eye = -1;             // -1 both eyes, 0 left only, 1 right only
uniform int mode = 0;
uniform vec4 color : source_color = vec4(1.0);
uniform vec4 background : source_color = vec4(1.0);
uniform int dir = 0;

varying vec3 v_color;

void vertex() {
	vec3 c = COLOR.rgb;
	v_color = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

float band(float v, float a, float b) {
	float w = max(fwidth(v), 1e-4);
	return clamp((v - a) / w + 0.5, 0.0, 1.0) * clamp((b - v) / w + 0.5, 0.0, 1.0);
}

void fragment() {
	if (eye >= 0 && int(VIEW_INDEX) != eye) {
		discard;
	}
	if (mode == 1) {
		// UV to a 5 x 5 stroke grid with the E's arms pointing right, then rotated.
		vec2 p = vec2(UV.x, 1.0 - UV.y) * 5.0 - 2.5;
		for (int i = 0; i < dir; i++) {
			p = vec2(p.y, -p.x);   // undo a quarter turn anticlockwise per step
		}
		p += 2.5;
		float spine = band(p.x, 0.0, 1.0) * band(p.y, 0.0, 5.0);
		float arms = (band(p.y, 0.0, 1.0) + band(p.y, 2.0, 3.0) + band(p.y, 4.0, 5.0)) * band(p.x, 0.0, 5.0);
		float ink = clamp(max(spine, arms), 0.0, 1.0);
		ALBEDO = mix(background.rgb, color.rgb, ink);
	} else if (mode == 2) {
		vec2 d = UV - 0.5;
		if (dot(d, d) > 0.25) {
			discard;
		}
		ALBEDO = color.rgb * v_color;
	} else {
		ALBEDO = color.rgb;
	}
}
