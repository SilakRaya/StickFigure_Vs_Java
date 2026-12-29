using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// This class is responsible for reading what the player wants to do
public partial class InputComponent : Node
{
	public float GetDirection() {
		return Input.GetAxis("left", "right");
	}

	public bool IsJumpPressed() {
		return Input.IsActionJustPressed("jump");
	}
}
