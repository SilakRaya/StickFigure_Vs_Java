using Godot;
using System;

// Current version - 12-26-26 @x40Arcade
// [Changes]
// - For now i disabled line 38 since the player doesn't have that method for now
// - THis has been removed as well in the ActOne for now this literally has no uses yet

// [TO-DO]
// - Make an component in Player to set this up better
public partial class Medkit : Node2D
{
	private Sprite2D _sprite;
	private Sprite2D _healthUI;
	private Area2D _area;
	private float _heal = 10f;

	private Player _playerInRange = null;
	private bool _isUsed = false;

	// 12-26-26 @x40Arcade
	// The new health component
	private HealthComponent _healthComponent;

	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		_sprite = GetNode<Sprite2D>("MedkitImage");
		_healthUI = GetNode<Sprite2D>("HealthUI");
		_area = GetNode<Area2D>("Area2D");

		_area.BodyEntered += OnBodyEntered;
		_area.BodyExited += OnBodyExited;

		_healthUI.Visible = false;
		_sprite.Visible = true;
	}

	public override void _UnhandledInput(InputEvent @event)
	{
		if (_isUsed || _playerInRange == null) return;

		if (@event.IsActionPressed("Interact"))
		{
			GD.Print($"{_playerInRange.StickfigureName} healed 10HP!");
			_healthComponent.Heal(_heal);
			DisableMedkit();
		}
	}

	private void OnBodyEntered(Node2D body)
	{
		if (_isUsed) return;

		if (body is Player stickfigure) {
			_playerInRange = stickfigure;
			_healthUI.Visible = true;
		}

	}

	private void OnBodyExited(Node2D body)
	{
		if (body == _playerInRange)
		{
			_playerInRange = null;
			_healthUI.Visible = false;
		}
	}

	public void DisableMedkit()
	{
		_isUsed = true;
		_sprite.Visible = false;
		_healthUI.Visible = false;
		_area.SetDeferred(Area2D.PropertyName.Monitoring, false);
	}

	public void EnabledMedkit()
	{
		_isUsed = false;
		_healthUI.Visible = true;
		_sprite.Visible = true;
		_area.SetDeferred(Area2D.PropertyName.Monitoring, true);
	}
}
