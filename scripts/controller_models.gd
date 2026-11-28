extends OpenXRRenderModelManager
## Shows the runtime's own controller models (on the Steam Frame, SteamVR's models of the
## Frame controllers, animated with the buttons). Until a model arrives, or if the runtime
## has none, the simple fallback shapes on the hands stay visible.

@export var fallbacks: Array[Node3D] = []


func _ready() -> void:
	render_model_added.connect(_on_added)
	render_model_removed.connect(_on_removed)


func _on_added(_model: OpenXRRenderModel) -> void:
	print("controller model added")
	for f in fallbacks:
		f.visible = false


func _on_removed(_model: OpenXRRenderModel) -> void:
	if get_child_count() <= 1:
		for f in fallbacks:
			f.visible = true
