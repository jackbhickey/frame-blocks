# Frame Blocks

Frame Blocks is a falling-block puzzle game in VR for Valve's Steam Frame. It's made with Godot 4.7 and OpenXR.
Each game element can have its own contrast for each eye (a dichoptic display). For example, the
falling piece is bright for the weak eye, and the board is at low contrast for the good eye.

Frame Blocks is a game, not a medical device. It makes no treatment claims.

Frame Blocks isn't affiliated with or endorsed by Valve or The Tetris Company. It uses its
own name, look, and palette.

## Layout

```
project.godot              OpenXR on, Mobile renderer, shader globals for the per-eye settings
scenes/main.tscn           XROrigin3D + XRCamera3D + two controllers + Controls + Board
scripts/xr_start.gd        starts OpenXR, refresh rate, pause on focus loss (runs flat without a headset)
scripts/game/piece_data.gd the seven pieces, rotation states, SRS kick tables
scripts/game/game_rules.gd the game without drawing: bag, gravity, lock delay, DAS/ARR, hold, scoring
scripts/game/game_input.gd one frame's input for the rules
scripts/game/controls.gd   VR controllers, keyboard and gamepad -> GameInput
scripts/game/board_view.gd draws the game with per-eye materials, HUD, test hooks
shaders/dichoptic.gdshader per-eye contrast: VIEW_INDEX picks the weak or fellow eye's contrast
shaders/depth_dots.gdshader depth mode: the falling piece as a random-dot stereogram (scripts/game/depth_logic.gd)
scripts/game/game_menu.gd  start screen and pause menu; scripts/ui/ the menus' look and the history screen
scripts/passthrough.gd     Calibrated passthrough: room view with the fellow eye's contrast reduced (docs/passthrough.md)
tools/passthrough_probe.*  logs what the XR runtime offers for passthrough, then quits
tests/test_rules.gd        headless rule tests
export_presets.cfg         "Steam Frame Arm64": Linux arm64 build
```

## Controls

| | VR (either controller) | Keyboard | Gamepad |
|---|---|---|---|
| Move | thumbstick left / right, Frame d-pad | arrows | d-pad, left stick |
| Soft drop | thumbstick down, Frame d-pad down | down | d-pad down |
| Rotate clockwise | A, Y on the Frame (A, X on Touch) | Up, X | A |
| Rotate anticlockwise | B, X on the Frame (B, Y on Touch) | Z, Ctrl | B |
| Hard drop | trigger, thumbstick up (pushed fully), Frame d-pad up | Space | d-pad up, Y |
| Hold (peek in depth mode) | grip, bumper | C, Shift | shoulder buttons |
| Menu (pause, options) | menu | Esc, P | Start |
| Move the board | grip the handle under the well, or select "Move the board in front of me" in the menu | | |

In the menus, push the stick up or down to choose an item. Push it left or right to change a
value. Select with A. Close the pause menu with B or the menu button. The pause menu has
these items: resume, restart, move the board, balance check, eye check, and main menu. After
a game over, A plays again and the menu button opens the menu. For the start screen, see
[Start screen and history](#start-screen-and-history).

Desktop testing keys:

- F1 turns per-eye contrast on or off. It's off by default on the desktop, which shows only
  the left eye's view.
- F2 swaps the weak eye.
- F3 and F4 change the good-eye stack contrast.

## Testing

```
godot --headless --path . --script res://tests/test_rules.gd
godot --headless --path . --script res://tests/test_balance.gd
godot --headless --path . --script res://tests/test_progress.gd
godot --headless --path . --script res://tests/test_passthrough.gd
godot --headless --path . --script res://tests/test_vision.gd
godot --headless --path . --script res://tests/test_depth.gd
FB_EYE=weak FB_DEMO=1 FB_SHOT=shot.png godot --xr-mode off --path .
```

Add `--xr-mode off` to every desktop command, the tests and `--import` too, when a
headset runtime is installed. Otherwise Godot starts OpenXR, which can wake SteamVR or show
a prompt in the headset.

`FB_EYE=weak|fellow` shows that eye's view. `FB_DEMO=1` plays random moves. `FB_SHOT`
saves a screenshot after `FB_SHOT_AFTER` seconds (default 4) and quits. The game logs play
time only in the headset, or with `FB_PROGRESS_FILE=<scratch>/progress.cfg` (a play_log.csv
goes next to it). Desktop runs never touch the real log.

## Per-eye contrast

Global shader uniforms (Project Settings > Shader Globals):

- `dichoptic_weak_eye`: 0 = left eye is the weak eye, 1 = right.
- `dichoptic_enabled`: false shows everything to both eyes at full contrast.

Each material that uses `dichoptic.gdshader` has `weak_contrast` and `fellow_contrast`
(1 = full colour, 0 = flat background colour). It also has `weak_alpha` and `fellow_alpha`
(0 hides it from that eye). Keep some elements at full contrast in both eyes, such as the
well's frame and the heads-up display (HUD). Then the eyes can fuse the scene.

The defaults follow the trials summarised in [docs/dichoptic-research.md](docs/dichoptic-research.md):

- The weak eye alone sees the falling piece, the landing preview (ghost), the next piece, and hold.
- The good eye alone sees the settled stack. It starts at 20 % contrast, with a 10 % minimum.
  It changes by one step a day after 30 minutes of play (see [Daily play](#daily-play)).
- Both eyes see the frame and the HUD.

Frame Blocks is a binocular puzzle game with per-eye contrast settings. It's not a medical
device, and it doesn't diagnose, treat or prevent any condition. Talk to an eye care
professional before you use per-eye contrast settings. For background on how games like
this are designed, and what to watch for, see
[docs/research-review.md](docs/research-review.md).

## Building for the Steam Frame

You can stream the game from the PC through SteamVR (run the project in Godot), or run it
natively on the headset (Linux arm64) without the PC. The native build is on hold: it has
open issues with head tracking, resolution and gaze (see
[docs/steam-frame-native.md](docs/steam-frame-native.md)).

To set up the native build once:

1. Install Godot 4.7.x with its export templates. They include Linux arm64.
2. Turn on Developer Mode on the headset.
3. Pair this PC: on the headset, select Settings > Developer > Pair new host. Then run
   `bash frame/frame.sh pair <headset name or IP>` in Git Bash.

After that, one command builds, installs and starts the game:

```sh
bash frame/frame.sh go       # build, upload, start; then frame/frame.sh check or log
```

The game appears on the headset as Library > Non-Steam > `Devkit Game: frame_blocks`. For
the full walkthrough, paths and troubleshooting, see
[docs/steam-frame-native.md](docs/steam-frame-native.md). Valve's guide:
https://partner.steamgames.com/doc/steamhardware/steamframe/engines/godot

Optional: install the OpenXR Vendors plugin (Asset Library) for foveated rendering. Add the
Steam Frame controller profile to the OpenXR action map (Godot 4.6+). Oculus Touch also works.

## Timing reference

The rules follow common falling-block conventions, as documented on the Hard Drop wiki:

- 7-bag and SRS rotation with wall kicks.
- 0.5 s lock delay with 15 move resets.
- Gravity of `(0.8 - (level - 1) * 0.007) ^ (level - 1)` seconds per row.
- A held move repeats after 167 ms, then every 33 ms.

## Balance check

The balance check is a 2 to 3 minute test in the headset. It measures the **balance point**,
which is the good eye's contrast at which both eyes count equally (design and sources:
docs/balance-test-research.md).

Open it from the start screen or the pause menu (F5 on the desktop). The start screen warns
you when there's no result yet or the last one is a week old. B on its first screen skips it.

- A different block shape flashes to each eye for 250 ms. Then pick the one you saw with the
  left or right trigger (or left / right). Select A for "both / same" when you saw both at
  once or couldn't tell. B stops the check if you see double (two crosses, or shapes side by
  side).
- "Both / same" counts as a coin flip for the measurement, so it can't shift the result. The
  game logs it with its contrast (`same_rate`, `same_log`). On a check trial with only one
  shape, it counts as wrong. Pressing it all the time rejects the run.
- Two interleaved staircases adjust the contrast ratio until each eye's shape wins half the
  time. They start at equal contrast and at 10 % for the good eye. The game shuffles in 16
  checks: 8 with a shape to the weak eye only, 4 to the good eye only, and 4 with the same
  shape to both. More than one miss of any kind rejects the run. One blink passes. A weak eye
  that only guesses passes about 1 time in 30.
- The game sets the good-eye contrast to balance x 0.8 (10 % to 100 %).
- The game saves its files in Godot's user folder (`%APPDATA%\Godot\app_userdata\Frame Blocks`
  on Windows): `settings.cfg` and `balance_log.csv` (one line per check, for a clinician).

Tests: `godot --headless --path . --script res://tests/test_balance.gd` (simulated players
with known balance points. The test must reject a closed weak eye).
`FB_BALANCE=intro|trial|choose|result` opens the check at that step for screenshots.

## Daily play

Daily play follows the ATS18 trial's schedule (docs/dichoptic-research.md section 3, code in
scripts/progress/progress.gd):

- Play time counts only while a game is running. It doesn't count when paused or in the
  balance check. The HUD shows today's minutes and the good eye's contrast.
- After 30 minutes in a day, the game decides once. It compares your lines per minute today with
  the last decided day's (2 a minute on the first day). If you reach at least 90 % of that, the good eye's
  contrast goes up one step for the next day. Otherwise it goes down one step. A step is
  0.1 log units, a factor of about 1.26 (10 % becomes 12.6 %), so a low contrast doesn't jump
  far past your balance point. A step up never goes more than 0.2 log units (a factor of
  about 1.6) above your last balance check, because lines per minute also rises as you get
  better at the puzzle. The contrast stays between 10 % and 100 %. The HUD then shows
  "tomorrow N %." A balance check replaces the chosen step.
- You get a break reminder every 20 minutes of play. At 60 minutes a day, you get a notice.
  The research studies used about an hour a day. You can keep playing.
- `play_log.csv` (next to `settings.cfg`) has one line per day. It lists minutes, games,
  lines, best score, lines per minute, contrast, the decision, and double-vision reports
  (B in the check).

## Eye check

The eye check takes about 20 seconds. Play on the start screen runs it first, once a day. B
on its first screen skips it. You can also run it any time from the start screen or the
pause menu. Code: scripts/balance/eye_check_view.gd.

1. **Headset fit:** you see five letters, four of them near the corners of a 30-degree
   square. If the corner ones are blurry, the headset sits wrong or its lens spacing is off.
   Then the game would test the lenses instead of your eyes.
2. **Nonius alignment:** you see a cross inside a frame that both eyes see. The upper and
   left arms go to the weak eye. The lower and right arms go to the good eye. Move the weak
   eye's arms with the stick until the cross is straight, then select A. They start 1 to 2
   degrees off in a random direction, so lining up is always an active choice. The weak eye's
   arms are thick. The good eye's arms are thin and at the game's good-eye contrast, so
   suppression blanks the weak arms less. The offset is a subjective measure of how far the
   two eyes' aim differs. ATS18 used a nonius cross to screen for misalignment. Select B if
   an arm keeps vanishing, which means the weak eye is off.

`eye_check_log.csv` holds the date, weak eye, offset in degrees and prism dioptres
(horizontal and vertical, the weak eye's arms relative to the good eye's), and whether an arm
vanished. `FB_EYECHECK=fit|nonius` opens it at that step for screenshots.

## Eye tracking

The Frame gives apps one combined gaze ray (`XR_EXT_eye_gaze_interaction`, enabled in
project.godot, with no per-eye data). When you stream from a PC, turn on SteamVR > Steam Link >
"Share eye tracking data to other apps on this PC." Everything still works without gaze.

- Balance check: a shape flashes only once you look at the cross. If your eyes move during a
  flash, the game shows it again (`gaze_samples`, `fixation_breaks` in balance_log.csv).
- Play: `gaze_tracked_pct`, `gaze_piece_or_landing_pct`, and `gaze_in_well_pct` in play_log.csv.

For details, limits, and next steps, see docs/eye-tracking.md.

## Sharpness and depth tests

Two tests on the start screen, under EYES, let you track your vision over time. Repeat them
every two weeks, at the same time of day, and compare them in History > Vision. The start
screen tags each one "due" after two weeks. Every log records whether you set "Wearing my
correction" (glasses, contacts or headset lens inserts), so results with and without
correction stay apart.

- **Sharpness test:** a letter E for one eye at a time, while the other eye sees black (like
  a patch). Push the stick the way the E's arms point. Select B if you can't tell. The letter
  shrinks until you start missing (a 3-down, 1-up staircase on logMAR). The result is a chart
  line such as 6/24 (20/80). It tests your weak eye first, then your good eye for comparison,
  in about 4 minutes.
- **Depth test:** random dots on a grey card, where one square of dots floats in front of the
  rest. You only see the square when both eyes work together. Push the stick towards it. The
  depth shrinks (a 2-down, 1-up staircase) to the finest depth you can see, in seconds of arc.
  It takes about 2 minutes.

The headset's pixels limit both tests. On a display of about 20 pixels a degree, no letter
smaller than about 6/17 can be drawn, so a good eye usually scores at that limit. The result
screen and the log say when you reach it. The tests measure your eyes in the
headset, without glasses. They track change, and they don't replace an eye test.

`acuity_log.csv` and `stereo_log.csv` in the user folder hold every result. Code:
scripts/vision/ (`AcuityLogic`, `StereoLogic`, `LogStaircase`, `VisionTestView`) and
shaders/vision.gdshader. `FB_VISION=acuity|stereo[:trial|result]` opens a test for
screenshots.

## Depth mode

Depth mode trains 3D vision during play. Turn it on with the Depth mode setting
on the start screen. It works with every mode. The well's background becomes a field of
random dots, and the falling piece is a patch of the same kind of dots that floats a little
in front of the field. Each eye alone sees only dots. The piece's shape only appears when
your two eyes' views come together, as in the depth test. Depth gains were the most
consistent result of adult training studies (docs/research-review.md).

- **Peek:** hold grip to show the piece as in normal play. Grip doesn't hold pieces in this
  mode. Peek whenever you lose the piece.
- **Difficulty:** each piece is one step of a 3-down, 1-up staircase on the disparity. Three
  pieces in a row without a peek make the piece float less far out; a peek makes it float
  further out. The disparity settles near the finest depth you place about four pieces in
  five at, and the HUD shows it in seconds of arc. The next depth game starts a step easier
  than where the last one settled.
- The game counts on you to peek: a piece dropped without seeing it also counts as seen.
- The good eye's dots use the same contrast as its stack, so the weak eye isn't drowned out.
- The dots change whenever the piece moves, so movement can't show it to one eye.
- Depth play counts towards breaks, the daily notice and the daily goal, but not towards the
  daily contrast step: the decision waits for 30 minutes of normal play. Depth games set no
  personal bests. History > Records shows the finest depth you've placed three pieces in a
  row at.

`depth_log.csv` holds one row per depth game: minutes, pieces, peeks, start, end and
settled disparity, the finest disparity placed three in a row, the good eye's contrast, and
correction. The play log has a `depth_minutes` column. `FB_DEPTH=1` plays depth mode on the
desktop. The desktop shows one eye's view, so the piece is invisible there. With
`FB_DEPTH_VIEW=pair` and `FB_SHOT`, the game saves both eyes' views side by side
(`FB_DEPTH_ARCSEC` sets the disparity). Cross your eyes until the two wells overlap, and the
piece stands out.

## Modes, records, and the daily goal

- **Marathon:** endless play. A new level starts every 10 lines from the chosen start level
  (1 to 15).
- **Sprint 40:** clear 40 lines as fast as you can. The clock stops on the last line.
- **Ultra 2 min:** get the best score in two minutes.
- **Zen:** the speed stays at the start level. Topping out clears the board instead of
  ending the game. This suits long, calm sessions.
- Personal bests per mode (marathon and ultra score, fastest sprint, most zen lines) are in
  progress.cfg. The game shows them after each game ("NEW PERSONAL BEST!").
- **Daily goal:** lines a day (50 to 300, 100 by default). The HUD shows today's lines and
  the streak of days in a row that you reached the goal. A message appears when you reach it.
- The game saves mode, start level, and goal in settings.cfg. `FB_MENU=1` opens the menu and
  `FB_OVER=1` ends the game at once, for screenshots.

## Start screen and history

The game opens on a start screen. It shows:

- Your last balance result, or an orange warning when there's no balance check yet or the
  last one is a week old.
- Today's play: minutes, lines and your streak of days at the daily goal.
- **Play**, with the mode, start level and daily goal to change before you start.
- The balance check, the eye check, and the sharpness and depth tests.
- **Headset:** foveated rendering (off by default; Low, Medium or High draw the edges of
  your view in less detail), and whether you're wearing your correction.
- **History and records**, and **Quit**.

History has five pages. Push the stick left or right to turn them, and select B to go back:

- **Play:** minutes a day as columns of blocks, and a table of the last days. Green means the
  good eye's contrast went up the next day. Orange means it went down.
- **Balance:** your balance checks over time, and whether each one was reliable.
- **Vision:** your weak eye's sharpness over time (one block per chart line), and your
  sharpness and depth results.
- **Eye checks:** where the nonius cross lined up each time.
- **Records:** personal bests per mode and all-time totals.

The menus use the game's own blocks. A backboard is framed like the well, and each row is a block.
The selected row lights up in a piece colour, with a T-piece cursor. Code: scripts/game/game_menu.gd,
scripts/ui/ui.gd, scripts/ui/history_view.gd and shaders/ui_block.gdshader.
`FB_TITLE=history FB_TITLE_PAGE=0..4` opens a history page for screenshots.

## Calibrated passthrough

`scripts/passthrough.gd` shows the room through the headset's cameras, with the fellow
(good) eye's contrast lowered to `Settings.fellow_contrast`. **It doesn't work yet on the
PC + Steam Link setup:** SteamVR 2.18.4's OpenXR runtime offers only the opaque blend mode
and no passthrough extension, so `Passthrough.supported()` returns false there. Details, the
probe results and what it would take: [docs/passthrough.md](docs/passthrough.md).

## Licence

MIT. See [LICENSE](LICENSE).
