class_name Gaze
## Eye gaze from XR_EXT_eye_gaze_interaction: the Steam Frame's only gaze API, one ray
## from between the eyes (no per-eye data, filtered for pointing at things). Needs
## xr/openxr/extensions/eye_gaze_interaction and the "eye_pose" action bound to
## /user/eyes_ext/input/gaze_ext/pose in openxr_action_map.tres. When streaming from a PC,
## SteamVR > Steam Link > "Share eye tracking data to other apps on this PC" must be on.
##
## FB_GAZE_SIM=<degrees> (desktop tests) pretends the gaze is always that far off target.

const TRACKER := &"/user/eyes_ext"
const POSE := &"eye_pose"


## World-space gaze ray {from, dir}, or {} when there is no valid sample now.
static func ray(origin: Node3D) -> Dictionary:
	if origin == null:
		return {}
	var t := XRServer.get_tracker(TRACKER) as XRPositionalTracker
	if t == null:
		return {}
	var p := t.get_pose(POSE)
	if p == null or not p.has_tracking_data \
			or p.tracking_confidence == XRPose.XR_TRACKING_CONFIDENCE_NONE:
		return {}
	var g := origin.global_transform * p.get_adjusted_transform()
	return {"from": g.origin, "dir": -g.basis.z.normalized()}


## Degrees between the gaze and the direction to `point`, or -1 with no valid sample.
static func angle_to(origin: Node3D, point: Vector3) -> float:
	if OS.has_environment("FB_GAZE_SIM"):
		return OS.get_environment("FB_GAZE_SIM").to_float()
	var r := ray(origin)
	if r.is_empty():
		return -1.0
	return rad_to_deg(r.dir.angle_to((point - r.from).normalized()))
