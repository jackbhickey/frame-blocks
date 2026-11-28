shader_type spatial;
// Toy-block look for the menus (both eyes): flat colour with fixed face shading (top
// light, sides and bottom darker) and a lighter bevel round the front face, so a block
// reads as a solid piece without scene lighting. Colour = albedo x the instance colour.
render_mode unshaded, cull_back, depth_draw_opaque, shadows_disabled, fog_disabled;

uniform vec4 albedo : source_color = vec4(1.0);
uniform vec3 half_size = vec3(0.5);   // the box's half extents (metres)
uniform float bevel = 0.0025;         // width of the light rim on the front face

varying vec3 v_color;
varying vec3 v_normal;
varying vec3 v_local;

void vertex() {
	// Instance colours are sRGB; albedo and the maths are linear.
	vec3 c = COLOR.rgb;
	v_color = mix(c / 12.92, pow((c + 0.055) / 1.055, vec3(2.4)), step(0.04045, c));
	v_normal = NORMAL;
	v_local = VERTEX;
}

void fragment() {
	vec3 base = albedo.rgb * v_color;
	float shade = 0.72;
	if (v_normal.z > 0.5) shade = 1.0;
	else if (v_normal.y > 0.5) shade = 1.18;
	else if (v_normal.y < -0.5) shade = 0.5;
	vec3 col = base * shade;
	if (v_normal.z > 0.5) {
		vec2 e = half_size.xy - abs(v_local.xy);
		float rim = 1.0 - smoothstep(0.0, bevel, min(e.x, e.y));
		float top = step(0.0, v_local.y) * step(e.y, e.x);   // the top edge catches the most light
		col = mix(col, min(col * 1.45 + 0.02, vec3(1.0)), rim * (0.55 + 0.3 * top));
	}
	ALBEDO = col;
}
