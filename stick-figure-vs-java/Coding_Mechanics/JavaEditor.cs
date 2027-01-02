using Godot;
using System;

// @x40Arcade
// 01/02/27 - Added coding visuals
public partial class JavaEditor : Control
{
	// Coding visuals
	private StickfigureVisuals _visuals;
	
	// Atributes
	bool JavaEditorOn = false;
	
	// privates attributes
	private AnimationPlayer _anim;
	
	// Get the stickfigure
	[Export] private Player _stickfigure;
	
	// Editor attributes
	private CodeEdit _codeEdit;
	private RichTextLabel _output;
	private Button _runButton;
	
	// This is the code that the player writes
	private String rawCode;
	private String[] lines;

	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		// Animation stuff
		_anim = GetNode<AnimationPlayer>("AnimationPlayer");
		_anim.Play("Editor_Hide");
		
		
		
		// Editor stuff
		_codeEdit = GetNode<CodeEdit>("CanvasLayer/Editor/CodeEdit");
		_output = GetNode<RichTextLabel>("CanvasLayer/Editor/Output");
		_runButton = GetNode<Button>("CanvasLayer/Editor/CenterContainer/RunButton");
		
		// Making the code editable
		_codeEdit.Editable = true;
		_codeEdit.FocusMode = Control.FocusModeEnum.All;
		_codeEdit.MouseFilter = Control.MouseFilterEnum.Stop;
		
		// Indention to make it feel like coding in java
		// [Feature Problem] 12/23/26 need to figure this one out 
		// might make a custom method for this one
		_codeEdit.GuiInput += OnCodeEditInput;
		_codeEdit.IndentSize = 4;
		
		// Run button
		_runButton.Pressed += OnRunPressed;
	}

	// toggles the Java Editor on and off when the "editor" action is pressed
	public override void _Input(InputEvent @event)
	{
		if (!@event.IsActionPressed("editor", false)) return;

		JavaEditorOn = !JavaEditorOn;

		if (JavaEditorOn) {
			_anim.Play("Editor_Enter");
			_stickfigure.DisableControls();
		}
		else {
			_anim.Play("Editor_Exit");
			_stickfigure.EnableControls();
		}
		GetViewport().SetInputAsHandled();
	}
	
	// Methods
	public void OnRunPressed() {
		LevelOne();

	}
	
	// the method should check if the player writes the correct code
	// each methods checks specific line the code is already premade
	// to make the player thinks they are coding
	/*
	public class Main {// Level one
		public static void main(String [] args) {// Level two
			System.out.println("Hello world");// Level three
		}// Level two
	}// Level one

	*/
	// for testing purposes we will start at level one
	// Level one - The class
	public void LevelOne() {
		// what the player wrote
		rawCode = _codeEdit.Text;
		// What this does is seperate each string to smaller pieces
		// it is kinda like number you see on the left
		lines = rawCode.Split('\n');
		
		
		if (lines[0].Trim() == "public class Main {") {
			GD.Print("Line 1 correct!");
			_output.Text = "Correct! Class declaration accepted.";
		} else {
			GD.Print("Line 1 Incorrect!");
			_output.Text = "Error: Incorrect class declaration.";
		}
	}
	// Level two - The main
	public void LevelTwo() {
		
	}
	// Level three - Sysout hello world
	public void LevelThree() {
		
	}
	
	// Custom Indention lmao help
	/*
		[FEATURE] [TASK]
		This one doesn't have a auto dedent on this -> }
	*/
	private void OnCodeEditInput(InputEvent @event)
	{
		if (@event is InputEventKey key &&
			key.Pressed &&
			!key.Echo &&
			(key.Keycode == Key.Enter || key.Keycode == Key.KpEnter))
		{
			int currentLine = _codeEdit.GetCaretLine();

			string line = _codeEdit.GetLine(currentLine);

			// Count existing spaces
			int indentation = line.Length - line.TrimStart().Length;

			// Add another indentation level after {
			if (line.TrimEnd().EndsWith("{"))
			{
				indentation += 4;
			}

			string spaces = new string(' ', indentation);

			_codeEdit.InsertTextAtCaret("\n" + spaces);

			// Prevent the default Enter behavior
			_codeEdit.AcceptEvent();
		}
	}
}
