using Godot;
using System;

public partial class Medkit : Node2D
{
	private Sprite2D _sprite;
	private Area2D _area;
	private float _heal = 10f;
	private Label _label;
	
	private Stickfigure _playerInRange = null;
	private bool _isUsed = false;
	
	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		_sprite = GetNode<Sprite2D>("MedkitImage");
		_area = GetNode<Area2D>("Area2D");
		_label = GetNode<Label>("%Label");
		
		_area.BodyEntered += OnBodyEntered;
		_area.BodyExited += OnBodyExited;
		
		_label.Visible = false;
		_sprite.Visible = true;
	}
	
	public override void _UnhandledInput(InputEvent @event)
	{
		if (_isUsed || _playerInRange == null) return;
		
		if (@event.IsActionPressed("Interact"))
		{
			GD.Print($"{_playerInRange.StickfigureName} healed 10HP!");
			_playerInRange.Heal(_heal);
			DisableMedkit();
		}
	}
	
	private void OnBodyEntered(Node2D body) 
	{
		if (_isUsed) return;
		
		if (body is Stickfigure stickfigure) {
			_playerInRange = stickfigure;
			_label.Visible = true;
		}
		
	}
	
	private void OnBodyExited(Node2D body) 
	{
		if (body == _playerInRange)
		{
			_playerInRange = null;
			_label.Visible = false;
		}
	}

	public void DisableMedkit()
	{
		_isUsed = true;
		_sprite.Visible = false;
		_label.Visible = false;
		_area.SetDeferred(Area2D.PropertyName.Monitoring, false);
	}
	
	public void EnabledMedkit()
	{
		_isUsed = false;
		_sprite.Visible = true;
		_area.SetDeferred(Area2D.PropertyName.Monitoring, true);
	}
}
