// Per-eye contrast for one game element.
//
// In VR Godot draws both eyes in one pass; VIEW_INDEX says which eye this fragment is for
// (VIEW_MONO_LEFT = 0, VIEW_RIGHT = 1). Each eye sees the element's colour pulled towards
// `pivot` by its own contrast: 1 = full colour, 0 = flat pivot colour, and an alpha of 0
// hides the element from that eye entirely.
//
// The colour is `albedo` times the vertex / MultiMesh instance colour (COLOR), so one
// material can draw blocks of every colour.
//
// Roles (docs/dichoptic-research.md):
//   falling piece, next, hold   weak eye 1.0, hidden from the fellow eye
//   ghost (landing preview)     weak eye 0.35, hidden from the fellow eye
//   stack                       fellow eye reduced (20 % to start), hidden from the weak eye
//   frame, back panel, HUD      both eyes 1.0, so the eyes can fuse the scene
shader_type spatial;
render_mode unshaded, cull_back, depth_draw_opaque;

global uniform int dichoptic_weak_eye;
global uniform bool dichoptic_enabled;

uniform vec4 albedo : source_color = vec4(1.0);
// Colour that contrast fades towards (the board's background colour).
uniform vec3 pivot : source_color = vec3(0.08, 0.08, 0.1);
uniform float weak_contrast : hint_range(0.0, 1.0) = 1.0;
uniform float fellow_contrast : hint_range(0.0, 1.0) = 1.0;
uniform float weak_alpha : hint_range(0.0, 1.0) = 1.0;
uniform float fellow_alpha : hint_range(0.0, 1.0) = 1.0;

varying vec3 v_color;

void vertex() {
	// Instance colours are given in sRGB; lighting maths and `albedo` are linear.
	vec3 c = COLOR.rgb;
	v_color = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
}

void fragment() {
	bool weak = int(VIEW_INDEX) == dichoptic_weak_eye;
	float c = 1.0;
	float a = 1.0;
	if (dichoptic_enabled) {
		c = weak ? weak_contrast : fellow_contrast;
		a = weak ? weak_alpha : fellow_alpha;
	}
	if (a < 0.5) {
		discard;
	}
	ALBEDO = mix(pivot, albedo.rgb * v_color, c);
}
