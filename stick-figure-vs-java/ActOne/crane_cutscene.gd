extends Node2D

func _ready() -> void:
	%CraneAnimation.play("Crane_Enter")
	await %CraneAnimation.animation_finished
	%CraneAnimation.play("Crane_Halt")
	$Crane_2.PlayAnimation("hatch_move_halt")
	await %CraneAnimation.animation_finished
	$Crane_2.PlayAnimation("hatch_open")
	%player_b2.disabled = true
	%CraneCamera.enabled = false
	%Player.visible = true
	%Player.set_physics_process(true)
