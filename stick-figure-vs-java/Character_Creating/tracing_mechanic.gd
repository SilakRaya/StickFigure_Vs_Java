
extends Node2D

@export var line_width: float = 8.0
@export var line_color: Color = Color.BLACK
@export var min_point_distance: float = 3.0
@export var path_tolerance: float = 30.0

# for circle
@export var max_snap_distance: float = 15.0

# Body part tracking
var completed_parts: Array[String] = []

var total_parts: int = 6

signal part_completed(part_name: String)
signal all_parts_completed

@onready var body_paths_container: Node2D = %BodyPaths

var current_line: Line2D = null
var active_path: Path2D = null

func _unhandled_input(event: InputEvent) -> void:
	var global_mouse: Vector2 = get_global_mouse_position()

	# START DRAWING
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_LEFT:
			if event.pressed:
				active_path = _get_closest_valid_path(global_mouse)
				if active_path != null:
					_start_new_line(global_mouse, active_path)

			else:
				# FINISH DRAWING
				if current_line != null and active_path != null:
					complete_part(active_path)
				
				current_line = null
				active_path = null

	# CONTINUE DRAWING
	elif event is InputEventMouseMotion:
		if current_line == null or active_path == null:
			return
		# Check whether cursor is close enough to the guide
		var path_local_mouse: Vector2 = active_path.to_local(global_mouse)
		var closest_point: Vector2 = active_path.curve.get_closest_point(
			path_local_mouse
		)

		var distance: float = path_local_mouse.distance_to(closest_point)
		if distance > path_tolerance:
			return

		# Snap cursor to guide
		var snapped_global: Vector2 = active_path.to_global(closest_point)
		var snapped_local: Vector2 = to_local(snapped_global)

		# Avoid adding unnecessary points
		var last_point: Vector2 = current_line.get_point_position(
			current_line.get_point_count() - 1
		)

		#Circle snapping
		var snap_distance = snapped_local.distance_to(last_point)
		if snap_distance >= min_point_distance:
			if snap_distance <= max_snap_distance:
				current_line.add_point(snapped_local)


func _get_closest_valid_path(global_pos: Vector2) -> Path2D:

	var best_path: Path2D = null
	var shortest_dist: float = path_tolerance

	for child in body_paths_container.get_children():

		if child is Path2D and child.curve != null:

			var local_pos: Vector2 = child.to_local(global_pos)

			var closest_point: Vector2 = child.curve.get_closest_point(local_pos)

			var dist: float = local_pos.distance_to(closest_point)

			if dist <= shortest_dist:
				shortest_dist = dist
				best_path = child

	return best_path


func _start_new_line(global_start_pos: Vector2, path: Path2D) -> void:

	current_line = Line2D.new()

	current_line.width = line_width
	current_line.default_color = line_color

	current_line.joint_mode = Line2D.LINE_JOINT_ROUND
	current_line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	current_line.end_cap_mode = Line2D.LINE_CAP_ROUND

	add_child(current_line)

	current_line.add_point(_get_snapped_local_pos(global_start_pos, path))


func _get_snapped_local_pos(global_pos: Vector2, path: Path2D) -> Vector2:

	var path_local_pos: Vector2 = path.to_local(global_pos)

	var closest_on_curve: Vector2 = path.curve.get_closest_point(path_local_pos)

	var global_curve_pos: Vector2 = path.to_global(closest_on_curve)

	return to_local(global_curve_pos)

func complete_part(path: Path2D) -> void:
	var part_name: String = path.name
	# Prevent duplicate completion
	if completed_parts.has(part_name):
		return

	completed_parts.append(part_name)

	print("Completed: ", part_name)
	print("Progress: ", completed_parts.size(), "/", total_parts)

	part_completed.emit(part_name)

	# Check if everything is completed
	if completed_parts.size() >= total_parts:
		print("STICKFIGURE COMPLETED!")
		Global.finished_tracing = true
		all_parts_completed.emit()
