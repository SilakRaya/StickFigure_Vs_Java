extends Node2D


# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	%Player.visible = false
	%Player.set_physics_process(false)
