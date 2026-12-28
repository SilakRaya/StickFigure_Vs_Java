using Godot;
using System;

public partial class IdleTest : Node2D
{
	private AnimationPlayer _player;

	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		PlayIdleTwo();
	}// end of ready
	
	public void IdleRandom() {
		int roll = GD.RandRange(1, 3);
		
		_player = GetNode<AnimationPlayer>("AnimationPlayer");
		
		switch (roll) {
			case 1:
				_player.Play("IdleOne");
				break;
			case 2:
				_player.Play("IdleTwo");
				break;
		}// end of switch
	}// end of IdleRandom
	
	public void PlayIdleOne() {
		_player = GetNode<AnimationPlayer>("AnimationPlayer");
		_player.Play("IdleOne");
	}
	
	public void PlayIdleTwo() {
		_player = GetNode<AnimationPlayer>("AnimationPlayer");
		_player.Play("IdleTwo");
	}
}
