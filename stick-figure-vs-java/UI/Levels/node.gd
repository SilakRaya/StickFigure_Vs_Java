extends Node2D

@export var level: int = 0
@export var startFrame: int = 0
# where the scene will be changed
@export_file("*.tscn") var destinationScene: String

func _ready() -> void:
	%levelPlaceholder.text = str(level)
	play_at_frame(startFrame)
	
func play_at_frame(frame: int) -> void:
	$AnimationPlayer.play("level")
	$AnimationPlayer.seek(float(frame), true)

# W.I.P
func change_Scene() -> void:
	if destinationScene.is_empty():
		push_warning("Destination scene is not set for level " + str(level))
		return
	get_tree().change_scene_to_file(destinationScene)

func _on_button_pressed() -> void:
	print("Level: " + str(level) + " pressed!")
	change_Scene()
