extends SceneTree
## Headless checks of GameRules. Run:
##   godot --headless --path . --script res://tests/test_rules.gd
## Exit code 0 when everything passes.

var failures := 0


func _init() -> void:
	test_bag()
	test_spawn()
	test_gravity()
	test_lock_delay()
	test_das()
	test_line_clear()
	test_t_spin_double()
	test_kick_cells()
	test_modes()
	print("FAILED: %d" % failures if failures else "ALL PASSED")
	quit(1 if failures else 0)


func check(cond: bool, what: String) -> void:
	if cond:
		print("  ok   ", what)
	else:
		print("  FAIL ", what)
		failures += 1


func fresh() -> GameRules:
	var r := GameRules.new(1234)
	r.line_clear_delay = 0.0
	r.start()
	return r


func idle() -> GameInput:
	return GameInput.new()


## Puts piece `type` back at its spawn position on an empty board.
func with_piece(r: GameRules, type: int) -> void:
	r.board.fill(0)
	r._spawn(type)


func test_bag() -> void:
	print("bag")
	var r := GameRules.new(7)
	for bag in 3:
		var seen := {}
		for i in 7:
			seen[r._from_bag()] = true
		check(seen.size() == 7, "bag %d holds all seven pieces" % bag)


func test_spawn() -> void:
	print("spawn")
	var r := fresh()
	with_piece(r, PieceData.T)
	var cells := r.piece_cells()
	cells.sort()
	check(cells == [Vector2i(3, 19), Vector2i(4, 19), Vector2i(4, 20), Vector2i(5, 19)],
		"T spawns in columns 3-5 and drops into row 19 at once (%s)" % [cells])
	with_piece(r, PieceData.I)
	cells = r.piece_cells()
	cells.sort()
	check(cells == [Vector2i(3, 19), Vector2i(4, 19), Vector2i(5, 19), Vector2i(6, 19)],
		"I spawns flat in columns 3-6, row 19 (%s)" % [cells])
	with_piece(r, PieceData.O)
	cells = r.piece_cells()
	cells.sort()
	check(cells == [Vector2i(4, 19), Vector2i(4, 20), Vector2i(5, 19), Vector2i(5, 20)],
		"O spawns in columns 4-5 (%s)" % [cells])


func test_gravity() -> void:
	print("gravity")
	var r := fresh()
	check(is_equal_approx(r.gravity_interval(), 1.0), "level 1: 1 s per row")
	r.level = 10
	check(absf(r.gravity_interval() - 0.0641) < 0.0005, "level 10: about 0.064 s per row")
	r.level = 1
	with_piece(r, PieceData.T)
	var y := r.pos.y
	r.step(0.99, idle())
	check(r.pos.y == y, "no drop before 1 s")
	r.step(0.02, idle())
	check(r.pos.y == y - 1, "one row after 1 s")
	var soft := idle()
	soft.soft_drop = true
	r.step(0.051, soft)
	check(r.pos.y == y - 2 and r.score == 1, "soft drop: 20x gravity, 1 point a row")


func test_lock_delay() -> void:
	print("lock delay")
	var r := fresh()
	with_piece(r, PieceData.O)
	r.pos.y = 0  # resting on the floor
	r.step(0.49, idle())
	check(r.cell(4, 0) == 0, "not locked after 0.49 s on the ground")
	r.step(0.02, idle())
	check(r.cell(4, 0) == PieceData.O + 1, "locked after 0.5 s")

	with_piece(r, PieceData.T)
	r.pos.y = -1  # the T's box has an empty bottom row: this rests it on the floor
	var moves := 0
	for i in 20:  # wiggle left / right every 0.3 s: each move resets the timer, 15 at most
		var g := idle()
		g.left = i % 2 == 0
		g.right = i % 2 == 1
		r.step(0.3, g)
		if r.pos.y == -1:
			moves += 1
		else:
			break  # locked: the next piece has spawned at the top
	check(moves >= 14 and moves <= 16, "move resets run out after about 15 moves (%d)" % moves)


func test_das() -> void:
	print("DAS / ARR")
	var r := fresh()
	with_piece(r, PieceData.T)
	var x := r.pos.x
	var g := idle()
	g.right = true
	var dt := 1.0 / 120.0
	r.step(dt, g)
	check(r.pos.x == x + 1, "moves once on press")
	var t := dt
	while t < r.das - dt:
		r.step(dt, g)
		t += dt
	check(r.pos.x == x + 1, "no repeat before DAS (%.3f s)" % t)
	while t < r.das + r.arr + dt:
		r.step(dt, g)
		t += dt
	check(r.pos.x >= x + 2, "repeats after DAS + ARR")
	for i in 120:
		r.step(dt, g)
	check(r.pos.x == GameRules.COLS - 3, "auto-repeat stops at the wall")


func test_line_clear() -> void:
	print("line clear")
	var r := fresh()
	r.board.fill(0)
	for x in GameRules.COLS:
		if x < 3 or x > 6:
			r.board[x] = 1
	r._spawn(PieceData.I)
	var g := idle()
	g.hard_drop = true
	r.step(0.0, g)
	check(r.lines == 1, "one line cleared")
	check(r.cell(0, 0) == 0, "row moved down")
	check(r.score == 100 + 19 * 2, "single = 100 x level, plus 2 a row hard drop (%d)" % r.score)


func test_t_spin_double() -> void:
	print("T-spin double")
	var r := fresh()
	r.board.fill(0)
	for x in GameRules.COLS:
		if x != 4:
			r.board[x] = 1                     # row 0: hole at column 4
		if x < 3 or x > 5:
			r.board[x + GameRules.COLS] = 1    # row 1: gap at columns 3-5
	r.board[3 + 2 * GameRules.COLS] = 1        # overhang at (3, 2)
	r._spawn(PieceData.T)
	r.rot = 1
	r.pos = Vector2i(3, 0)
	check(r._fits(r.pos, r.rot), "T fits upright next to the slot")
	var g := idle()
	g.rotate_cw = true
	r.step(0.0, g)
	check(r.rot == 2 and r.pos == Vector2i(3, 0), "rotates into the slot")
	g = idle()
	g.hard_drop = true
	r.step(0.0, g)
	check(r.lines == 2, "two lines")
	check(r.last_clear == "T-Spin Double", "named T-Spin Double (%s)" % r.last_clear)
	check(r.score == 1200, "1200 points at level 1 (%d)" % r.score)


func test_kick_cells() -> void:
	print("rotation shapes")
	# Four clockwise turns bring every piece back to its spawn shape.
	for t in 7:
		var a := PieceData.cells(t, 0)
		check(a.size() == 4, "%s has 4 cells" % PieceData.NAMES[t])
	var i_r := PieceData.cells(PieceData.I, 1)
	i_r.sort()
	check(i_r == [Vector2i(2, 0), Vector2i(2, 1), Vector2i(2, 2), Vector2i(2, 3)],
		"I state R is the third column (%s)" % [i_r])


## One I piece hard-dropped into a row that is full except columns 3..6: one line.
func clear_one_line(r: GameRules) -> void:
	r.board.fill(0)
	for x in GameRules.COLS:
		if x < 3 or x > 6:
			r.board[x] = 1
	r._spawn(PieceData.I)
	var g := idle()
	g.hard_drop = true
	r.step(0.0, g)


func test_modes() -> void:
	print("modes")
	var m := GameRules.new(1)
	m.line_clear_delay = 0.0
	m.start_level = 5
	m.start()
	check(m.level == 5 and is_equal_approx(m.gravity_interval(), pow(0.8 - 4 * 0.007, 4)), "marathon starts at the chosen level")
	for i in 10:
		clear_one_line(m)
	check(m.level == 6, "and speeds up after 10 lines (level %d)" % m.level)

	var s := GameRules.new(2)
	s.line_clear_delay = 0.0
	s.mode = GameRules.Mode.SPRINT
	s.start()
	for i in 39:
		clear_one_line(s)
		s.step(0.5, idle())
	check(s.state != GameRules.State.OVER, "sprint still running at 39 lines")
	clear_one_line(s)
	check(s.state == GameRules.State.OVER and s.completed, "sprint ends, completed, at 40 lines")
	var t := s.time
	s.step(1.0, idle())
	check(is_equal_approx(s.time, t) and t > 19.0, "the sprint clock stops (%.1f s)" % t)

	var u := GameRules.new(3)
	u.mode = GameRules.Mode.ULTRA
	u.start()
	for i in 119:
		u.board.fill(0)   # keep it from topping out
		u.step(1.0, idle())
	check(u.state != GameRules.State.OVER, "ultra running at 119 s")
	u.step(1.5, idle())
	check(u.state == GameRules.State.OVER and u.completed and u.time == GameRules.ULTRA_TIME, "ultra ends, completed, at 2 minutes")

	var z := GameRules.new(4)
	z.line_clear_delay = 0.0
	z.mode = GameRules.Mode.ZEN
	z.start_level = 3
	z.start()
	for i in 12:
		clear_one_line(z)
	check(z.level == 3, "zen keeps the starting speed after 12 lines")
	for x in GameRules.COLS:          # block the spawn area: the next spawn tops out
		for y in range(GameRules.VISIBLE_ROWS - 2, GameRules.VISIBLE_ROWS + 2):
			z.board[x + y * GameRules.COLS] = 1
	z._spawn(PieceData.T)
	check(z.state == GameRules.State.PLAYING and z.zen_resets == 1 and z.piece >= 0, "zen: topping out clears the board and play goes on")
	check(z.cell(0, GameRules.VISIBLE_ROWS - 1) == 0, "the board is empty after the reset")

	var o := GameRules.new(5)
	o.start()
	o.board.fill(0)
	for x in GameRules.COLS:
		for y in range(GameRules.VISIBLE_ROWS - 2, GameRules.VISIBLE_ROWS + 2):
			o.board[x + y * GameRules.COLS] = 1
	o._spawn(PieceData.T)
	check(o.state == GameRules.State.OVER and not o.completed, "marathon: topping out ends the game, not completed")
