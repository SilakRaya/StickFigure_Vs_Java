using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// This class is responsible for movement in X - Axis
public partial class MovementComponent : Node
{
	[Export] public float Speed = 900.0f;
	[Export] public float Acceleration = 1900.0f;

	public void Move(CharacterBody2D body, float direction, double delta) {
		float targetSpeed = direction * Speed;

		body.Velocity = new Vector2(
			Mathf.MoveToward(body.Velocity.X,targetSpeed,Acceleration * (float)delta),body.Velocity.Y);
	}
}
