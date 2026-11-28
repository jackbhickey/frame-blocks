# Calibrated passthrough

Goal: see the real room through the Steam Frame, with the fellow (good) eye's contrast
reduced to the player's calibrated value (`Settings.fellow_contrast`, from the balance check)
while the weak eye sees the room normally.

## What the runtime offers (probed 2026-11-28)

Setup: Windows PC, SteamVR 2.18.4 OpenXR runtime ("SteamVR/OpenXR : cv"), Steam Link to
the Frame, Godot 4.7.2. Probe: `godot --path . --verbose res://tools/passthrough_probe.tscn`
(SteamVR running; prints `PROBE:` lines and quits after 300 frames).

| Question | Answer |
|---|---|
| Environment blend modes | **OPAQUE only.** No `ALPHA_BLEND`, no `ADDITIVE`, both at start-up and after the session began. |
| `XR_FB_passthrough`, `XR_HTC_passthrough`, `XR_META_*passthrough`, `XR_ANDROID_passthrough*` | **Not offered.** The runtime's 42 extensions are listed in the `--verbose` log; none is for passthrough. (The DLL contains those names only in its generic enum-to-text table.) |
| `OpenXRInterface.is_passthrough_supported()` | Says `true`, but this is misleading: it's deprecated, and it doesn't match the blend mode list. Ignore it and check the blend modes. |
| SteamVR internals | `vrclient_x64.dll` has an internal `IVRCameraPassthroughInternal_001` (SteamVR's own room view) that apps can't use. The Steam Link driver (`driver_vrlink`) implements `IVRCameraComponent_003` and logs "Initializing camera", so the Frame's cameras do reach SteamVR on the PC. |

**Result: an OpenXR app on this runtime can't show passthrough.** The compositor ignores the
game's alpha (opaque mode), so nothing the game draws can let the camera image through.

## How the module works (once a runtime allows it)

`scripts/passthrough.gd` (`class_name Passthrough`) + `shaders/passthrough_veil.gdshader`:

1. Switch the OpenXR environment blend mode to `ALPHA_BLEND`, set the viewport's
   `transparent_bg`, and set the environment background to a transparent colour. The runtime
   then shows the camera wherever the game's alpha is 0.
2. Hide the game (`hide_while_running`: the well, HUD, ...).
3. Draw one full-view quad (clip-space, attached to the XR camera). Its shader uses
   `VIEW_INDEX`, like `dichoptic.gdshader`:
   - weak eye: alpha 0, plain camera image;
   - fellow eye: mid grey at alpha `1 - contrast`, so that eye sees
     `contrast × room + (1 − contrast) × grey`. The average brightness stays about the same
     and only the contrast drops, as in the game.

OpenXR composites the projection layer per eye (each eye has its own image and its own
camera view), so a per-eye veil is possible in principle once alpha blending exists.

API:

```gdscript
var pt := Passthrough.new()
pt.hide_while_running = [board]          # nodes to hide while it runs
add_child(pt)
if Passthrough.supported():              # static; false on SteamVR 2.18.4
    pt.start(Settings.fellow_contrast, Settings.weak_eye)   # returns false if refused
pt.set_contrast(0.15)                    # change it live
pt.stop()                                # back to opaque, nodes shown again
```

Signals: `started`, `stopped`. `stop()` also runs when the node leaves the tree.

To check on the headset when a runtime allows it: the veil writes premultiplied alpha
(`veil * a, a`), which is what OpenXR expects by default. If the fellow eye looks darker
than `contrast × room + (1 − contrast) × grey`, the runtime is reading the alpha as
unpremultiplied: change the shader to `render_mode blend_mix` with `ALBEDO = veil`. Also note the calibrated contrast was
measured on game blocks. Using it for the room is a first guess, not a measured equivalent.

Also, the Steam Frame's passthrough cameras are reported to be **monochrome**, so even
working passthrough would probably be black and white, not colour.

## What would make it work

1. **SteamVR adds `ALPHA_BLEND` or `XR_FB_passthrough` to its OpenXR runtime.** Then the module works as written
   (`supported()` turns true), with only the alpha check above. Re-run the probe after
   SteamVR updates.
2. **A native build on the Frame**, if the on-headset runtime lists `ALPHA_BLEND`. Run the
   probe there first. (The native build is on hold.)
3. **Draw the camera image ourselves** with OpenVR's public camera API (`IVRTrackedCamera`:
   `HasCamera`, `AcquireVideoStreamingService`, `GetVideoStreamFrameBuffer`). Steam Link's
   driver has a camera component, so this might deliver frames on the PC. The game would
   copy each frame into a texture and draw it on a per-eye quad. The contrast part is then
   easy, because the game owns the pixels. Costs: a native GDExtension (C++) to call OpenVR from Godot,
   reprojecting the camera image to each eye, and latency (headset → PC → headset) that may
   make the room lag behind head movement. **Not yet checked:** whether `HasCamera` is true
   and frames arrive. A small OpenVR query (C# via PowerShell, or C++) would tell. This was
   not tried yet: opening the camera stream needs the player's permission first.

SteamVR's own room view (dashboard) can't help: it's drawn by the compositor for both
eyes, and the app can't change one eye.
