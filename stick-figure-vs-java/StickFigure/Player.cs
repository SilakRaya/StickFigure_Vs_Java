using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// [CHANGES]
// - uses components for input, movement, jump, and gravity instead of having all the logic in this class.
// This makes it easier to manage and modify the behavior of the player character.

// [TO-DO]
// - some methods got removed and it will affect the other scripts that are using those methods.
// Need to update those scripts to use the new component-based approach.
public partial class Player : CharacterBody2D
{
	// Attributes
	[Export]
	public string StickfigureName { get; set; }

	// 12/28/26 @x40Arcade
	// --
	[Export]
	public bool ToggleUI = true;
	
	private Node2D _idleTest;
	
	private Node2D _playerUI;
	// --
	[Export]
	public float Stamina { get; set; }

	[Export]
	public Color StickfigureColor { get; set; }

	// 12-26-26 @x40Arcade
	// Instantiate node components
	private InputComponent _input;
	private MovementComponent _movement;
	private JumpComponent _jump;
	private GravityComponent _gravity;
	private HealthComponent _health;

	//private Node2D _visuals;
	//private AnimationPlayer _anim;
	public const float WalkingSpeed = 600.0f;
	public const float RunningSpeed = 900.0f;
	public const float JumpVelocity = -600.0f;

	// This method runs when it enters the scene
	public override void _Ready()
	{
		//_visuals = GetNode<Node2D>("%Visuals");
		//_anim = GetNode<AnimationPlayer>("%AnimationPlayer");

		// 12-26-26 @x40Arcade
		// Setup components
		_input = GetNode<InputComponent>("InputComponent");
		_movement = GetNode<MovementComponent>("MovementComponent");
		_jump = GetNode<JumpComponent>("JumpComponent");
		_gravity = GetNode<GravityComponent>("GravityComponent");
		_health = GetNode<HealthComponent>("HealthComponent");
		_playerUI = GetNode<Node2D>("PlayerUI");

		// 12/28/26
		
		
		//if (string.IsNullOrEmpty(StickfigureName))
		//{
		//	StickfigureName = "Bob";
		//}
		//DisplayStatus();
	}

	public override void _PhysicsProcess(double delta)
	{
		float direction = _input.GetDirection();

		_gravity.ApplyGravity(this, delta);

		_jump.Jump(this, _input.IsJumpPressed());

		_movement.Move(this, direction, delta);
		MoveAndSlide();
	}

	// Disable controls for the stick figure
	public void DisableControls()
	{
		SetPhysicsProcess(false);
	}

	public void EnableControls()
	{
		SetPhysicsProcess(true);
	}
}
