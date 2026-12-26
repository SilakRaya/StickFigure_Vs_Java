using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// This class is responsible for falling
public partial class GravityComponent : Node
{
	[Export] public float Gravity = 1500.0f;

	public void ApplyGravity(CharacterBody2D body, double delta) {
		if (!body.IsOnFloor()) {
			body.Velocity += Vector2.Down * Gravity * (float)delta;
		}
	}

}
