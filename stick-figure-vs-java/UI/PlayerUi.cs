//using Godot;
//
//// Current version - 12-26-26 @x40Arcade
//// [CHANGES]
//// - Added a HealthComponent to manage the player's health and display it in the UI.
//public partial class PlayerUi : Control
//{
//	[Export] public Player _player;
//	private Label _healthLabel;
//	private HealthComponent _health;
//	private Control _playerUI;
//	
//	public override void _Ready()
//	{
//		//// this doesn't work because the node it is referencing is not in the same scene
//		//// the solution i am thinking is just get the player instead using export
//		////_health = GetNode<HealthComponent>("HealthComponent");
//		//_healthLabel = GetNode<Label>("Health");
//		//
//		//if (_health == null) {
//		//	return;
//		//}
//		//
//		//UpdateHealthText();
//		//_health.HealthChangesEventHandler() += UpdateHealthText();
//	}
//
//	public override void _ExitTree()
//	{
//	//	if (_health != null) {
//	//		_health.HealthChanged -= UpdateHealthText();
//	//	}
//	//}
//	//
//	//private void UpdateHealthText(float hp)
//	//{
//	//	_healthLabel.Text = $"Health: {hp}";
//	//}
//}
