using Godot;
using System;

public partial class Crane : Node2D
{
	private AnimationPlayer _animPlayer;
	
	[Export(PropertyHint.Enum, "idle,hatch_open,hatch_move,hatch_move_halt")]
	public string SelectedAnimation { get; set;} = "idle";
	
	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		_animPlayer = GetNode<AnimationPlayer>("AnimationPlayer");
		if (_animPlayer != null && _animPlayer.HasAnimation(SelectedAnimation))
		{
			_animPlayer.Play(SelectedAnimation);
		}
	}
	
	public async void PlayAnimation(string animationName)
	{
		if (_animPlayer != null && _animPlayer.HasAnimation(animationName))
		{
			SelectedAnimation = animationName;
			_animPlayer.Play(SelectedAnimation);
			await ToSignal(_animPlayer, AnimationPlayer.SignalName.AnimationFinished);
			_animPlayer.Play("idle");
		}
	}
}
