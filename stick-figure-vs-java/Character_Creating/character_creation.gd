extends Node2D

func _ready() -> void:
	%AnimationPlayer.play("C_Enter")
	await %AnimationPlayer.animation_finished
	%AnimationPlayer.play("C_idle")

func _process(delta: float) -> void:
	_switch_Animation()


func _switch_Animation() -> void:
	if (Global.finished_tracing) :
		print("Animation switched!")
		%Stickfigure.visible = true
		$TracingMechanic.visible = false
		%Stickfigure.animation_to_play = "Spawn"
	
