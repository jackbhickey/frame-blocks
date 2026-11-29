class_name UI
extends RefCounted
## Shared look for the menus and screens (both eyes see them). They are built from the
## game's own pieces: a backboard framed like the well (open at the top), rows as solid
## blocks, the selected row lit in a piece colour, the title spelt in blocks, and the
## controller buttons drawn as little lettered blocks. Text is a system font
## (Bahnschrift on Windows, else Noto / DejaVu / the default).

const BLOCK_SHADER := preload("res://shaders/ui_block.gdshader")
const PX := 0.00045            # metres per font pixel: 40 px text is 18 mm tall

const BACK := Color(0.10, 0.10, 0.13)          # the backboard (the well's back panel colour)
const FRAME := Color(0.6, 0.6, 0.7)            # the well's frame
const SLAB := Color(0.16, 0.17, 0.21)          # an unselected row
const STRIPE := Color(0.125, 0.13, 0.165)
const TEXT := Color(0.94, 0.95, 0.98)
const DIM := Color(0.62, 0.64, 0.71)
const FAINT := Color(0.45, 0.47, 0.53)
const INK := Color(0.05, 0.05, 0.07)           # text on a lit (coloured) block
const GOOD := Color(0.35, 0.9, 0.35)
const WARN := Color(1.0, 0.6, 0.15)
const ACCENT := Color(0.25, 0.85, 0.95)
## Piece colours (PieceData.COLORS order: I J L O S T Z).
const PIECES := [Color(1.0, 0.42, 0.62), Color(0.62, 0.9, 0.28), Color(0.22, 0.82, 0.72),
	Color(1.0, 0.5, 0.36), Color(0.4, 0.66, 1.0), Color(1.0, 0.8, 0.3), Color(0.78, 0.6, 1.0)]

static var _font: Font


static func font() -> Font:
	if _font == null:
		var f := SystemFont.new()
		f.font_names = PackedStringArray(["Bahnschrift", "DIN Alternate", "Noto Sans", "DejaVu Sans", "Arial"])
		f.font_weight = 600
		_font = f
	return _font


static func text(parent: Node, s: String, font_size: int, color: Color, pos: Vector3,
		h := HORIZONTAL_ALIGNMENT_LEFT, v := VERTICAL_ALIGNMENT_CENTER) -> Label3D:
	var l := Label3D.new()
	l.font = font()
	l.text = s
	l.font_size = font_size
	l.pixel_size = PX
	l.outline_size = 0
	l.modulate = color
	l.horizontal_alignment = h
	l.vertical_alignment = v
	l.position = pos
	l.double_sided = false
	l.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(l)
	return l


static func text_width(l: Label3D) -> float:
	return l.font.get_string_size(l.text, HORIZONTAL_ALIGNMENT_LEFT, -1, l.font_size).x * l.pixel_size


static func block_material(size: Vector3, color := Color.WHITE) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = BLOCK_SHADER
	m.set_shader_parameter("albedo", color)
	m.set_shader_parameter("half_size", size / 2.0)
	m.set_shader_parameter("bevel", clampf(minf(size.x, size.y) * 0.12, 0.0008, 0.003))
	return m


## One solid block `size` centred at `pos`.
static func slab(parent: Node, size: Vector3, pos: Vector3, color: Color) -> MeshInstance3D:
	var box := BoxMesh.new()
	box.size = size
	var mi := MeshInstance3D.new()
	mi.mesh = box
	mi.material_override = block_material(size, color)
	mi.position = pos
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mi)
	return mi


static func set_color(mi: MeshInstance3D, color: Color) -> void:
	(mi.material_override as ShaderMaterial).set_shader_parameter("albedo", color)


## Cubes of edge `size` at `cells` (positions), one colour each.
static func cubes(parent: Node, cells: Array, colors: Array, size: float) -> MultiMeshInstance3D:
	var box := BoxMesh.new()
	box.size = Vector3.ONE * size * 0.9
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = true
	mm.mesh = box
	mm.instance_count = cells.size()
	for i in cells.size():
		mm.set_instance_transform(i, Transform3D(Basis(), cells[i]))
		mm.set_instance_color(i, colors[i])
	var mmi := MultiMeshInstance3D.new()
	mmi.multimesh = mm
	mmi.material_override = block_material(box.size)
	mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(mmi)
	return mmi


## A backboard `w` x `h` centred on the origin, framed like the well: bars at the sides
## and the bottom, open at the top.
static func frame(parent: Node, w: float, h: float) -> void:
	var t := 0.009
	slab(parent, Vector3(w, h, 0.006), Vector3(0, 0, -0.012), BACK)
	for side in [-1, 1]:
		slab(parent, Vector3(t, h + t, 0.02), Vector3(side * (w + t) / 2.0, -t / 2.0, -0.004), FRAME)
	slab(parent, Vector3(w + 2 * t, t, 0.02), Vector3(0, -h / 2.0 - t / 2.0, -0.004), FRAME)


## A flat rectangle (table stripes, thin rules). Opaque.
static func panel(parent: Node, size: Vector2, pos: Vector3, color: Color) -> MeshInstance3D:
	# A very thin block (opaque, so text in front of it always sorts right), no bevel.
	var mi := slab(parent, Vector3(size.x, size.y, 0.0005), pos, color)
	(mi.material_override as ShaderMaterial).set_shader_parameter("bevel", 0.0)
	return mi


## A controller button as a little block with its letter on the front.
static func button(parent: Node, letter: String, pos: Vector3, color: Color, d := 0.022) -> void:
	slab(parent, Vector3(d, d, 0.008), pos, color)
	text(parent, letter, 32, INK, pos + Vector3(0, 0.0005, 0.0045), HORIZONTAL_ALIGNMENT_CENTER)


## A row of button hints: [["A", "select"], ["B", "back"], ["stick", "move"]] from `pos`.
static func hints(parent: Node, pairs: Array, pos: Vector3) -> void:
	var x := pos.x
	for p in pairs:
		var w := 0.022
		if p[0] == "A" or p[0] == "B":
			button(parent, p[0], Vector3(x + w / 2.0, pos.y, pos.z), GOOD if p[0] == "A" else Color(1.0, 0.36, 0.36))
		else:
			var k := text(parent, p[0], 30, TEXT, Vector3(x, pos.y, pos.z))
			w = text_width(k)
		var t := text(parent, p[1], 30, DIM, Vector3(x + w + 0.008, pos.y, pos.z))
		x += w + 0.008 + text_width(t) + 0.028


static func clear(node: Node) -> void:
	for c in node.get_children():
		node.remove_child(c)
		c.queue_free()


# --- the title in blocks ----------------------------------------------------------------

const GLYPHS := {
	"F": ["###", "#..", "##.", "#..", "#.."],
	"R": ["##.", "#.#", "##.", "#.#", "#.#"],
	"A": [".#.", "#.#", "###", "#.#", "#.#"],
	"M": ["#...#", "##.##", "#.#.#", "#...#", "#...#"],
	"E": ["###", "#..", "##.", "#..", "###"],
	"B": ["##.", "#.#", "##.", "#.#", "##."],
	"L": ["#..", "#..", "#..", "#..", "###"],
	"O": ["###", "#.#", "#.#", "#.#", "###"],
	"C": ["###", "#..", "#..", "#..", "###"],
	"K": ["#.#", "#.#", "##.", "#.#", "#.#"],
	"S": ["###", "#..", "###", "..#", "###"],
}


## Cell positions and colours spelling `lines` in block letters, centred on x = 0 with the
## top line's top at y = 0; each letter a piece colour. Returns {"cells", "colors"}.
static func block_text(lines: Array, cell: float) -> Dictionary:
	var cells := []
	var colors := []
	var n := 0
	for li in lines.size():
		var word: String = lines[li]
		var width := 0
		for ch in word:
			width += GLYPHS[ch][0].length() + 1
		width -= 1
		var x0 := -width / 2.0 + 0.5
		for ch in word:
			var g: Array = GLYPHS[ch]
			var color: Color = PIECES[n % PIECES.size()]
			n += 1
			for r in g.size():
				for c in g[r].length():
					if g[r][c] == "#":
						cells.append(Vector3((x0 + c) * cell, -(li * 6 + r + 0.5) * cell, 0))
						colors.append(color)
			x0 += g[0].length() + 1
	return {"cells": cells, "colors": colors}
