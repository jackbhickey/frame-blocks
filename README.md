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
| Hold | grip, bumper | C, Shift | shoulder buttons |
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
FB_EYE=weak FB_DEMO=1 FB_SHOT=shot.png godot --xr-mode off --path .
```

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
  It changes by ±10 % a day after 30 minutes of play.
- Both eyes see the frame and the HUD.

Frame Blocks is a binocular puzzle game with per-eye contrast settings. It's not a medical
device, and it doesn't diagnose or treat any condition. If you have amblyopia, talk to an
eye care professional.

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
  contrast goes up 10 points for the next day. Otherwise it goes down 10 (never below 10 %
  or over 100 %). The HUD then shows "tomorrow N %." A balance check replaces the chosen step.
- You get a break reminder every 20 minutes of play. At 60 minutes a day, you get a notice.
  This is the dose used in the studies, and you can keep playing.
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
- The balance check and the eye check.
- **History and records**, and **Quit**.

History has four pages. Push the stick left or right to turn them, and select B to go back:

- **Play:** minutes a day as columns of blocks, and a table of the last days. Green means the
  good eye's contrast went up the next day. Orange means it went down.
- **Balance:** your balance checks over time, and whether each one was reliable.
- **Eye checks:** where the nonius cross lined up each time.
- **Records:** personal bests per mode and all-time totals.

The menus use the game's own blocks. A backboard is framed like the well, and each row is a block.
The selected row lights up in a piece colour, with a T-piece cursor. Code: scripts/game/game_menu.gd,
scripts/ui/ui.gd, scripts/ui/history_view.gd and shaders/ui_block.gdshader.
`FB_TITLE=history FB_TITLE_PAGE=0..3` opens a history page for screenshots.

## Calibrated passthrough

`scripts/passthrough.gd` shows the room through the headset's cameras, with the fellow
(good) eye's contrast lowered to `Settings.fellow_contrast`. **It doesn't work yet on the
PC + Steam Link setup:** SteamVR 2.18.4's OpenXR runtime offers only the opaque blend mode
and no passthrough extension, so `Passthrough.supported()` returns false there. Details, the
probe results and what it would take: [docs/passthrough.md](docs/passthrough.md).

## Licence

MIT. See [LICENSE](LICENSE).
