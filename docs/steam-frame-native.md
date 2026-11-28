# Running natively on the Steam Frame

The Steam Frame runs SteamOS (Linux) on an arm64 (Snapdragon) chip. Frame Blocks can run
there directly as a Linux arm64 program, so the headset doesn't need the PC to stream it.
`frame/frame.sh` builds it on the PC and installs it on the headset over Wi-Fi, the way
Valve's SteamOS Devkit Client does. It runs in Git Bash on Windows.

Valve's pages this follows:
[Godot](https://partner.steamgames.com/doc/steamhardware/steamframe/engines/godot),
[loading games](https://partner.steamgames.com/doc/steamhardware/steamframe/loadgames),
[setup](https://partner.steamgames.com/doc/steamhardware/steamframe/setup),
[input](https://partner.steamgames.com/doc/steamhardware/steamframe/input).

## Once: set up the headset and this PC

1. **Developer Mode** on the headset: Steam Settings > System > **Enable Developer Mode**.
   A **Developer** section appears in Settings.
2. **Find the headset's name or address.** Its name is in Settings > System > Hostname
   (`frame` by default, which this PC may see as `frame.local`). The IP address is in the
   Wi-Fi settings. The headset and the PC must be on the same network.
3. **Valve's devkit tools.** The deploy script uploads Valve's small `devkit-utils` scripts
   to the headset; they add the game to the headset's library and start it. Either:
   - install **SteamOS Devkit Client** from Steam (Library > Tools); the script finds it, or
   - run `bash frame/frame.sh get-utils`, which downloads them from Valve's repository
     (gitlab.steamos.cloud) into `build/steamos-devkit`.
4. **Pair** this PC with the headset. On the headset: Settings > Developer > **Pair new
   host**. Then in Git Bash, in the repository folder:
   ```sh
   bash frame/frame.sh pair frame.local      # or the headset's IP address
   ```
   Accept the request on the headset. This makes a key for this PC
   (`~/.config/frame-blocks/devkit_rsa`) and remembers the headset's address
   (`~/.config/frame-blocks/host`).

## Every time: build, install, start

```sh
bash frame/frame.sh go
```

This exports the "Steam Frame Arm64" preset into `build/frame/bundle`, uploads it to
`~/devkit-game/frame_blocks` on the headset (about 65 MB), adds **Library > Non-Steam >
"Devkit Game: frame_blocks"** and starts it. Put the headset on. You can also start it
from that library entry yourself.

The steps one at a time: `build`, `deploy`, `start`, `stop`.

## Reading what happened

```sh
bash frame/frame.sh check        # did OpenXR, the controllers and eye gaze start?
bash frame/frame.sh log          # the whole output of the last run
bash frame/frame.sh log --previous
bash frame/frame.sh godot-log    # Godot's own log file
bash frame/frame.sh shell        # a shell on the headset
```

`check` looks for `OpenXR initialised`, `OpenXR refresh rate`, `controller model added`
and `eye gaze: tracking`. Lines saying `xrCreateInstance failed` before a successful start
are the OpenXR loader trying runtimes, and Godot's RID leak errors at shutdown are
harmless.

## Where things are on the headset

| Path (in the home folder) | What |
|---|---|
| `devkit-game/frame_blocks/` | The upload: `run.sh`, `frame_blocks.arm64` (the game, its data inside), `version.txt` (the git commit). Each deploy replaces it. |
| `devkit-utils/` | Valve's scripts, uploaded by each deploy. |
| `.local/share/frame-blocks/last-run.log` | Everything the game printed in the last run, and `previous-run.log`. |
| `.local/share/godot/app_userdata/Frame Blocks/` | The game's `user://` folder: `settings.cfg`, `progress.cfg`, `play_log.csv`, `balance_log.csv`, `eye_check_log.csv`, `logs/godot.log`. Deploys don't touch it. |

The play log on the headset is separate from the one on the PC (they are on different
machines). To copy it to the PC:

```sh
bash frame/frame.sh shell cat "'.local/share/godot/app_userdata/Frame Blocks/play_log.csv'" > play_log_frame.csv
```

## How the build is set up

- **Export:** the preset "Steam Frame Arm64" in `export_presets.cfg`: Linux, arm64, the game
  data embedded in the program (`embed_pck`), ETC2/ASTC textures (the Frame's Adreno GPU
  reads them natively). Godot's standard 4.7.2 export templates; no plugin.
- **Renderer:** Mobile, on Vulkan. The Frame's Vulkan driver is Mesa's Turnip.
- **OpenXR:** Godot's Linux build contains the OpenXR loader, which finds SteamVR, the
  headset's runtime. Nothing to bundle.
- **Controllers:** `openxr_action_map.tres` has the Frame's own profile
  (`/interaction_profiles/valve/frame_controller_valve`, Godot 4.6 or newer) next to Touch
  and the generic controller.
- **Eye gaze:** `XR_EXT_eye_gaze_interaction`, switched on in Project Settings. Valve's
  pages name no permission or consent step for it on the headset.
- **Compatibility tool:** the shortcut asks for `SteamLinuxRuntime_4-arm64`, which ran a
  native OpenXR game on the Frame before. Valve's page names "Steam Linux Runtime 3.0
  ARM64 (Sniper)". To try another, deploy with `FRAME_RUNTIME=<tool name>`, or change it on
  the headset in the shortcut's Properties > Compatibility.
- **Launch options:** environment variables go in the shortcut's Properties > Launch
  Options as `NAME=value %command%`.

## If something goes wrong

| Problem | Try |
|---|---|
| `Can't reach the headset` | Is it awake and in Developer Mode, on the same network? Use its IP: `FRAME=192.168.x.y bash frame/frame.sh ...` |
| Pairing times out | Open Settings > Developer > Pair new host on the headset first, then run `pair` again. |
| The game shows "OpenXR not initialised; running flat" | The runtime wasn't found inside the compatibility tool's container. Try the launch option `PRESSURE_VESSEL_IMPORT_OPENXR_1_RUNTIMES=1 %command%`, or another runtime. |
| No `eye gaze: tracking` | Eye tracking must be set up on the headset (calibration), and the game has to be looked at for a moment. |

## Status and open issues (2026-11-28)

The native build installs and runs: `frame/frame.sh go` built, uploaded and started it on
the headset. The logs show SteamVR/OpenXR 2.18.2, Vulkan on the Turnip Adreno 750, "OpenXR
initialised", 72 Hz, both controller models and "eye gaze: tracking". SteamVR's
compositor counted 3887 frames in a 54 s run, 6 dropped and 12 reprojected, with about
4 ms CPU and 4 ms GPU per frame, so speed is not the problem. **It is on hold for now:**
play by streaming from the PC through SteamVR until the issues below are fixed.

What the player saw on the headset, and the guesses to check first:

1. **The calibration screen stays the same size when moving the head closer or further.**
   The balance and eye checks are placed once in the room at the head's position
   (`top_level`, `balance_view.gd` / `eye_check_view.gd` `_place`), so they should grow
   when you lean in. Guesses: the camera gets rotation but no position natively (3DoF
   only, or positional tracking not valid in the pose), or the reference space is wrong:
   the project asks for local floor (`xr/openxr/reference_space=2`), and the runtime may
   give a different space, or a space whose origin follows the head. To check: log
   `XRCamera3D.position` and the head pose's tracking confidence each second, and which
   reference space the session actually got. SteamVR logged a recenter at 21:20:56 during
   the run.
2. **The picture looks low resolution.** The swapchain was 1728 pixels per eye ("added
   swapchain size 1728" from SteamVR's `fdm_injection` layer). Guesses: the runtime's
   recommended size is lower natively than when streaming, and Godot uses it as-is
   (`xr/openxr/render_target_size_multiplier`, default 1.0); foveation (`foveation_level=2`,
   dynamic) through SteamVR's fragment density map layer lowers the edges more than on
   the PC; the refresh rate stayed at 72 Hz (the game asks for up to 90 but never switched,
   so `get_available_display_refresh_rates()` probably returns nothing natively). To check:
   log the render target size and available refresh rates, then try a multiplier of 1.25
   to 1.5 and foveation off.
3. **The balance check is much more sensitive to blinks and small eye movements while
   fixating the cross.** Guesses: the native gaze pose is noisier, or drops to low or no
   tracking confidence more often (a blink then counts as looking away), against the same
   fixation thresholds used when streaming (`gaze.gd`, `balance_view.gd`). To check: log
   the gaze angle from the cross and its tracking confidence for a few seconds of steady
   fixation, natively and streamed, and compare. A fix would be a short grace time for
   low-confidence samples, or smoothing, rather than wider thresholds.

Items 1 to 3 need changes in `scripts/` (logging, then fixes), which another session
owns.
