using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// [CHANGES]
// - switched Stickfiguret to Player
// - Line 26 has been disabled for now as well
public partial class HurtBox : Node
{
	private Area2D _area;
	private CharacterBody2D _player;
	private float damage;
	private Medkit _medkit;
	
	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		damage = 10;
		SetUpLasers();
	}
	
	private void OnBodyEntered(Node body) 
	{
		if (body is Player stickfigure)
		{
			GD.Print($"{stickfigure.StickfigureName} diad to a laser!");
			//stickfigure.Damage(damage);
			
			_player = GetNode<CharacterBody2D>("%Player");
			_player.Position = new Vector2(31, -251);
			
			//_medkit = GetNode<Medkit>("Medkit");
			//_medkit.EnabledMedkit();
		}
	}// end of OnBodyEntered method
	
	private void SetUpLasers()
	{
		_area = GetNode<Area2D>("%Lasers");
		_area.BodyEntered += OnBodyEntered;
	}
}
