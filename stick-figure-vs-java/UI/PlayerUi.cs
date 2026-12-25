using Godot;

public partial class PlayerUi : Control
{
	[Export] private Stickfigure _player;
	private Label _healthLabel;

	public override void _Ready()
	{
		_healthLabel = GetNode<Label>("%Health");
		UpdateHealthText();
	}

	public override void _PhysicsProcess(double delta)
	{
		UpdateHealthText();
	}

	private void UpdateHealthText()
	{
		if (_player != null && _healthLabel != null)
		{
			_healthLabel.Text = $"Health: {_player.Health}";
		}
	}
}
