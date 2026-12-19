using Godot;
using System;

public partial class MainMenu : Control
{
	private Button _newGameButton, _settingsButton, _creditsButton, _exitButton;

	[Export] public string text;

    // Called when the node enters the scene tree for the first time.
    public override void _Ready()
	{
		GD.Print("MainMenu ready");
		PrintText(text);
        ButtonManager();
    }

	// Called every frame. 'delta' is the elapsed time since the previous frame.
	public override void _Process(double delta)
	{
	}

	public void ButtonManager()
	{
        _newGameButton = GetNode<Button>("%NewGame");
        _newGameButton.Pressed += NewGamePressed;

        _settingsButton = GetNode<Button>("%Settings");
        _settingsButton.Pressed += SettingsPressed;

        _creditsButton = GetNode<Button>("%Credits");
        _creditsButton.Pressed += CreditsPressed;

        _exitButton = GetNode<Button>("%Exit");
        _exitButton.Pressed += ExitPressed;
    }

	// New Game Button
	private void NewGamePressed()
	{
		GD.Print("New Game Button Pressed!");
		GetTree().ChangeSceneToFile("res://Character_Creation/Character_Creation.tscn");
    }

	// Settings
	private void SettingsPressed()
    {
        GD.Print("Settings Button Pressed!");
		GetTree().ChangeSceneToFile("res://MainMenu/settings.tscn");
    }

    // Credits
    private void CreditsPressed()
    {
        GD.Print("Credits Button Pressed!");
		GetTree().ChangeSceneToFile("res://MainMenu/credits.tscn");
    }

	// Exit
	private void ExitPressed()
	{
		GD.Print("Exit Button Pressed!");
		GetTree().Quit();
	}

	// This is just for study
	private void PrintText(String text)
    {
		if (text == null || text.Length == 0)
		{
			GD.Print("Text is null or empty");
        }
		else
		{
            GD.Print(text);
        }
    }
}
