class_name GameRules
extends RefCounted
## The game itself, with no drawing or input devices: call step(delta, input) once a frame.
##
## Timings follow the common conventions for falling-block games (Hard Drop wiki):
## 7-bag randomiser, SRS rotation with wall kicks, 0.5 s lock delay with up to 15 move
## resets (the count starts again when the piece reaches a new lowest row), gravity
## (0.8 - (level - 1) * 0.007) ^ (level - 1) seconds per row, soft drop 20x gravity,
## a new level every 10 lines, the usual scoring (T-spins, back-to-back, combos).
##
## Modes: MARATHON (endless, speeds up every 10 lines from start_level), SPRINT (clear
## SPRINT_LINES as fast as possible), ULTRA (best score in ULTRA_TIME seconds), ZEN (the
## speed stays at start_level and topping out clears the board instead of ending).

signal spawned
signal locked
signal lines_cleared(rows: Array, lines: int, kind: String)
signal game_over

const COLS := 10
const ROWS := 40          # rows above VISIBLE_ROWS are the buffer pieces spawn into
const VISIBLE_ROWS := 20
const NEXT_COUNT := 5

enum State { PLAYING, CLEARING, OVER }
enum Mode { MARATHON, SPRINT, ULTRA, ZEN }
const MODE_NAMES := ["Marathon", "Sprint 40", "Ultra 2 min", "Zen"]
const SPRINT_LINES := 40
const ULTRA_TIME := 120.0

# Handling, in seconds (tetrs-style defaults; settings can change them).
var das := 0.167
var arr := 0.033
var soft_drop_factor := 20.0
var lock_delay := 0.5
var max_lock_resets := 15
var line_clear_delay := 0.25
var start_level := 1
var max_level := 20
var mode := Mode.MARATHON

var state := State.PLAYING
## Board cells: 0 empty, otherwise piece type + 1. Index x + y * COLS.
var board := PackedInt32Array()

var piece := -1
var rot := 0
var pos := Vector2i.ZERO
var hold_piece := -1
var hold_used := false
var queue: Array[int] = []

var score := 0
var lines := 0
var level := 1
var combo := -1
var back_to_back := false
var clearing_rows: Array[int] = []
var last_clear := ""      # "Single", "T-Spin Double", ... for the HUD
var time := 0.0           # seconds played this game (sprint clock, ultra countdown)
var completed := false    # the game ended by reaching its goal (sprint lines, ultra time)
var zen_resets := 0       # zen: times the board was cleared after topping out

var _rng := RandomNumberGenerator.new()
var _bag: Array[int] = []
var _gravity_timer := 0.0
var _lock_timer := 0.0
var _lock_resets := 0
var _lowest_y := 0
var _clear_timer := 0.0
var _das_dir := 0         # -1 left, 1 right, 0 none
var _das_timer := 0.0
var _arr_timer := 0.0
var _prev_left := false
var _prev_right := false
var _last_was_rotation := false
var _last_kick := 0


func _init(seed_value: int = -1) -> void:
	if seed_value >= 0:
		_rng.seed = seed_value
	else:
		_rng.randomize()


func start() -> void:
	board.resize(COLS * ROWS)
	board.fill(0)
	score = 0
	lines = 0
	level = start_level
	combo = -1
	back_to_back = false
	hold_piece = -1
	hold_used = false
	last_clear = ""
	time = 0.0
	completed = false
	zen_resets = 0
	_bag.clear()
	queue.clear()
	while queue.size() < NEXT_COUNT:
		queue.append(_from_bag())
	state = State.PLAYING
	_spawn(_take_next())


## Seconds per row at the current level.
func gravity_interval() -> float:
	var l := float(level - 1)
	return pow(0.8 - l * 0.007, l)


func cell(x: int, y: int) -> int:
	return board[x + y * COLS]


func piece_cells(p_pos: Vector2i = pos, p_rot: int = rot) -> Array[Vector2i]:
	var out: Array[Vector2i] = []
	for c in PieceData.cells(piece, p_rot):
		out.append(p_pos + c)
	return out


## Where the piece would land with a hard drop.
func ghost_pos() -> Vector2i:
	var p := pos
	while _fits(p + Vector2i(0, -1), rot):
		p.y -= 1
	return p


func step(delta: float, input: GameInput) -> void:
	if state != State.OVER:
		time += delta
		if mode == Mode.ULTRA and time >= ULTRA_TIME:
			time = ULTRA_TIME
			_end(true)
			return
	match state:
		State.OVER:
			return
		State.CLEARING:
			_clear_timer -= delta
			if _clear_timer <= 0.0:
				_remove_rows()
				_spawn(_take_next())
			_track_held(input)
			return

	if input.hold and not hold_used:
		_do_hold()
		if state != State.PLAYING:
			return
	if input.rotate_cw:
		_rotate(1)
	if input.rotate_ccw:
		_rotate(-1)
	if input.hard_drop:
		var dropped := 0
		while _fits(pos + Vector2i(0, -1), rot):
			pos.y -= 1
			dropped += 1
		if dropped > 0:
			_last_was_rotation = false
		score += dropped * 2
		_lock()
		_track_held(input)
		return

	_horizontal(delta, input)
	_gravity(delta, input.soft_drop)
	_lock_check(delta)
	_track_held(input)


# --- movement -------------------------------------------------------------------------

func _fits(p_pos: Vector2i, p_rot: int) -> bool:
	for c in PieceData.cells(piece, p_rot):
		var q := p_pos + c
		if q.x < 0 or q.x >= COLS or q.y < 0 or q.y >= ROWS:
			return false
		if board[q.x + q.y * COLS] != 0:
			return false
	return true


func _on_ground() -> bool:
	return not _fits(pos + Vector2i(0, -1), rot)


func _shift(dx: int) -> bool:
	if _fits(pos + Vector2i(dx, 0), rot):
		pos.x += dx
		_last_was_rotation = false
		_moved()
		return true
	return false


func _rotate(dir: int) -> void:
	if piece == PieceData.O:
		return  # O never moves when rotated
	var to := (rot + dir + 4) % 4
	var tests := PieceData.kicks(piece, rot, to)
	for i in tests.size():
		var p: Vector2i = pos + tests[i]
		if _fits(p, to):
			pos = p
			rot = to
			_last_was_rotation = true
			_last_kick = i
			_moved()
			return


## A successful move or rotation: resets the lock timer (up to max_lock_resets times).
func _moved() -> void:
	if pos.y < _lowest_y:
		_lowest_y = pos.y
		_lock_resets = 0
	if _lock_resets < max_lock_resets:
		_lock_timer = 0.0
		_lock_resets += 1


func _horizontal(delta: float, input: GameInput) -> void:
	# The most recently pressed direction wins while both are held.
	var pressed_left := input.left and not _prev_left
	var pressed_right := input.right and not _prev_right
	if pressed_left:
		_das_dir = -1
	elif pressed_right:
		_das_dir = 1
	elif _das_dir == -1 and not input.left:
		_das_dir = 1 if input.right else 0
	elif _das_dir == 1 and not input.right:
		_das_dir = -1 if input.left else 0
	else:
		# Still holding the same direction: auto-repeat after DAS, every ARR.
		if _das_dir != 0:
			_das_timer += delta
			if _das_timer >= das:
				if arr <= 0.0:
					while _shift(_das_dir):
						pass
				else:
					_arr_timer += delta
					while _arr_timer >= arr:
						_arr_timer -= arr
						if not _shift(_das_dir):
							_arr_timer = 0.0
							break
		return
	# A new direction: move once now and start the DAS timer.
	_das_timer = 0.0
	_arr_timer = 0.0
	if _das_dir != 0:
		_shift(_das_dir)


func _track_held(input: GameInput) -> void:
	_prev_left = input.left
	_prev_right = input.right


func _gravity(delta: float, soft: bool) -> void:
	if _on_ground():
		_gravity_timer = 0.0
		return
	var interval := gravity_interval()
	if soft:
		interval /= soft_drop_factor
	_gravity_timer += delta
	while _gravity_timer >= interval:
		_gravity_timer -= interval
		if _fits(pos + Vector2i(0, -1), rot):
			pos.y -= 1
			_last_was_rotation = false
			if pos.y < _lowest_y:
				_lowest_y = pos.y
				_lock_resets = 0
			if soft:
				score += 1
		else:
			_gravity_timer = 0.0
			break


func _lock_check(delta: float) -> void:
	if not _on_ground():
		_lock_timer = 0.0
		return
	_lock_timer += delta
	if _lock_timer >= lock_delay or _lock_resets >= max_lock_resets:
		_lock()


# --- spawning, holding, locking -------------------------------------------------------

func _from_bag() -> int:
	if _bag.is_empty():
		_bag = [0, 1, 2, 3, 4, 5, 6]
		# Fisher-Yates with our own RNG, so a seed gives the same sequence.
		for i in range(_bag.size() - 1, 0, -1):
			var j := _rng.randi_range(0, i)
			var t := _bag[i]
			_bag[i] = _bag[j]
			_bag[j] = t
	return _bag.pop_front()


func _take_next() -> int:
	var t: int = queue.pop_front()
	queue.append(_from_bag())
	return t


func _spawn(type: int) -> void:
	piece = type
	rot = 0
	var n := PieceData.box_size(type)
	# Usual spawn: the piece's lowest filled row in row 20 (the first row above the
	# visible well), centred, left of centre for odd widths.
	var x := 4 if type == PieceData.O else 3
	var bottom_filled := 0  # drawn row index (0 = top) of the last filled row
	for yd in n:
		if "X" in PieceData.SHAPES[type][yd]:
			bottom_filled = yd
	pos = Vector2i(x, VISIBLE_ROWS - (n - 1 - bottom_filled))
	_gravity_timer = 0.0
	_lock_timer = 0.0
	_lock_resets = 0
	_last_was_rotation = false
	_last_kick = 0
	if not _fits(pos, rot):
		_end()
		return
	# Convention: the piece drops one row straight away if it can.
	if _fits(pos + Vector2i(0, -1), rot):
		pos.y -= 1
	_lowest_y = pos.y
	spawned.emit()


func _do_hold() -> void:
	hold_used = true
	var current := piece
	if hold_piece < 0:
		hold_piece = current
		_spawn(_take_next())
	else:
		var t := hold_piece
		hold_piece = current
		_spawn(t)


func _lock() -> void:
	var cells := piece_cells()
	var all_above := true
	for c in cells:
		board[c.x + c.y * COLS] = piece + 1
		if c.y < VISIBLE_ROWS:
			all_above = false
	var spin := _t_spin_kind()
	hold_used = false
	locked.emit()

	var full: Array[int] = []
	for y in ROWS:
		var row_full := true
		for x in COLS:
			if board[x + y * COLS] == 0:
				row_full = false
				break
		if row_full:
			full.append(y)
	_score_clear(full.size(), spin)

	if all_above and full.is_empty():
		_end()  # lock out: the piece locked wholly above the visible well
		return
	if full.is_empty():
		_spawn(_take_next())
	else:
		clearing_rows = full
		lines_cleared.emit(full, full.size(), last_clear)
		if mode == Mode.SPRINT and lines >= SPRINT_LINES:
			_remove_rows()
			piece = -1
			_end(true)   # sprint done: the clock stops on the last line
		elif line_clear_delay > 0.0:
			state = State.CLEARING
			_clear_timer = line_clear_delay
			piece = -1
		else:
			_remove_rows()
			_spawn(_take_next())


func _remove_rows() -> void:
	state = State.PLAYING
	var rows := clearing_rows.duplicate()
	rows.reverse()  # highest first, so lower indices stay valid
	for y in rows:
		for yy in range(y, ROWS - 1):
			for x in COLS:
				board[x + yy * COLS] = board[x + (yy + 1) * COLS]
		for x in COLS:
			board[x + (ROWS - 1) * COLS] = 0
	clearing_rows.clear()


## The game ends: `complete` when its goal was reached (sprint, ultra), else a top out.
## In zen a top out clears the board and play goes on.
func _end(complete := false) -> void:
	if mode == Mode.ZEN and not complete:
		zen_resets += 1
		board.fill(0)
		hold_used = false
		state = State.PLAYING
		locked.emit()   # redraw the (now empty) stack
		_spawn(_take_next())
		return
	completed = complete
	state = State.OVER
	game_over.emit()


# --- scoring --------------------------------------------------------------------------

## "" (no T-spin), "mini" or "full", from the 3-corner rule.
func _t_spin_kind() -> String:
	if piece != PieceData.T or not _last_was_rotation:
		return ""
	var occupied := []
	for c in PieceData.T_CORNERS:
		var q: Vector2i = pos + c
		var filled := q.x < 0 or q.x >= COLS or q.y < 0 or board[q.x + q.y * COLS] != 0
		occupied.append(filled)
	var count := occupied.count(true)
	if count < 3:
		return ""
	var front: Array = PieceData.T_FRONT[rot]
	if (occupied[front[0]] and occupied[front[1]]) or _last_kick == 4:
		return "full"
	return "mini"


func _score_clear(n: int, spin: String) -> void:
	var base := 0
	var label := ""
	match spin:
		"full":
			base = [400, 800, 1200, 1600][n]
			label = "T-Spin" + ["", " Single", " Double", " Triple"][n]
		"mini":
			base = [100, 200, 400, 400][n]
			label = "Mini T-Spin" + ["", " Single", " Double", " Double"][n]
		_:
			base = [0, 100, 300, 500, 800][n]
			label = ["", "Single", "Double", "Triple", "Quad"][n]

	if n > 0:
		var difficult := n == 4 or spin != ""
		if difficult and back_to_back:
			base = int(base * 1.5)
			label = "Back-to-Back " + label
		back_to_back = difficult
		combo += 1
		score += 50 * combo * level
	else:
		combo = -1
	score += base * level
	if label != "":
		last_clear = label

	lines += n
	if mode != Mode.ZEN:
		level = mini(start_level + int(lines / 10.0), max_level)
