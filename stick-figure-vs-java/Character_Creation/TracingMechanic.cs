
using Godot;
using System.Collections.Generic;

public partial class TracingMechanic : Node2D
{
    // Drawing settings
    [Export] public float LineWidth = 15.0f;
    [Export] public Color LineColor = Colors.Black;
    [Export] public float MinPointDistance = 3.0f;
    [Export] public float PathTolerance = 30.0f;

    // Circle snapping
    [Export] public float MaxSnapDistance = 15.0f;

    // Body part tracking
    private List<string> completedParts = new List<string>();

    [Export] public int TotalParts = 6;
    [Export] public float MinTracingLength = 50.0f;  // Minimum length the user must trace
    [Export] public float MinTracingCoverage = 0.7f;  // Minimum % of path that must be traced (0-1)

    // Signals
    [Signal]
    public delegate void PartCompletedEventHandler(string partName);

    [Signal]
    public delegate void AllPartsCompletedEventHandler();

    // Node references
    private Node2D BodyPathsContainer { get; set; }

    private Line2D currentLine = null;
    private Path2D activePath = null;

    public override void _Ready()
    {
        BodyPathsContainer = GetNode<Node2D>("%BodyPaths");
    }

    // INPUT HANDLING
    public override void _UnhandledInput(InputEvent @event)
    {
        Vector2 globalMouse = GetGlobalMousePosition();

        // START / FINISH DRAWING
        if (@event is InputEventMouseButton mouseButton)
        {
            if (mouseButton.ButtonIndex == MouseButton.Left)
            {
                if (mouseButton.Pressed)
                {
                    activePath = GetClosestValidPath(globalMouse);

                    if (activePath != null)
                    {
                        StartNewLine(globalMouse, activePath);
                    }
                }
                else
                {
                    // FINISH DRAWING
                    if (currentLine != null && activePath != null)
                    {
                        if (IsValidTracing(currentLine, activePath))
                        {
                            CompletePart(activePath);
                        }
                        else
                        {
                            GD.Print("Tracing incomplete! You need to trace more of the path.");
                            // Remove the incomplete line
                            currentLine.QueueFree();
                        }
                    }

                    currentLine = null;
                    activePath = null;
                }
            }
        }

        // CONTINUE DRAWING
        else if (@event is InputEventMouseMotion)
        {
            if (currentLine == null || activePath == null)
                return;

            // Check distance from guide
            Vector2 pathLocalMouse = activePath.ToLocal(globalMouse);

            Vector2 closestPoint = activePath.Curve.GetClosestPoint(pathLocalMouse);

            float distance = pathLocalMouse.DistanceTo(closestPoint);

            if (distance > PathTolerance)
                return;

            // Snap cursor to guide
            Vector2 snappedGlobal = activePath.ToGlobal(closestPoint);

            Vector2 snappedLocal = ToLocal(snappedGlobal);

            // Avoid unnecessary points
            int lastIndex = currentLine.GetPointCount() - 1;

            Vector2 lastPoint = currentLine.GetPointPosition(lastIndex);

            // Circle snapping
            float snapDistance = snappedLocal.DistanceTo(lastPoint);

            if (snapDistance >= MinPointDistance)
            {
                if (snapDistance <= MaxSnapDistance)
                {
                    currentLine.AddPoint(snappedLocal);
                }
            }
        }
    }


    // GET CLOSEST VALID PATH
    private Path2D GetClosestValidPath(Vector2 globalPos)
    {
        Path2D bestPath = null;

        float shortestDist = PathTolerance;

        foreach (Node child in BodyPathsContainer.GetChildren())
        {
            if (child is Path2D path && path.Curve != null)
            {
                Vector2 localPos = path.ToLocal(globalPos);

                Vector2 closestPoint = path.Curve.GetClosestPoint(localPos);

                float dist = localPos.DistanceTo(closestPoint);

                if (dist <= shortestDist)
                {
                    shortestDist = dist;
                    bestPath = path;
                }
            }
        }

        return bestPath;
    }


    // START NEW LINE
    private void StartNewLine(Vector2 globalStartPos, Path2D path)
    {
        currentLine = new Line2D();

        currentLine.Width = LineWidth;
        currentLine.DefaultColor = LineColor;

        currentLine.JointMode = Line2D.LineJointMode.Round;
        currentLine.BeginCapMode = Line2D.LineCapMode.Round;
        currentLine.EndCapMode = Line2D.LineCapMode.Round;

        AddChild(currentLine);

        currentLine.AddPoint(GetSnappedLocalPos(globalStartPos, path));
    }


    // GET SNAPPED LOCAL POSITION
    private Vector2 GetSnappedLocalPos(Vector2 globalPos, Path2D path)
    {
        Vector2 pathLocalPos = path.ToLocal(globalPos);

        Vector2 closestOnCurve = path.Curve.GetClosestPoint(pathLocalPos);

        Vector2 globalCurvePos = path.ToGlobal(closestOnCurve);

        return ToLocal(globalCurvePos);
    }


    // VALIDATE TRACING
    private bool IsValidTracing(Line2D drawnLine, Path2D guidePath)
    {
        // Check if line has enough points
        if (drawnLine.GetPointCount() < 2)
            return false;

        // Calculate total drawn length
        float drawnLength = 0.0f;
        for (int i = 1; i < drawnLine.GetPointCount(); i++)
        {
            Vector2 prev = drawnLine.GetPointPosition(i - 1);
            Vector2 curr = drawnLine.GetPointPosition(i);
            drawnLength += prev.DistanceTo(curr);
        }

        // Check minimum length
        if (drawnLength < MinTracingLength)
            return false;

        // Check if traced path covers enough of the guide path
        float guideCurveLength = guidePath.Curve.GetBakedLength();
        if (drawnLength < (guideCurveLength * MinTracingCoverage))
            return false;

        return true;
    }


    // COMPLETE BODY PART
    private void CompletePart(Path2D path)
    {
        string partName = path.Name;

        // Prevent duplicate completion
        if (completedParts.Contains(partName))
            return;

        completedParts.Add(partName);

        GD.Print("Completed: ", partName);

        GD.Print("Progress: ", completedParts.Count, "/", TotalParts);

        EmitSignal(SignalName.PartCompleted, partName);

        // Check completion
        if (completedParts.Count >= TotalParts)
        {
            GD.Print("STICKFIGURE COMPLETED!");

            // Update the Global autoload's GDScript property.
            GetNode<Node>("/root/Global").Set("finished_tracing", true);

            EmitSignal(SignalName.AllPartsCompleted);
        }
    }
}
