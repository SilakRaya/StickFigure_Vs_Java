using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// [CHANGES]
// - uses components for input, movement, jump, and gravity instead of having all the logic in this class.
// This makes it easier to manage and modify the behavior of the player character.

// 01/02/27 @x40Arcade
// Animation state set up

// [TO-DO]
// - some methods got removed and it will affect the other scripts that are using those methods.
// Need to update those scripts to use the new component-based approach.
public partial class Player : CharacterBody2D
{
	// Afk timer
	private Timer _afkTimer;
	
	// Use for halt
	private bool _wasWalking = false;
	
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

	private StickfigureVisuals _visuals;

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
		_visuals = GetNode<StickfigureVisuals>("StickfigureVisuals");
		_visuals.SetState(StickfigureVisuals.State.Idle);
		// 12/28/26
		
		// 01/02/27
		_afkTimer = GetNode<Timer>("AfkTimer");
		_afkTimer.Timeout += OnAfkTimeout;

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

		UpdateVisuals(direction);
	}

	

	private void UpdateVisuals(float direction)
	{
		//if (Input.IsActionJustPressed("Editor_Enter")) {
		//	_visuals.SetState(StickfigureVisuals.State.Coding);
		//} else if (Input.IsActionJustPressed("Editor_Exit")) {
		//	_visuals.SetState(StickfigureVisuals.State.CodingStop);
		//}
		
		// Check if character is airborne
		if (!IsOnFloor())
		{
			if (Velocity.Y < 0)
			{
				_visuals.SetState(StickfigureVisuals.State.Jump);
			}
			else
			{
				// This should be Jump Fall
				_visuals.SetState(StickfigureVisuals.State.Fall);
			}

			return;
		}

		// Character is grounded
		if (direction != 0)
		{
			if (direction > 0)
				_visuals.Scale = new Vector2(1, 1);
			else
				_visuals.Scale = new Vector2(-1, 1);

			_visuals.SetState(StickfigureVisuals.State.Walk);
		}
		else
		{
			// count
			if (!_afkTimer.IsStopped()) {
				
			}
			else {
				_afkTimer.Start();
			}
			
			if (_visuals.CurrentState != StickfigureVisuals.State.Afk1) {
				_visuals.SetState(StickfigureVisuals.State.Idle);
			}
		}
	}

	private void OnAfkTimeout()
	{
		_visuals.SetState(StickfigureVisuals.State.Afk1);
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
