extends Node2D

var player_name: String

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.

func get_Player_Name() -> String:
	return %PLayerName.text

func clear_Player_Name() -> void:
	%PLayerName.clear()
	


func _on_button_pressed() -> void:
	get_tree().change_scene_to_file("res://Scenes/levels.tscn")
