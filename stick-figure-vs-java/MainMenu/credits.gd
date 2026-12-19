extends Control

func _on_try_again_btn_pressed() -> void:
	get_tree().change_scene_to_file("res://MainMenu/MainMenu.tscn")
