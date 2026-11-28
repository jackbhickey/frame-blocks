# Eye tracking on the Steam Frame: what we can use

Researched 2026-11-28.

## What the Frame gives apps

- **One API: `XR_EXT_eye_gaze_interaction`.** Valve's Steam Frame input page says eye
  tracking support "uses the XR_EXT_eye_gaze_interaction OpenXR extension"; Valve's Godot
  page says to enable Eye Gaze Interaction in the OpenXR settings.
  - It gives a single gaze pose from between the eyes, filtered for pointing at UI.
  - It has **no per-eye gaze**, no eye openness and no confidence value beyond the pose's
    tracked/valid flags.
  - No Valve per-eye extension was found, and no FB, Android or HTC eye extensions.
    `XR_META_foveation_eye_tracked` drives foveation only. *Unverified:* the full runtime
    extension list; check it in a verbose Godot log on both runtimes.
- **Opt-in:**
  - Eye tracking must be on in the headset's VR settings.
  - When streaming from a PC: SteamVR > Steam Link > "Share eye tracking data to other apps
    on this PC" (community guides).
  - Native on the headset: *unverified* whether a separate permission is needed.
- **Internally the tracker is binocular.** SteamOS has a "Track Dominant Eye Only"
  accessibility option. A community tool reads per-eye gaze from undocumented shared memory
  on the headset. That is not a public API, so not something to build on.
- **Accuracy and rate:** Valve publishes no figures. A community tool measured about
  90–136 Hz while streaming. Expect the usual consumer-headset error of about 1–2°
  (unverified for the Frame).

## What we built (scripts/gaze.gd)

- `Gaze.angle_to(origin, point)`: degrees between the gaze ray and a point, or -1 when there
  is no valid sample. Everything works without eye tracking; gaze only adds checks.
- **Balance check fixation gate** (balance_view.gd):
  - A shape flashes only after the gaze has rested within 3° of the cross for 0.6 s (or
    after 6 s without that, so a poor tracker cannot stall the check).
  - A flash during which the gaze strays past 4° is shown again without counting the
    answer, up to 3 times per trial.
  - Logged in `balance_log.csv`: `gaze_samples` (0 = no eye tracking), `fixation_breaks`.
- **Play:** `play_log.csv` gets `gaze_tracked_pct` (share of play with valid gaze) and
  `gaze_piece_or_landing_pct` (of that, within 6° of the falling piece or where it will land:
  players mostly watch the landing spot) and `gaze_in_well_pct`. The piece goes to
  the weak eye only, so this hints at whether the weak eye's information is being used.
  With one combined ray it cannot say which eye is doing the looking.
- Desktop tests: `FB_GAZE_SIM=<degrees>` pretends the gaze is always that far off target.

## Possible next steps

- **Gaze calibration offset:** 5 points at session start, to measure each user's offset
  before trusting the 3–4° tolerances.
- **Alternate cover test with the combined gaze**, the way published VR strabismus studies
  do it (Yeh et al. 2021 used per-eye targets, not raw per-eye angles):
  - Show a target to one eye only, then switch it to the other eye.
  - Watch the combined gaze jump when it switches; the jump estimates the deviation.
  - Our dichoptic rendering can already show a target to one eye. This would give an
    objective version of the nonius check.
- Check for a per-eye extension after SteamVR updates.

## Sources

- https://partner.steamgames.com/doc/steamhardware/steamframe/input
- https://partner.steamgames.com/doc/steamhardware/steamframe/engines/godot
- https://docs.godotengine.org/en/stable/tutorials/xr/openxr_settings.html
- https://mixed-news.com/en/steam-frame-track-dominant-eye-only-accessibility/
- https://github.com/winning-JP/frameeyeosc
- https://www.ncbi.nlm.nih.gov/pmc/articles/PMC8178882/ (VR alternate cover test)
- https://pubmed.ncbi.nlm.nih.gov/39245131/
