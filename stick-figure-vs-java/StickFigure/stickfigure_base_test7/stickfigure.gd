extends CharacterBody2D

# Attributes
@export var stickfigure_name: String
@export var stickfigure_color: Color

@onready var visuals = %Visuals
@onready var anim = %AnimationPlayer

const SPEED = 600.0

func _physics_process(delta: float) -> void:
	# Add the gravity.
	if not is_on_floor():
		velocity += get_gravity() * delta

	# Get the input direction and handle the movement/deceleration.
	# As good practice, you should replace UI actions with custom gameplay actions.
	var direction := Input.get_axis("ui_left", "ui_right")
	
	if direction != 0:
		velocity.x = direction * SPEED
		visuals.scale.x = sign(direction)
		anim.play("walk")
		
	else:
		velocity.x = move_toward(velocity.x, 0, SPEED)
		anim.play("idle")
	

	move_and_slide()
