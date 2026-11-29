// Depth mode (scripts/game/board_view.gd): the well's background is a field of random dots,
// and the falling piece is drawn only as a patch of dots with crossed disparity, so it
// floats in front of the field. Each eye alone sees just dots; the piece's outline appears
// only when the two eyes' views are fused (a random-dot stereogram, like the depth test).
//
// Board coordinates: x = column (0..cols), y = row from the bottom (0..rows). For eye e the
// piece's dots sit `half_shift` cells to the right (left eye) or left (right eye) of where
// the piece is, so the two eyes disagree by 2 x half_shift: that is the disparity.
//
// Every dot is kept or dropped whole, by where its centre falls, so no dot is cut at the
// piece's edge (a cut dot would show the outline to one eye). The board changes `seed`
// whenever the piece moves, so the dots never move with it (motion would show it too).
// Dots in cells the stack fills are left out, matching the plain background the weak eye
// sees there in normal play.
shader_type spatial;
render_mode unshaded, cull_back, shadows_disabled, fog_disabled;

global uniform int dichoptic_weak_eye;
global uniform bool dichoptic_enabled;

uniform vec2 cells[4];
uniform int cell_count = 0;
uniform float half_shift = 0.0;        // cells
uniform int seed = 0;
uniform sampler2D stack : filter_nearest;   // R > 0.5 where the stack has a block
uniform vec2 grid = vec2(10.0, 20.0);  // columns, visible rows
uniform float cell_size = 0.03;        // metres
uniform float dots_per_cell = 6.0;
uniform float radius = 0.36;           // of a dot's square, 0.5 = touching
uniform vec4 dot_color : source_color = vec4(0.85, 0.86, 0.9, 1.0);
uniform vec4 background : source_color = vec4(0.13, 0.13, 0.16, 1.0);
uniform float fellow_contrast = 1.0;
uniform int force_view = -1;           // desktop screenshots: draw as this eye

varying vec2 v_board;

void vertex() {
	v_board = VERTEX.xy / cell_size + grid * 0.5;
}

// pcg3d (Jarzynski and Olano 2020)
uvec3 pcg3d(uvec3 v) {
	v = v * 1664525u + 1013904223u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	v ^= v >> 16u;
	v.x += v.y * v.z;
	v.y += v.z * v.x;
	v.z += v.x * v.y;
	return v;
}

bool in_piece(vec2 c) {
	vec2 f = floor(c);
	bool hit = false;
	for (int i = 0; i < 4; i++) {
		hit = hit || (i < cell_count && f == cells[i]);
	}
	return hit;
}

bool in_stack(vec2 c) {
	ivec2 i = ivec2(floor(c));
	if (i.x < 0 || i.y < 0 || i.x >= int(grid.x) || i.y >= int(grid.y)) {
		return false;
	}
	return texelFetch(stack, i, 0).r > 0.5;
}

// How much of this pixel the dot of `pos`'s dot square covers (0 when that square has no
// dot); `center` returns the square's centre in board coordinates.
float coverage(vec2 pos, uint layer, out vec2 center) {
	vec2 g = pos * dots_per_cell;
	float px = max(length(fwidth(g)), 1e-4);   // dot squares per pixel, for smooth edges
	vec2 id = floor(g);
	center = (id + 0.5) / dots_per_cell;
	uvec3 h = pcg3d(uvec3(uint(int(id.x) + 4096), uint(int(id.y) + 4096), uint(seed) * 2u + layer));
	float on = float((h.x >> 7u) & 1u);
	float d = length(fract(g) - 0.5);
	return on * clamp((radius - d) / px + 0.5, 0.0, 1.0);
}

void fragment() {
	int view = force_view >= 0 ? force_view : int(VIEW_INDEX);
	vec2 shift = vec2((view == 0 ? 1.0 : -1.0) * half_shift, 0.0);
	vec2 cb;
	vec2 cp;
	float bg = coverage(v_board, 0u, cb);
	float pc = coverage(v_board - shift, 1u, cp);
	float ink = 0.0;
	if (in_piece(cp)) {
		ink = pc;
	}
	if (!in_piece(cb - shift) && !in_stack(cb)) {
		ink = max(ink, bg);
	}
	float c = 1.0;
	if (dichoptic_enabled && view != dichoptic_weak_eye) {
		c = fellow_contrast;
	}
	ALBEDO = mix(background.rgb, dot_color.rgb, ink * c);
}
