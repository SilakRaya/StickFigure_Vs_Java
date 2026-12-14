extends Node2D

@export var line_width: float = 8.0
@export var line_color: Color = Color.BLACK
@export var min_point_distance: float = 5.0
@export var path_tolerance: float = 30.0

# Path
@onready var body_paths_container: Node2D = %BodyPaths

var current_line: Line2D = null
var active_path: Path2D = null

func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# find an active path
		active_path = _get_closest_valid_path(event.position)
		if (active_path != null) :
			_start_new_line(event.position)
		else:
			current_line = null
			active_path = null
			
	elif event is InputEventMouseMotion and current_line != null and active_path != null:
		# Keep body parts in check
		if not _is_within_specific_path(event.position, active_path):
			current_line = null
			active_path = null
			return
		
		var last_point = current_line.get_point_position(current_line.get_point_count() - 1)
		if event.position.distance_to(last_point) >= min_point_distance:
			current_line.add_point(event.position)

func _get_closest_valid_path(global_pos: Vector2) -> Path2D:
	var best_path: Path2D = null
	var shortest_dist: float = path_tolerance
	
	for child in body_paths_container.get_children():
		if child is Path2D:
			var local_pos: Vector2 = child.to_local(global_pos)
			var closest_point: Vector2 = child.curve.get_closest_point(local_pos)
			var dist: float = local_pos.distance_to(closest_point)
			
			if dist <= shortest_dist:
				shortest_dist = dist
				best_path = child
				
	return best_path

func _is_within_specific_path(global_pos: Vector2, path: Path2D) -> bool:
	var local_pos: Vector2 = path.to_local(global_pos)
	var closest_point: Vector2 = path.curve.get_closest_point(local_pos)
	return local_pos.distance_to(closest_point) <= path_tolerance

func _start_new_line(start_pos: Vector2) -> void:
	current_line = Line2D.new()
	current_line.width = line_width
	current_line.default_color = line_color
	
	current_line.joint_mode = Line2D.LINE_JOINT_ROUND
	current_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	current_line.end_cap_mode = Line2D.LINE_CAP_ROUND
	
	add_child(current_line)
	current_line.add_point(start_pos)
	
