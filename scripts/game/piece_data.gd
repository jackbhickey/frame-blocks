class_name PieceData
## The seven tetrominoes, their rotation states and the SRS wall-kick tables.
##
## Coordinates: x to the right, y UP (row 0 is the bottom of the well). A piece's position
## is the bottom-left corner of its bounding box (3x3 for J L S T Z, 4x4 for I, 2x2 for O).
## Rotation states: 0 = spawn, 1 = R (turned clockwise once), 2, 3 = L.

enum { I, J, L, O, S, T, Z }

const NAMES := ["I", "J", "L", "O", "S", "T", "Z"]

## Spawn shapes as drawn (top row first), one string per row.
const SHAPES := {
	I: ["....", "XXXX", "....", "...."],
	J: ["X..", "XXX", "..."],
	L: ["..X", "XXX", "..."],
	O: ["XX", "XX"],
	S: [".XX", "XX.", "..."],
	T: [".X.", "XXX", "..."],
	Z: ["XX.", ".XX", "..."],
}

## Colours: Frame Blocks' own palette. Deliberately not the usual falling-block colours
## (no piece has the colour other games give it); all bright against the dark well, so
## each still reads at full contrast in the weak eye.
const COLORS := {
	I: Color(1.0, 0.42, 0.62),
	J: Color(0.62, 0.9, 0.28),
	L: Color(0.22, 0.82, 0.72),
	O: Color(1.0, 0.5, 0.36),
	S: Color(0.4, 0.66, 1.0),
	T: Color(1.0, 0.8, 0.3),
	Z: Color(0.78, 0.6, 1.0),
}

## SRS kicks (y up), tried in order. Key: from_state * 4 + to_state.
const KICKS_JLSTZ := {
	0 * 4 + 1: [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],
	1 * 4 + 0: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],
	1 * 4 + 2: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, -1), Vector2i(0, 2), Vector2i(1, 2)],
	2 * 4 + 1: [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, 1), Vector2i(0, -2), Vector2i(-1, -2)],
	2 * 4 + 3: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],
	3 * 4 + 2: [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],
	3 * 4 + 0: [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(-1, -1), Vector2i(0, 2), Vector2i(-1, 2)],
	0 * 4 + 3: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, -2), Vector2i(1, -2)],
}

const KICKS_I := {
	0 * 4 + 1: [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, 2)],
	1 * 4 + 0: [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, 1), Vector2i(-1, -2)],
	1 * 4 + 2: [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, 2), Vector2i(2, -1)],
	2 * 4 + 1: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, -2), Vector2i(-2, 1)],
	2 * 4 + 3: [Vector2i(0, 0), Vector2i(2, 0), Vector2i(-1, 0), Vector2i(2, 1), Vector2i(-1, -2)],
	3 * 4 + 2: [Vector2i(0, 0), Vector2i(-2, 0), Vector2i(1, 0), Vector2i(-2, -1), Vector2i(1, 2)],
	3 * 4 + 0: [Vector2i(0, 0), Vector2i(1, 0), Vector2i(-2, 0), Vector2i(1, -2), Vector2i(-2, 1)],
	0 * 4 + 3: [Vector2i(0, 0), Vector2i(-1, 0), Vector2i(2, 0), Vector2i(-1, 2), Vector2i(2, -1)],
}

## T's four diagonal corners in its 3x3 box (y up), and for each rotation state the two
## "front" corners (on the side the T's point faces). Used for T-spin detection.
const T_CORNERS := [Vector2i(0, 2), Vector2i(2, 2), Vector2i(2, 0), Vector2i(0, 0)]
const T_FRONT := [[0, 1], [1, 2], [2, 3], [3, 0]]

static var _cells_cache := {}


## Cells (relative to the box's bottom-left, y up) of piece `type` in rotation `rot`.
static func cells(type: int, rot: int) -> Array[Vector2i]:
	var key := type * 4 + rot
	if _cells_cache.has(key):
		return _cells_cache[key]
	var rows: Array = SHAPES[type]
	var n := rows.size()
	var out: Array[Vector2i] = []
	for yd in n:  # row as drawn, 0 = top
		for x in n:
			if rows[yd][x] == "X":
				# Rotate clockwise `rot` times in drawn (y down) coordinates: (x, y) -> (n-1-y, x).
				var p := Vector2i(x, yd)
				for i in rot:
					p = Vector2i(n - 1 - p.y, p.x)
				out.append(Vector2i(p.x, n - 1 - p.y))  # to y up
	_cells_cache[key] = out
	return out


static func box_size(type: int) -> int:
	return SHAPES[type].size()


static func kicks(type: int, from_rot: int, to_rot: int) -> Array:
	if type == O:
		return [Vector2i.ZERO]
	var table := KICKS_I if type == I else KICKS_JLSTZ
	return table[from_rot * 4 + to_rot]
