using Godot;
using System;

public partial class JavaEditor : Control
{
	bool JavaEditorOn = false;
	private AnimationPlayer _anim;
	
	// Called when the node enters the scene tree for the first time.
	public override void _Ready()
	{
		_anim = GetNode<AnimationPlayer>("AnimationPlayer");
		_anim.Play("Editor_Hide");
	}
	
	public override void _Input(InputEvent @event)
	{
		if (!@event.IsActionPressed("editor", false)) return;
		
		JavaEditorOn = !JavaEditorOn;
		
		if (JavaEditorOn) {
			_anim.Play("Editor_Enter");
		}
		else {
			_anim.Play("Editor_Exit");
		}
		
		GetViewport().SetInputAsHandled();
	}
}
