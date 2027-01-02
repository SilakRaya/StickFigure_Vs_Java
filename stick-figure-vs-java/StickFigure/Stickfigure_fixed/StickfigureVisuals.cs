using Godot;
using System;

// 01/02/27 @x40Arcade ver 1
/*


Idle - 0 - The main idle animation when the player doesn't move

IdleAnim - 1/2/3 - A branch of Idle - 0 it plays unique animation alternately or randomly

Walk - 1 - When the player presses the arrow key right or left

Walk halt - 2 - This only plays if the player suddenly releases the key [Optional]

Run - 3 - This animation only plays when the player presses the shift key

Run halt - 4 - This animation plays when the player let go of the shift key

Jump - 5 - Plays when the spacebar is pressed

Fall - 6 - Plays when the player is falling

Coding - 7 - This plays when the player presses Q to open up the coding scene

Coding Stop - 8 - This plays when the player transition to the coding to the level scene indicating the player stopped coding

Afk - 9 - This plays when the player does not move for more than 5 - 10 secs with the us of Timer node

AfkAnim 1/2/3 - Similarly to the Idle it has unique animation as well
*/
public partial class StickfigureVisuals : Node2D
{
	private AnimationPlayer _play;
	private readonly Random _rand = new Random();
	public State CurrentState => _state;

	public enum State
	{
		Idle,
		Jump,
		Run,
		RunHalt,
		Walk,
		WalkHalt,
		Fall,
		Coding,
		CodingStop,
		Afk1
	}

	[Export] private State _state = State.Idle;

	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		_play = GetNode<AnimationPlayer>("AnimationPlayer");

		switch (_state)
		{
			case State.Idle:
				PlayIdle();
				break;
			case State.Jump:
				_play.Play("Jump");
				break;
			case State.Run:
				_play.Play("Run");
				break;
			case State.RunHalt:
				_play.Play("RunHalt");
				break;
			case State.Walk:
				_play.Play("Walk");
				break;
			case State.Fall:
				_play.Play("Fall");
				break;
			case State.Coding:
				_play.Play("Coding");
				break;
			case State.CodingStop:
				_play.Play("CodingStop");
				break;
			case State.Afk1:
				PlayAfk();
				break;
		}// End of switch
	}// End of _Ready

	/// <summary>
	/// This method is used for setting up the state of the visual
	/// </summary>
	/// <param name="state"></param>
	
public void SetState(State state)
{
	// Prevent replaying the same animation
	if (_state == state)
		return;

	// Update current state
	_state = state;

	// Play animation based on state
	switch (_state)
	{
		case State.Idle:
			PlayIdle();
			break;

		case State.Walk:
			_play.Play("Walk");
			break;

		case State.WalkHalt:
			PlayWalkHalt();
			break;

		case State.Run:
			_play.Play("Run");
			break;

		case State.RunHalt:
			_play.Play("RunHalt");
			break;

		case State.Jump:
			_play.Play("Jump");
			break;

		case State.Fall:
			_play.Play("Fall");
			break;

		case State.Coding:
			_play.Play("Coding");
			break;

		case State.CodingStop:
			_play.Play("CodingStop");
			break;

		case State.Afk1:
			PlayAfk();
			break;
	}
}

	/// <summary>
	///  This method plays a random idle animation from the IdleAnim 1/2/3 branch of the Idle - 0 animation
	/// </summary>
	private void PlayIdle()
	{
		int roll = _rand.Next(1, 4); // Generates a random number between 1 and 3

		if (roll == 1)
		{
			_play.Play("Idle1");

		}
		else if (roll == 2)
		{
			_play.Play("Idle2");
		}
		else if (roll == 3)
		{
			_play.Play("Idle3");
		}
	}// End of PlayIdle

	// Wait for the animation to be finished
	public async void PlayWalkHalt()
	{
		_play.Play("WalkHalt");

		await ToSignal(_play, AnimationPlayer.SignalName.AnimationFinished);

		SetState(State.Idle);
	}

	/// <summary>
	/// This has more animation, but as of right now there is only one animation
	/// </summary>
	private void PlayAfk()
	{
		//int roll = _rand.Next(1, 4); // Generates a random number between 1 and 3
		_play.Play("Afk1");
	}

}// End of class
