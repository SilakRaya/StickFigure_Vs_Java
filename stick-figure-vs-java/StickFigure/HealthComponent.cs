using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// [CHANGES]
// - Just use signal bro
public partial class HealthComponent : Node
{
	[Export] public float Health = 100.0f;
	
	// Heals the player
	public void Heal(float amount) {
		// Catch dem errors lol
		if (amount > 0) {
			Health += amount;
			GD.Print($"Player heals {amount}");
		} else {
			GD.Print("What are healing air?");
		}
	}
	
	public float GetHealth() {
		return Health;
	}

}
