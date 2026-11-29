extends Control


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass # Replace with function body.


func _on_new_game_pressed() -> void:
	print("New Game Pressed")
	get_tree().change_scene_to_file("res://Scenes/Level0/A1.tscn")


func _on_settings_pressed() -> void:
	print("Settings Pressed")
	get_tree().change_scene_to_file("res://Scenes/settings.tscn")


func _on_credits_pressed() -> void:
	print("Credits Pressed")


func _on_exit_pressed() -> void:
	print("Exit Pressed")
