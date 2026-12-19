using Godot;
using System;

public partial class HurtBox : Node
{
    private Area2D _area;
    private CharacterBody2D _player;

	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
        _area = GetNode<Area2D>("%Spikes");
        _area.BodyEntered += OnBodyEntered;
	}

	private void OnBodyEntered(Node body)
    {
        if (body is Stickfigure stickfigure)
        {
            GD.Print($"HurtBox collided with {stickfigure.StickfigureName}");
            _player = GetNode<CharacterBody2D>("%Player");
            _player.Position = new Vector2(31, -251); // Reset player position
        }
    }
}
