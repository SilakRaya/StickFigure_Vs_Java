using Godot;
using System;

public partial class Crane : Node2D
{
	private AnimationPlayer _animPlayer;
	
	[Export(PropertyHint.Enum, "idle,hatch_open")]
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
}
