extends Node2D

func _ready() -> void:
	%AnimationPlayer.play("C_Enter")
	await %AnimationPlayer.animation_finished
	%AnimationPlayer.play("C_idle")

func _process(_delta: float) -> void:
	_switch_Animation()

func _switch_Animation() -> void:
	if (Global.finished_tracing) :
		print("Animation switched!")
		get_tree().change_scene_to_file("res://ActOne/TheClass.tscn")
	
