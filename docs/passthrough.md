# Calibrated passthrough

Goal: see the real room through the Steam Frame, with the fellow (good) eye's contrast
reduced to the player's calibrated value (`Settings.fellow_contrast`, from the balance check)
while the weak eye sees the room normally.

## Status (2026-11-28)

**Works in the native build on the Frame** (`frame/frame.sh go`, see steam-frame-native.md).
Start screen > EYES > **Calibrated passthrough** (the row only appears when the runtime
allows passthrough). A tester tried it in the headset: with the dithered veil it "pretty much
works". It does **not** work when streamed from the PC through SteamVR (see below).

While it runs, the board and menus are hidden and a short head-locked note shows the numbers
and controls, then fades:

| Control | Does |
|---|---|
| left / right | fellow-eye contrast, 1 % steps up to 25 %, 5 % above. Not saved. |
| up / down | the veil's grey level (0 = black). Not saved; starts at 30 %. |
| A | dither on / off (off = plain partial alpha, for comparison) |
| B or menu | back to the start screen |

Each change is logged (`Passthrough: fellow contrast ..., fade grey ..., pattern ...`), so
`frame/frame.sh log` shows what the player chose.

## What the runtimes offer

| | PC: SteamVR 2.18.4 over Steam Link | Native on the Frame (SteamVR/OpenXR 2.18.2) |
|---|---|---|
| Environment blend modes | **OPAQUE only** | **OPAQUE and ALPHA_BLEND** |
| Passthrough extensions (`XR_FB_passthrough`, `XR_HTC_passthrough`, `XR_META_*`, `XR_ANDROID_*`, a Valve one) | none | none, and none needed: ALPHA_BLEND alone shows the colour cameras wherever the game's alpha is low |
| Reference spaces | | VIEW, LOCAL, STAGE, LOCAL_FLOOR |
| Swapchain | | `R8G8B8A8_SRGB`, 1728 x 1728 per eye, 72 Hz only |

The full native extension list is in the `--verbose` log (`frame/frame.sh probe`).
`OpenXRInterface.is_passthrough_supported()` says true on the PC too and is wrong there:
`Passthrough.supported()` checks the blend mode list instead.

The Frame has full-colour camera passthrough (reported by a tester); colour versus black and white
wasn't specifically checked in the test.

## The ~80 % alpha cut-off, and the dither

With plain partial alpha the veil worked at fellow contrast 0.20 (alpha 0.80) but at 0.15
(alpha 0.85) the camera image vanished completely in that eye, with any veil colour,
repeatably (the log shows a tester stepping 20 → 15 → 10 → 15 → 20 %). The Frame's
compositor seems to treat alpha above about 0.8 as fully opaque rather than blending.
Calibrated values are often lower than that (10 % is the minimum), so partial alpha can't work.

The fix (`shaders/passthrough_veil.gdshader`, `dither = true`): every veil pixel is either
alpha 0 (camera) or alpha 1 (grey), in an 8 x 8 ordered (Bayer) pattern whose share of grey
pixels is 1 − contrast (checked on the desktop: 90.6 % at contrast 0.10). The pattern's
offset changes every frame so it doesn't read as a fixed screen. Foveation is switched off
while passthrough runs so the edges keep full resolution and the dots stay fine.

The veil colour: mid grey (0.5) looked white and foggy to a tester; the board's dark
background colour went black at low contrast. Now a grey level the player sets live
(default 0.3). The calibrated contrast was measured on game blocks against a dark
background; using it for the room is a first guess, not a measured equivalent.

Premultiplied alpha: with only alpha 0 and 1 the question no longer matters.

## Open questions

- **Best default grey**, and whether the player's chosen grey (and contrast tweak) should be
  saved. Read the logs from testers' sessions for the values they settled on.
- Whether the dither shimmers or shows a screen-door pattern for long sessions; a blue-noise
  pattern would look calmer than Bayer if so.
- Where exactly the cut-off is (a 1 % sweep with `A` = pattern off now shows it: 20 % works,
  15 % doesn't).
- **Warping when turning the head** in the native build (the game's own 3D scene, not the
  camera view, which the runtime draws). Not investigated yet. The head-position log
  (`head: position ...` for the first 30 s) shows positional tracking does work natively:
  the head moved about 20 cm with confidence 2 (high). Next to check: dropped frames and
  reprojection (SteamVR's compositor stats), and the open issues in steam-frame-native.md.

## How the module works

`scripts/passthrough.gd` (`class_name Passthrough`) + `shaders/passthrough_veil.gdshader`:

1. Switch the OpenXR environment blend mode to `ALPHA_BLEND`, set the viewport's
   `transparent_bg`, and set the environment background to a transparent colour.
2. Hide the game (`hide_while_running`: in the game, the board node, which holds the well
   and the menus).
3. Draw one full-view quad (clip space, attached to the XR camera). Its shader uses
   `VIEW_INDEX`, like `dichoptic.gdshader`: weak eye alpha 0 (plain camera image); fellow
   eye the veil, dithered as above.

```gdscript
var pt := Passthrough.new()
pt.camera = camera
pt.hide_while_running = [board]
add_child(pt)
if Passthrough.supported():              # static; false on SteamVR over Steam Link
    pt.start(Settings.fellow_contrast, Settings.weak_eye)   # returns false if refused
pt.set_contrast(0.15)                    # live
pt.set_veil(0.3)                         # grey level, 0 = black
pt.set_dither(true)
pt.stop()                                # back to opaque, nodes shown again
```

Signals: `started`, `stopped`. `stop()` also runs when the node leaves the tree.

## Running the probe

`tools/passthrough_probe.tscn` logs the blend modes, render size, refresh rates and head
position for 10 s, then quits.

- PC: `godot --path . --verbose res://tools/passthrough_probe.tscn` (SteamVR running).
- Frame: `bash frame/frame.sh probe`. Release builds refuse a scene path on the command
  line, so `run.sh` passes `--verbose -- --probe` (read once from
  `~/.local/share/frame-blocks/args`) and `xr_start.gd` switches to the probe scene.

## The PC (streamed) case

SteamVR 2.18.4 on the PC offers only OPAQUE, so the compositor ignores the game's alpha.
`vrclient_x64.dll` has an internal `IVRCameraPassthroughInternal_001` (SteamVR's own room
view) that apps can't use; the Steam Link driver implements `IVRCameraComponent_003`, so the
cameras do reach the PC. Ways it could work there:

1. SteamVR adds `ALPHA_BLEND` (or a passthrough extension) on the PC: the module then works
   as written. Re-run the probe after SteamVR updates.
2. Draw the camera image ourselves with OpenVR's public `IVRTrackedCamera` API (a C++
   GDExtension, per-eye reprojection, and headset → PC → headset latency). Not checked
   whether frames arrive.
