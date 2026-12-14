extends Node2D

@export var play_Animation: AnimationPlayer
@export_enum("Spawn", "idle", "reset") var animation_to_play: String = "Spawn"

# Called when the node enters the scene tree for the first time.
func _ready() -> void:
	pass

# Called every frame. 'delta' is the elapsed time since the previous frame.
func _process(_delta: float) -> void:
	if (animation_to_play == "Spawn"):
		%AnimationPlayer.play("spawn")
	if (animation_to_play == "reset"):
		%AnimationPlayer.play("RESET")
