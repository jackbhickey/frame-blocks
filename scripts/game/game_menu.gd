class_name GameMenu
extends Node3D
## A list menu built from the game's blocks (both eyes), used for the start screen and the
## pause menu. It stands on a backboard framed like the well. Every row is a solid block;
## the selected one lights up in a piece colour and slides out towards you, with a small
## T piece beside it pointing at it. The start screen's title is spelt in blocks that drop
## into place when it opens.
## The stick (or d-pad) moves up / down and changes a choice left / right, A picks, B
## closes (when `closable`).
##
## items: [{"id", "label", "hint": "...",
##          "choices": [...], "index": n, "hints": [...] (one hint per choice, optional),
##          "tag": "...", "tag_warn": bool (small note at the row's right)},
##         {"header": "EYES"} (a section heading; the cursor skips it)]
## opts: {"logo": true (the block title instead of `title`), "subtitle": "...",
##        "status": [{"text", "warn"}], "cursor": id, "closable": bool}
## The origin is the backboard's centre. handle() returns a picked action's id, "close",
## "changed:<id>" or "".

const WIDTH := 0.6
const PAD := 0.03
const ROW := 0.035
const SLAB_H := 0.0285
const HEAD := 0.028
const STATUS_LINE := 0.028
const OUT := 0.012                 # how far the selected row slides out
const LOGO_CELL := 0.0102
const CURSOR_CELL := 0.0085
## The T piece pointing right (cells x, y).
const CURSOR_SHAPE := [Vector2(0, 1), Vector2(0, 0), Vector2(0, -1), Vector2(1, 0)]

var items: Array = []
var cursor := 0
var title := ""
var closable := true

var _content: Node3D
var _rows: Array = []        # per item: {"y", "slab", "label", "value", "tag", "color"} (headers: {})
var _cursor: Node3D
var _cursor_mm: MultiMeshInstance3D
var _hint: Label3D
var _prev := {}
var _time := 0.0
var _logo: MultiMeshInstance3D
var _logo_cells: Array = []
var _logo_t := 0.0


func _ready() -> void:
	visible = false


func open(p_title: String, p_items: Array, opts := {}) -> void:
	title = p_title
	items = p_items
	closable = opts.get("closable", true)
	_prev = {"up": true, "down": true, "left": true, "right": true}   # no repeat of the press that opened it
	cursor = -1
	for i in items.size():
		if items[i].get("id", "") == opts.get("cursor", "") and not items[i].has("header"):
			cursor = i
	if cursor < 0:
		cursor = 0
		_move(0)
	_build(opts)
	visible = true
	_refresh(true)


func close() -> void:
	visible = false


func choice(id: String) -> Variant:
	for it in items:
		if it.get("id", "") == id and it.has("choices"):
			return it.choices[it.index]
	return null


func handle(input: GameInput) -> String:
	var up := _edge("up", input.hard_drop_held)
	var down := _edge("down", input.soft_drop)
	var left := _edge("left", input.left)
	var right := _edge("right", input.right)
	if input.rotate_ccw and closable:
		return "close"
	if up or down:
		_move(1 if down else -1)
		_refresh()
	var it: Dictionary = items[cursor]
	if (left or right) and it.has("choices"):
		it.index = wrapi(it.index + (1 if right else -1), 0, it.choices.size())
		_refresh()
		return "changed:" + it.id
	if input.rotate_cw and not it.has("choices"):
		return it.id
	return ""


func _move(d: int) -> void:
	var n := items.size()
	if d == 0:
		d = 1
		cursor -= 1
	for i in n:
		cursor = wrapi(cursor + d, 0, n)
		if not items[cursor].has("header"):
			return


func _edge(key: String, held: bool) -> bool:
	var was: bool = _prev.get(key, false)
	_prev[key] = held
	return held and not was


# --- drawing --------------------------------------------------------------------------

func _build(opts: Dictionary) -> void:
	UI.clear(self)
	_rows = []
	_logo = null
	_content = Node3D.new()
	add_child(_content)
	var left := -WIDTH / 2.0 + PAD
	var right := WIDTH / 2.0 - PAD
	var slab_left := left + 0.03         # room for the cursor piece
	var z := 0.0
	var y := -PAD

	# Title: spelt in blocks on the start screen, else text over a strip of piece colours.
	if opts.get("logo", false):
		var bt := UI.block_text(["FRAME", "BLOCKS"], LOGO_CELL)
		_logo_cells = bt.cells
		_logo = UI.cubes(_content, bt.cells, bt.colors, LOGO_CELL)
		_logo.position = Vector3(0, y, 0.004)
		_logo_t = 0.0
		y -= 11 * LOGO_CELL + 0.016
	else:
		UI.text(_content, title, 64, UI.TEXT, Vector3(left, y - 0.022, z + 0.001))
		y -= 0.05
		var strip := []
		var cols := []
		for i in 7:
			strip.append(Vector3(left + (i + 0.5) * 0.009, 0, 0))
			cols.append(UI.PIECES[i])
		UI.cubes(_content, strip, cols, 0.009).position = Vector3(0, y, 0.004)
		y -= 0.016
	if opts.has("subtitle"):
		UI.text(_content, opts.subtitle, 30, UI.DIM, Vector3(left if not opts.get("logo", false) else 0.0, y - 0.012, z),
			HORIZONTAL_ALIGNMENT_LEFT if not opts.get("logo", false) else HORIZONTAL_ALIGNMENT_CENTER)
		y -= 0.034

	# Status lines, each after a little block: amber for a warning.
	for s in opts.get("status", []):
		var warn: bool = s.get("warn", false)
		var yc := y - STATUS_LINE / 2.0
		UI.slab(_content, Vector3(0.011, 0.011, 0.008), Vector3(left + 0.0055, yc, 0.004),
			UI.WARN if warn else UI.FAINT)
		UI.text(_content, s.text, 30, UI.WARN.lightened(0.25) if warn else UI.TEXT, Vector3(left + 0.02, yc, z))
		y -= STATUS_LINE
	if not opts.get("status", []).is_empty():
		y -= 0.012

	# Rows.
	var n := 0
	for it in items:
		if it.has("header"):
			y -= 0.004
			UI.text(_content, it.header, 26, UI.FAINT, Vector3(slab_left, y - HEAD / 2.0, z))
			y -= HEAD
			_rows.append({})
			continue
		var yc := y - ROW / 2.0
		var w := right - slab_left
		var row := {"y": yc, "color": UI.PIECES[n % UI.PIECES.size()]}
		n += 1
		row.slab = UI.slab(_content, Vector3(w, SLAB_H, 0.012), Vector3(slab_left + w / 2.0, yc, 0), UI.SLAB)
		row.label = UI.text(row.slab, it.label, 38, UI.TEXT, Vector3(-w / 2.0 + 0.014, 0.0005, 0.0065))
		if it.has("choices"):
			row.value = UI.text(row.slab, "", 38, UI.TEXT, Vector3(w / 2.0 - 0.014, 0.0005, 0.0065), HORIZONTAL_ALIGNMENT_RIGHT)
		elif it.get("tag", "") != "":
			row.tag = UI.text(row.slab, it.tag, 28, UI.WARN if it.get("tag_warn", false) else UI.DIM,
				Vector3(w / 2.0 - 0.014, 0.0005, 0.0065), HORIZONTAL_ALIGNMENT_RIGHT)
		_rows.append(row)
		y -= ROW

	# The cursor: a T piece left of the selected row, pointing at it.
	_cursor = Node3D.new()
	_content.add_child(_cursor)
	var cells := []
	var cols := []
	for c in CURSOR_SHAPE:
		cells.append(Vector3(c.x * CURSOR_CELL, c.y * CURSOR_CELL, 0))
		cols.append(Color.WHITE)
	_cursor_mm = UI.cubes(_cursor, cells, cols, CURSOR_CELL)
	_cursor.position = Vector3(left + 0.006, 0, 0.004)

	# Hint (two lines) and the buttons.
	y -= 0.01
	_hint = UI.text(_content, "", 30, UI.DIM, Vector3(left, y, z), HORIZONTAL_ALIGNMENT_LEFT, VERTICAL_ALIGNMENT_TOP)
	_hint.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_hint.width = (WIDTH - 2 * PAD) / UI.PX
	y -= 0.06
	var pairs := [["A", "select"]]
	if closable:
		pairs.append(["B", "back"])
	pairs.append(["stick", "move"])
	UI.hints(_content, pairs, Vector3(left, y - 0.011, z + 0.002))
	y -= 0.022 + PAD

	var height := -y
	_content.position.y = height / 2.0
	UI.frame(self, WIDTH, height)


func _refresh(snap := false) -> void:
	for i in items.size():
		var row: Dictionary = _rows[i]
		if row.is_empty():
			continue
		var it: Dictionary = items[i]
		var sel := i == cursor
		UI.set_color(row.slab, row.color if sel else UI.SLAB)
		row.label.modulate = UI.INK if sel else UI.TEXT
		if row.has("value"):
			var v := str(it.choices[it.index])
			row.value.text = ("‹  %s  ›" % v) if sel else v
			row.value.modulate = UI.INK if sel else UI.DIM
		if row.has("tag"):
			row.tag.modulate = UI.INK if sel else (UI.WARN if it.get("tag_warn", false) else UI.DIM)
	var it: Dictionary = items[cursor]
	var hint: String = it.get("hint", "")
	if it.has("hints"):
		hint = it.hints[it.index]
	_hint.text = hint
	var mm := _cursor_mm.multimesh
	for i in mm.instance_count:
		mm.set_instance_color(i, _rows[cursor].color)
	if snap:
		_cursor.position.y = _rows[cursor].y
		for i in _rows.size():
			if not _rows[i].is_empty():
				_rows[i].slab.position.z = OUT if i == cursor else 0.0


func _process(delta: float) -> void:
	if not visible or _rows.is_empty():
		return
	_time += delta
	var k := 1.0 - exp(-delta * 18.0)
	_cursor.position.y = lerpf(_cursor.position.y, _rows[cursor].y, k)
	_cursor.position.x = -WIDTH / 2.0 + PAD + 0.006 + sin(_time * 5.0) * 0.0025
	for i in _rows.size():
		var row: Dictionary = _rows[i]
		if not row.is_empty():
			row.slab.position.z = lerpf(row.slab.position.z, OUT if i == cursor else 0.0, k)
	if _logo and _logo_t < 2.0:
		_drop_logo(delta)


## The title's blocks fall into place column by column when the start screen opens.
func _drop_logo(delta: float) -> void:
	_logo_t += delta
	var mm := _logo.multimesh
	for i in _logo_cells.size():
		var p: Vector3 = _logo_cells[i]
		var start := 0.03 * (p.x / LOGO_CELL + 12.0) + 0.01 * (-p.y / LOGO_CELL)
		var t := clampf((_logo_t - start * 0.5) / 0.35, 0.0, 1.0)
		var fall := (1.0 - t * t) * 0.12                   # speeds up as it falls, like a dropped piece
		mm.set_instance_transform(i, Transform3D(Basis(), p + Vector3(0, fall, 0)))
