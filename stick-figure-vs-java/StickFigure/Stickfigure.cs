using Godot;
using System;

public partial class Stickfigure : CharacterBody2D
{
    // Attributes
    [Export]
    public string StickfigureName { get; set; }

    [Export]
    public float Health { get; set; } = 100.0f;

    [Export]
    public float Stamina { get; set; }

    [Export]
    public Color StickfigureColor { get; set; }

    //private Node2D _visuals;
    //private AnimationPlayer _anim;
    public const float WalkingSpeed = 600.0f;

    public const float RunningSpeed = 900.0f;

    public const float JumpVelocity = -600.0f;

    // This method runs when it enters the scene
    public override void _Ready()
    {
        //_visuals = GetNode<Node2D>("%Visuals");
        //_anim = GetNode<AnimationPlayer>("%AnimationPlayer");

        if (StickfigureName == null)
        {
            StickfigureName = "Bob";
        }

        DisplayStatus();
    }

    public override void _PhysicsProcess(double delta)
    {
        Vector2 velocity = Velocity;

        if (!IsOnFloor())
        {
            velocity += GetGravity() * (float)delta;
        }

        if (Input.IsActionJustPressed("jump") && IsOnFloor())
        {
            velocity.Y = JumpVelocity;
        }

        float direction = Input.GetAxis("left", "right");

        if (direction != 0)
        {
            if (Input.IsActionPressed("run"))
            {
                velocity.X = direction * RunningSpeed;
            }
            else
            {
                velocity.X = direction * WalkingSpeed;
            }

            // Flip sprite based on direction
            //Vector2 visualsScale = _visuals.Scale;
            //visualsScale.X = Mathf.Sign(direction);
            //_visuals.Scale = visualsScale;
            //_anim.Play("walk");
        }
        else
        {
            velocity.X = Mathf.MoveToward(velocity.X, 0, WalkingSpeed);
            //_anim.Play("idle");
        }

        Velocity = velocity;
        MoveAndSlide();
    }

    /// <summary>
    /// This method is used to heal the player
    /// </summary>
    /// <param name="amount">The amount of health to restore</param>
    public void Heal(float amount)
    {
        Health += amount;
    }

    /// <summary>
    /// This method is used to take damage
    /// </summary>
    /// <param name="amount">The amount of damage player takes</param>
    public void Damage(float amount)
    {
        Health -= amount;
        GD.Print($"{StickfigureName} took {amount} damaged! Current health: {Health}");

        if (Health == 0)
        {
            GD.Print($"Player {StickfigureName} dies!");
            GetTree().ChangeSceneToFile("res://StickFigure/game_over.tscn");
        }
    }

    public void DisplayStatus()
    {
        GD.Print($"Name : {StickfigureName}");
        GD.Print($"Color : {StickfigureColor}");
        GD.Print($"Health : {Health}");
        GD.Print($"Stamina : {Stamina}");
    }
}
