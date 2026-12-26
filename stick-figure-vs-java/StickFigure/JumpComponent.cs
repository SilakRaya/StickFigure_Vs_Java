using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// This class is responsible for the Y - axis
public partial class JumpComponent : Node
{
	[Export] public float JumpVelocity = 400.0f;

	public void Jump(CharacterBody2D body, bool jumpPressed) {
		if (jumpPressed && body.IsOnFloor()) {
			body.Velocity = new Vector2(body.Velocity.X, -JumpVelocity);
		}
	}
}
