@tool
extends RefCounted
class_name CSharpApiCache

## Scrapes Godot's ClassDB + built-in C# Godot structs/helpers and parses project .cs files
## to provide context-aware PascalCase C# autocomplete and type resolution in pure GDScript.

const KIND_CLASS := CodeEdit.KIND_CLASS
const KIND_FUNCTION := CodeEdit.KIND_FUNCTION
const KIND_VARIABLE := CodeEdit.KIND_VARIABLE
const KIND_MEMBER := CodeEdit.KIND_MEMBER
const KIND_SIGNAL := CodeEdit.KIND_SIGNAL
const KIND_ENUM := CodeEdit.KIND_ENUM
const KIND_CONSTANT := CodeEdit.KIND_CONSTANT
const KIND_PLAIN_TEXT := CodeEdit.KIND_PLAIN_TEXT

## All ClassDB class names (PackedStringArray)
var engine_classes: PackedStringArray = PackedStringArray()
## Fast lookup set: class_name -> true
var class_set: Dictionary = {}
## class_name -> parent_class_name
var parent_map: Dictionary = {}
## class_name -> Array[Dictionary] of direct members:
## { "name": String, "insert": String, "kind": int, "return_type": String, "detail": String }
var class_members: Dictionary = {}
## Resolved cache (including inherited members): class_name -> Array[Dictionary]
var resolved_members_cache: Dictionary = {}
## Resolved member return-type lookup: class_name -> { member_name: return_type }
var member_type_cache: Dictionary = {}

## Workspace .cs parsed cache:
## file_path -> { "mtime": int, "classes": Array[String], "base_map": Dictionary, "members_by_class": Dictionary, "methods": Array[String], "fields": Dictionary }
var project_cs_cache: Dictionary = {}

## Compiled RegEx patterns for fast C# parsing
var _rx_class: RegEx
var _rx_method: RegEx
var _rx_typed_decl: RegEx
var _rx_var_new: RegEx
var _rx_var_generic: RegEx
var _rx_var_as: RegEx
var _rx_var_assign: RegEx
var _rx_foreach: RegEx
var _rx_param: RegEx

var is_built: bool = false


func build() -> void:
	if is_built:
		return
	_compile_regexes()
	_scrape_class_db()
	_register_csharp_builtins()
	scan_project_cs_files("res://")
	is_built = true


func _compile_regexes() -> void:
	_rx_class = RegEx.new()
	_rx_class.compile("\\b(?:class|struct|interface|enum)\\s+([A-Za-z_][A-Za-z0-9_]*)(?:\\s*:\\s*([A-Za-z_][A-Za-z0-9_<>.,\\s]*))?")

	_rx_method = RegEx.new()
	_rx_method.compile("(?:public|private|protected|internal|static|virtual|override|async|partial|\\s)+([A-Za-z_][A-Za-z0-9_<>\\[\\]?]*)\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*\\(([^)]*)\\)")

	_rx_typed_decl = RegEx.new()
	_rx_typed_decl.compile("(?:^|[;\\{\\}\\(\\s])(?:(?:public|private|protected|internal|static|readonly|const)\\s+)*([A-Za-z_][A-Za-z0-9_<>\\[\\]?]*)\\s+(@?[A-Za-z_][A-Za-z0-9_]*)\\s*(?:=|;|\\)|\\{)")

	_rx_var_new = RegEx.new()
	_rx_var_new.compile("\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*new\\s+([A-Za-z_][A-Za-z0-9_]*)")

	_rx_var_generic = RegEx.new()
	_rx_var_generic.compile("\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*[^;]*?<([A-Za-z_][A-Za-z0-9_]*)>\\s*\\(")

	_rx_var_as = RegEx.new()
	_rx_var_as.compile("\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*[^;]+?\\bas\\s+([A-Za-z_][A-Za-z0-9_]*)\\b")

	_rx_var_assign = RegEx.new()
	_rx_var_assign.compile("\\bvar\\s+([A-Za-z_][A-Za-z0-9_]*)\\s*=\\s*([A-Za-z_][A-Za-z0-9_().]*?)\\s*;")

	_rx_foreach = RegEx.new()
	_rx_foreach.compile("\\bforeach\\s*\\(\\s*([A-Za-z_][A-Za-z0-9_<>\\[\\]?]*)\\s+(@?[A-Za-z_][A-Za-z0-9_]*)\\s+in\\b")

	_rx_param = RegEx.new()
	_rx_param.compile("(?:ref\\s+|out\\s+|in\\s+|params\\s+)?([A-Za-z_][A-Za-z0-9_<>\\[\\]?]*)\\s+(@?[A-Za-z_][A-Za-z0-9_]*)")


func _scrape_class_db() -> void:
	engine_classes = ClassDB.get_class_list()
	for cls in engine_classes:
		class_set[cls] = true
		var parent_cls: String = ClassDB.get_parent_class(cls)
		if not parent_cls.is_empty():
			parent_map[cls] = parent_cls

		var members: Array = []
		var seen: Dictionary = {}

		# 1. Properties (no_inheritance = true so we only store each class's own declarations once)
		var prop_list: Array[Dictionary] = ClassDB.class_get_property_list(cls, true)
		for prop in prop_list:
			var raw_name: String = str(prop.get("name", ""))
			if raw_name.is_empty() or raw_name.begins_with("_") or raw_name.contains("/") or raw_name.contains(" "):
				continue
			var usage: int = int(prop.get("usage", 0))
			if (usage & PROPERTY_USAGE_GROUP) != 0 or (usage & PROPERTY_USAGE_CATEGORY) != 0 or (usage & PROPERTY_USAGE_SUBGROUP) != 0:
				continue
			var pascal_prop: String = snake_to_pascal(raw_name)
			if seen.has(pascal_prop):
				continue
			seen[pascal_prop] = true
			var prop_type: String = _variant_dict_to_csharp_type(prop)
			members.append({
				"name": pascal_prop,
				"insert": pascal_prop,
				"kind": KIND_MEMBER,
				"return_type": prop_type,
				"detail": prop_type
			})

		# 2. Methods
		var method_list: Array[Dictionary] = ClassDB.class_get_method_list(cls, true)
		for method in method_list:
			var raw_name: String = str(method.get("name", ""))
			if raw_name.is_empty():
				continue
			var flags: int = int(method.get("flags", 0))
			var is_virtual: bool = (flags & METHOD_FLAG_VIRTUAL) != 0
			# Skip internal non-virtual underscore methods and property getters/setters already exposed as C# properties
			if raw_name.begins_with("_") and not is_virtual:
				continue
			var pascal_method: String = snake_to_pascal(raw_name)
			if seen.has(pascal_method):
				continue
			# Skip GetX / SetX when X is already a C# property on this class
			if pascal_method.begins_with("Get") and seen.has(pascal_method.substr(3)):
				continue
			if pascal_method.begins_with("Set") and seen.has(pascal_method.substr(3)):
				continue
			if pascal_method.begins_with("Is") and seen.has(pascal_method):
				continue
			seen[pascal_method] = true

			var args: Array = method.get("args", [])
			var ret_dict: Dictionary = method.get("return", {})
			var ret_type: String = _variant_dict_to_csharp_type(ret_dict)
			var insert_str: String = pascal_method + ("()" if args.is_empty() else "(")
			members.append({
				"name": pascal_method,
				"insert": insert_str,
				"kind": KIND_FUNCTION,
				"return_type": ret_type,
				"detail": ret_type
			})

		# 3. Signals (exposed as PascalCase C# events + SignalName.<Signal>)
		var sig_list: Array[Dictionary] = ClassDB.class_get_signal_list(cls, true)
		for sig in sig_list:
			var raw_name: String = str(sig.get("name", ""))
			if raw_name.is_empty():
				continue
			var pascal_sig: String = snake_to_pascal(raw_name)
			if seen.has(pascal_sig):
				continue
			seen[pascal_sig] = true
			members.append({
				"name": pascal_sig,
				"insert": pascal_sig,
				"kind": KIND_SIGNAL,
				"return_type": "Signal",
				"detail": "event"
			})

		# 4. Enums
		var enum_names: PackedStringArray = ClassDB.class_get_enum_list(cls, true)
		for en in enum_names:
			var enum_str: String = str(en)
			if enum_str.is_empty() or seen.has(enum_str):
				continue
			seen[enum_str] = true
			var full_enum_key: String = cls + "." + enum_str
			members.append({
				"name": enum_str,
				"insert": enum_str,
				"kind": KIND_ENUM,
				"return_type": full_enum_key,
				"detail": "enum"
			})
			var enum_consts: PackedStringArray = ClassDB.class_get_enum_constants(cls, en, true)
			var enum_members: Array = []
			var prefix: String = _compute_common_enum_prefix(enum_consts)
			for c_name in enum_consts:
				var short_c: String = c_name.substr(prefix.length()) if not prefix.is_empty() and c_name.begins_with(prefix) else c_name
				var pascal_c: String = snake_to_pascal(short_c.to_lower())
				if pascal_c.is_empty():
					pascal_c = snake_to_pascal(c_name.to_lower())
				enum_members.append({
					"name": pascal_c,
					"insert": pascal_c,
					"kind": KIND_CONSTANT,
					"return_type": full_enum_key,
					"detail": enum_str
				})
			class_members[full_enum_key] = enum_members
			class_set[full_enum_key] = true

		# Common C# Node generic methods that aren't in ClassDB's non-generic reflection
		if cls == "Node":
			_add_builtin_member(members, seen, "GetNode<T>", "GetNode<", KIND_FUNCTION, "Node")
			_add_builtin_member(members, seen, "GetNodeOrNull<T>", "GetNodeOrNull<", KIND_FUNCTION, "Node")
			_add_builtin_member(members, seen, "ToSignal", "ToSignal(", KIND_FUNCTION, "SignalAwaiter")
		elif cls == "Object":
			_add_builtin_member(members, seen, "IsInstanceValid", "IsInstanceValid(", KIND_FUNCTION, "bool")
			_add_builtin_member(members, seen, "SignalName", "SignalName", KIND_ENUM, "StringName")
			_add_builtin_member(members, seen, "MethodName", "MethodName", KIND_ENUM, "StringName")
			_add_builtin_member(members, seen, "PropertyName", "PropertyName", KIND_ENUM, "StringName")
		elif cls == "PackedScene":
			_add_builtin_member(members, seen, "Instantiate<T>", "Instantiate<", KIND_FUNCTION, "Node")

		class_members[cls] = members


func _register_csharp_builtins() -> void:
	# Godot C# static helper classes, value types, and common .NET types not present in ClassDB
	_register_custom_type("GD", [
		_m_fn("Print", "Print(", "void"),
		_m_fn("PrintRich", "PrintRich(", "void"),
		_m_fn("PrintErr", "PrintErr(", "void"),
		_m_fn("PrintS", "PrintS(", "void"),
		_m_fn("PrintT", "PrintT(", "void"),
		_m_fn("PushWarning", "PushWarning(", "void"),
		_m_fn("PushError", "PushError(", "void"),
		_m_fn("Load", "Load(", "Resource"),
		_m_fn("Load<T>", "Load<", "Resource"),
		_m_fn("Randf", "Randf()", "float"),
		_m_fn("Randi", "Randi()", "uint"),
		_m_fn("Randfn", "Randfn(", "float"),
		_m_fn("RandRange", "RandRange(", "double"),
		_m_fn("Seed", "Seed(", "void"),
		_m_fn("Randomize", "Randomize()", "void"),
		_m_fn("BytesToVar", "BytesToVar(", "Variant"),
		_m_fn("VarToBytes", "VarToBytes(", "byte[]"),
		_m_fn("VarToStr", "VarToStr(", "string"),
		_m_fn("StrToVar", "StrToVar(", "Variant"),
	])

	_register_custom_type("Mathf", [
		_m_const("Pi", "float"), _m_const("Tau", "float"), _m_const("Inf", "float"), _m_const("NaN", "float"), _m_const("Epsilon", "float"),
		_m_fn("Abs", "Abs(", "float"), _m_fn("Acos", "Acos(", "float"), _m_fn("Asin", "Asin(", "float"), _m_fn("Atan", "Atan(", "float"), _m_fn("Atan2", "Atan2(", "float"),
		_m_fn("Ceil", "Ceil(", "float"), _m_fn("CeilToInt", "CeilToInt(", "int"), _m_fn("Clamp", "Clamp(", "float"),
		_m_fn("Cos", "Cos(", "float"), _m_fn("DegToRad", "DegToRad(", "float"), _m_fn("Exp", "Exp(", "float"),
		_m_fn("Floor", "Floor(", "float"), _m_fn("FloorToInt", "FloorToInt(", "int"),
		_m_fn("InverseLerp", "InverseLerp(", "float"), _m_fn("IsEqualApprox", "IsEqualApprox(", "bool"), _m_fn("IsZeroApprox", "IsZeroApprox(", "bool"),
		_m_fn("Lerp", "Lerp(", "float"), _m_fn("LerpAngle", "LerpAngle(", "float"), _m_fn("Log", "Log(", "float"),
		_m_fn("Max", "Max(", "float"), _m_fn("Min", "Min(", "float"), _m_fn("MoveToward", "MoveToward(", "float"),
		_m_fn("PingPong", "PingPong(", "float"), _m_fn("PosMod", "PosMod(", "float"), _m_fn("Pow", "Pow(", "float"),
		_m_fn("RadToDeg", "RadToDeg(", "float"), _m_fn("Remap", "Remap(", "float"),
		_m_fn("Round", "Round(", "float"), _m_fn("RoundToInt", "RoundToInt(", "int"),
		_m_fn("Sign", "Sign(", "int"), _m_fn("Sin", "Sin(", "float"), _m_fn("SmoothStep", "SmoothStep(", "float"),
		_m_fn("Snapped", "Snapped(", "float"), _m_fn("Sqrt", "Sqrt(", "float"), _m_fn("Tan", "Tan(", "float"), _m_fn("Wrap", "Wrap(", "float"),
	])

	_register_custom_type("Vector2", [
		_m_prop("X", "float"), _m_prop("Y", "float"),
		_m_const("Zero", "Vector2"), _m_const("One", "Vector2"), _m_const("Up", "Vector2"), _m_const("Down", "Vector2"),
		_m_const("Left", "Vector2"), _m_const("Right", "Vector2"), _m_const("Inf", "Vector2"),
		_m_fn("Abs", "Abs()", "Vector2"), _m_fn("Angle", "Angle()", "float"), _m_fn("AngleTo", "AngleTo(", "float"),
		_m_fn("AngleToPoint", "AngleToPoint(", "float"), _m_fn("Aspect", "Aspect()", "float"),
		_m_fn("Bounce", "Bounce(", "Vector2"), _m_fn("Ceil", "Ceil()", "Vector2"), _m_fn("Clamp", "Clamp(", "Vector2"),
		_m_fn("Cross", "Cross(", "float"), _m_fn("DirectionTo", "DirectionTo(", "Vector2"),
		_m_fn("DistanceSquaredTo", "DistanceSquaredTo(", "float"), _m_fn("DistanceTo", "DistanceTo(", "float"),
		_m_fn("Dot", "Dot(", "float"), _m_fn("Floor", "Floor()", "Vector2"), _m_fn("FromAngle", "FromAngle(", "Vector2"),
		_m_fn("IsEqualApprox", "IsEqualApprox(", "bool"), _m_fn("IsNormalized", "IsNormalized()", "bool"), _m_fn("IsZeroApprox", "IsZeroApprox()", "bool"),
		_m_fn("Length", "Length()", "float"), _m_fn("LengthSquared", "LengthSquared()", "float"),
		_m_fn("Lerp", "Lerp(", "Vector2"), _m_fn("LimitLength", "LimitLength(", "Vector2"),
		_m_fn("Max", "Max(", "Vector2"), _m_fn("Min", "Min(", "Vector2"), _m_fn("MoveToward", "MoveToward(", "Vector2"),
		_m_fn("Normalized", "Normalized()", "Vector2"), _m_fn("Orthogonal", "Orthogonal()", "Vector2"),
		_m_fn("Project", "Project(", "Vector2"), _m_fn("Reflect", "Reflect(", "Vector2"),
		_m_fn("Rotated", "Rotated(", "Vector2"), _m_fn("Round", "Round()", "Vector2"),
		_m_fn("Sign", "Sign()", "Vector2"), _m_fn("Slerp", "Slerp(", "Vector2"),
		_m_fn("Slide", "Slide(", "Vector2"), _m_fn("Snapped", "Snapped(", "Vector2"),
	])

	_register_custom_type("Vector2I", [
		_m_prop("X", "int"), _m_prop("Y", "int"),
		_m_const("Zero", "Vector2I"), _m_const("One", "Vector2I"), _m_const("Up", "Vector2I"), _m_const("Down", "Vector2I"),
		_m_const("Left", "Vector2I"), _m_const("Right", "Vector2I"), _m_const("MinValue", "Vector2I"), _m_const("MaxValue", "Vector2I"),
		_m_fn("Abs", "Abs()", "Vector2I"), _m_fn("Clamp", "Clamp(", "Vector2I"),
		_m_fn("DistanceSquaredTo", "DistanceSquaredTo(", "int"), _m_fn("DistanceTo", "DistanceTo(", "float"),
		_m_fn("Length", "Length()", "float"), _m_fn("LengthSquared", "LengthSquared()", "int"),
		_m_fn("Max", "Max(", "Vector2I"), _m_fn("Min", "Min(", "Vector2I"), _m_fn("Sign", "Sign()", "Vector2I"),
	])

	_register_custom_type("Vector3", [
		_m_prop("X", "float"), _m_prop("Y", "float"), _m_prop("Z", "float"),
		_m_const("Zero", "Vector3"), _m_const("One", "Vector3"), _m_const("Up", "Vector3"), _m_const("Down", "Vector3"),
		_m_const("Left", "Vector3"), _m_const("Right", "Vector3"), _m_const("Forward", "Vector3"), _m_const("Back", "Vector3"),
		_m_fn("Abs", "Abs()", "Vector3"), _m_fn("Bounce", "Bounce(", "Vector3"), _m_fn("Ceil", "Ceil()", "Vector3"),
		_m_fn("Clamp", "Clamp(", "Vector3"), _m_fn("Cross", "Cross(", "Vector3"),
		_m_fn("DirectionTo", "DirectionTo(", "Vector3"), _m_fn("DistanceSquaredTo", "DistanceSquaredTo(", "float"),
		_m_fn("DistanceTo", "DistanceTo(", "float"), _m_fn("Dot", "Dot(", "float"), _m_fn("Floor", "Floor()", "Vector3"),
		_m_fn("IsEqualApprox", "IsEqualApprox(", "bool"), _m_fn("IsZeroApprox", "IsZeroApprox()", "bool"),
		_m_fn("Length", "Length()", "float"), _m_fn("LengthSquared", "LengthSquared()", "float"),
		_m_fn("Lerp", "Lerp(", "Vector3"), _m_fn("LimitLength", "LimitLength(", "Vector3"),
		_m_fn("MoveToward", "MoveToward(", "Vector3"), _m_fn("Normalized", "Normalized()", "Vector3"),
		_m_fn("Project", "Project(", "Vector3"), _m_fn("Reflect", "Reflect(", "Vector3"),
		_m_fn("Rotated", "Rotated(", "Vector3"), _m_fn("Round", "Round()", "Vector3"),
		_m_fn("Slide", "Slide(", "Vector3"), _m_fn("Slerp", "Slerp(", "Vector3"), _m_fn("Snapped", "Snapped(", "Vector3"),
	])

	_register_custom_type("Vector3I", [
		_m_prop("X", "int"), _m_prop("Y", "int"), _m_prop("Z", "int"),
		_m_const("Zero", "Vector3I"), _m_const("One", "Vector3I"), _m_const("Up", "Vector3I"), _m_const("Down", "Vector3I"),
		_m_const("Left", "Vector3I"), _m_const("Right", "Vector3I"), _m_const("Forward", "Vector3I"), _m_const("Back", "Vector3I"),
		_m_fn("Abs", "Abs()", "Vector3I"), _m_fn("Clamp", "Clamp(", "Vector3I"), _m_fn("Sign", "Sign()", "Vector3I"),
	])

	_register_custom_type("Color", [
		_m_prop("R", "float"), _m_prop("G", "float"), _m_prop("B", "float"), _m_prop("A", "float"),
		_m_prop("R8", "int"), _m_prop("G8", "int"), _m_prop("B8", "int"), _m_prop("A8", "int"),
		_m_prop("H", "float"), _m_prop("S", "float"), _m_prop("V", "float"),
		_m_fn("Clamp", "Clamp(", "Color"), _m_fn("Darkened", "Darkened(", "Color"), _m_fn("Lightened", "Lightened(", "Color"),
		_m_fn("Inverted", "Inverted()", "Color"), _m_fn("Lerp", "Lerp(", "Color"), _m_fn("ToHtml", "ToHtml(", "string"),
		_m_fn("FromHsv", "FromHsv(", "Color"), _m_fn("FromHtml", "FromHtml(", "Color"), _m_fn("Color8", "Color8(", "Color"),
	])

	_register_custom_type("Rect2", [
		_m_prop("Position", "Vector2"), _m_prop("Size", "Vector2"), _m_prop("End", "Vector2"),
		_m_fn("Abs", "Abs()", "Rect2"), _m_fn("Encloses", "Encloses(", "bool"), _m_fn("Expand", "Expand(", "Rect2"),
		_m_fn("GetCenter", "GetCenter()", "Vector2"), _m_fn("Grow", "Grow(", "Rect2"),
		_m_fn("HasArea", "HasArea()", "bool"), _m_fn("HasPoint", "HasPoint(", "bool"),
		_m_fn("Intersection", "Intersection(", "Rect2"), _m_fn("Intersects", "Intersects(", "bool"), _m_fn("Merge", "Merge(", "Rect2"),
	])

	_register_custom_type("Transform2D", [
		_m_prop("Origin", "Vector2"), _m_prop("X", "Vector2"), _m_prop("Y", "Vector2"),
		_m_prop("Rotation", "float"), _m_prop("Scale", "Vector2"), _m_const("Identity", "Transform2D"),
		_m_fn("AffineInverse", "AffineInverse()", "Transform2D"), _m_fn("Inverse", "Inverse()", "Transform2D"),
		_m_fn("InterpolateWith", "InterpolateWith(", "Transform2D"), _m_fn("Orthonormalized", "Orthonormalized()", "Transform2D"),
		_m_fn("Rotated", "Rotated(", "Transform2D"), _m_fn("Scaled", "Scaled(", "Transform2D"), _m_fn("Translated", "Translated(", "Transform2D"),
	])

	_register_custom_type("Callable", [
		_m_fn("From", "From(", "Callable"), _m_fn("Call", "Call(", "Variant"), _m_fn("CallDeferred", "CallDeferred(", "void"),
	])

	_register_custom_type("Key", [
		_m_const("Space", "Key"), _m_const("Escape", "Key"), _m_const("Tab", "Key"), _m_const("Enter", "Key"),
		_m_const("Backspace", "Key"), _m_const("Shift", "Key"), _m_const("Ctrl", "Key"), _m_const("Alt", "Key"),
		_m_const("Left", "Key"), _m_const("Right", "Key"), _m_const("Up", "Key"), _m_const("Down", "Key"),
		_m_const("A", "Key"), _m_const("B", "Key"), _m_const("C", "Key"), _m_const("D", "Key"),
		_m_const("E", "Key"), _m_const("F", "Key"), _m_const("G", "Key"), _m_const("H", "Key"),
		_m_const("I", "Key"), _m_const("J", "Key"), _m_const("K", "Key"), _m_const("L", "Key"),
		_m_const("M", "Key"), _m_const("N", "Key"), _m_const("O", "Key"), _m_const("P", "Key"),
		_m_const("Q", "Key"), _m_const("R", "Key"), _m_const("S", "Key"), _m_const("T", "Key"),
		_m_const("U", "Key"), _m_const("V", "Key"), _m_const("W", "Key"), _m_const("X", "Key"),
		_m_const("Y", "Key"), _m_const("Z", "Key"),
		_m_const("Key0", "Key"), _m_const("Key1", "Key"), _m_const("Key2", "Key"), _m_const("Key3", "Key"),
		_m_const("Key4", "Key"), _m_const("Key5", "Key"), _m_const("Key6", "Key"), _m_const("Key7", "Key"),
		_m_const("Key8", "Key"), _m_const("Key9", "Key"),
	])

	_register_custom_type("MouseButton", [
		_m_const("Left", "MouseButton"), _m_const("Right", "MouseButton"), _m_const("Middle", "MouseButton"),
		_m_const("WheelUp", "MouseButton"), _m_const("WheelDown", "MouseButton"),
	])

	_register_custom_type("PropertyHint", [
		_m_const("None", "PropertyHint"), _m_const("Range", "PropertyHint"), _m_const("Enum", "PropertyHint"),
		_m_const("File", "PropertyHint"), _m_const("Dir", "PropertyHint"), _m_const("MultilineText", "PropertyHint"),
		_m_const("ColorNoAlpha", "PropertyHint"), _m_const("NodeType", "PropertyHint"),
	])

	_register_custom_type("string", [
		_m_prop("Length", "int"),
		_m_fn("Contains", "Contains(", "bool"), _m_fn("StartsWith", "StartsWith(", "bool"), _m_fn("EndsWith", "EndsWith(", "bool"),
		_m_fn("Substring", "Substring(", "string"), _m_fn("Split", "Split(", "string[]"), _m_fn("Trim", "Trim()", "string"),
		_m_fn("ToLower", "ToLower()", "string"), _m_fn("ToUpper", "ToUpper()", "string"), _m_fn("Replace", "Replace(", "string"),
		_m_fn("IsNullOrEmpty", "IsNullOrEmpty(", "bool"), _m_fn("IsNullOrWhiteSpace", "IsNullOrWhiteSpace(", "bool"),
		_m_fn("Format", "Format(", "string"), _m_fn("Join", "Join(", "string"),
	])
	class_members["String"] = class_members["string"]
	class_set["String"] = true

	_register_custom_type("List", [
		_m_prop("Count", "int"), _m_fn("Add", "Add(", "void"), _m_fn("AddRange", "AddRange(", "void"),
		_m_fn("Clear", "Clear()", "void"), _m_fn("Contains", "Contains(", "bool"), _m_fn("Find", "Find(", "Variant"),
		_m_fn("IndexOf", "IndexOf(", "int"), _m_fn("Insert", "Insert(", "void"), _m_fn("Remove", "Remove(", "bool"),
		_m_fn("RemoveAt", "RemoveAt(", "void"), _m_fn("Sort", "Sort()", "void"), _m_fn("ToArray", "ToArray()", "Array"),
	])

	_register_custom_type("Dictionary", [
		_m_prop("Count", "int"), _m_prop("Keys", "Array"), _m_prop("Values", "Array"),
		_m_fn("Add", "Add(", "void"), _m_fn("Clear", "Clear()", "void"),
		_m_fn("ContainsKey", "ContainsKey(", "bool"), _m_fn("ContainsValue", "ContainsValue(", "bool"),
		_m_fn("Remove", "Remove(", "bool"), _m_fn("TryGetValue", "TryGetValue(", "bool"),
	])

	_register_custom_type("Task", [
		_m_prop("IsCompleted", "bool"), _m_const("CompletedTask", "Task"),
		_m_fn("Delay", "Delay(", "Task"), _m_fn("Run", "Run(", "Task"),
		_m_fn("WhenAll", "WhenAll(", "Task"), _m_fn("WhenAny", "WhenAny(", "Task"),
	])


func _register_custom_type(type_name: String, members: Array) -> void:
	class_set[type_name] = true
	class_members[type_name] = members


func _add_builtin_member(arr: Array, seen: Dictionary, m_name: String, insert_str: String, kind: int, ret_type: String) -> void:
	if seen.has(m_name):
		return
	seen[m_name] = true
	arr.append({
		"name": m_name,
		"insert": insert_str,
		"kind": kind,
		"return_type": ret_type,
		"detail": ret_type
	})


func _m_fn(m_name: String, insert_str: String, ret_type: String) -> Dictionary:
	return {"name": m_name, "insert": insert_str, "kind": KIND_FUNCTION, "return_type": ret_type, "detail": ret_type}


func _m_prop(m_name: String, ret_type: String) -> Dictionary:
	return {"name": m_name, "insert": m_name, "kind": KIND_MEMBER, "return_type": ret_type, "detail": ret_type}


func _m_const(m_name: String, ret_type: String) -> Dictionary:
	return {"name": m_name, "insert": m_name, "kind": KIND_CONSTANT, "return_type": ret_type, "detail": ret_type}


## Converts Godot snake_case identifiers into C# PascalCase (preserving leading underscore for virtuals like _Ready)
static func snake_to_pascal(s: String) -> String:
	if s.is_empty():
		return s
	var leading_underscore := false
	var work := s
	if work.begins_with("_"):
		leading_underscore = true
		work = work.substr(1)
	var parts: PackedStringArray = work.split("_", false)
	var out := "_" if leading_underscore else ""
	for part in parts:
		var lower := part.to_lower()
		if lower == "2d":
			out += "2D"
		elif lower == "3d":
			out += "3D"
		elif lower == "rid":
			out += "Rid"
		elif lower == "uid":
			out += "Uid"
		elif part.length() == 1:
			out += part.to_upper()
		else:
			out += part.substr(0, 1).to_upper() + part.substr(1)
	return out


static func _variant_dict_to_csharp_type(info: Dictionary) -> String:
	var cls_name: String = str(info.get("class_name", ""))
	if not cls_name.is_empty():
		return cls_name
	var v_type: int = int(info.get("type", TYPE_NIL))
	match v_type:
		TYPE_NIL: return "void"
		TYPE_BOOL: return "bool"
		TYPE_INT: return "int"
		TYPE_FLOAT: return "float"
		TYPE_STRING: return "string"
		TYPE_VECTOR2: return "Vector2"
		TYPE_VECTOR2I: return "Vector2I"
		TYPE_RECT2: return "Rect2"
		TYPE_RECT2I: return "Rect2I"
		TYPE_VECTOR3: return "Vector3"
		TYPE_VECTOR3I: return "Vector3I"
		TYPE_TRANSFORM2D: return "Transform2D"
		TYPE_VECTOR4: return "Vector4"
		TYPE_VECTOR4I: return "Vector4I"
		TYPE_PLANE: return "Plane"
		TYPE_QUATERNION: return "Quaternion"
		TYPE_AABB: return "Aabb"
		TYPE_BASIS: return "Basis"
		TYPE_TRANSFORM3D: return "Transform3D"
		TYPE_PROJECTION: return "Projection"
		TYPE_COLOR: return "Color"
		TYPE_STRING_NAME: return "StringName"
		TYPE_NODE_PATH: return "NodePath"
		TYPE_RID: return "Rid"
		TYPE_CALLABLE: return "Callable"
		TYPE_SIGNAL: return "Signal"
		TYPE_DICTIONARY: return "Dictionary"
		TYPE_ARRAY: return "Array"
		_: return "Variant"


static func _compute_common_enum_prefix(consts: PackedStringArray) -> String:
	if consts.size() < 2:
		return ""
	var first_parts: PackedStringArray = consts[0].split("_")
	if first_parts.size() < 2:
		return ""
	var candidate := first_parts[0] + "_"
	for c in consts:
		if not c.begins_with(candidate):
			return ""
	return candidate


## Returns all members (own + inherited up the ClassDB/project chain) for a given type name
func get_members_for_type(raw_type: String) -> Array:
	var clean_type := normalize_type_name(raw_type)
	if clean_type.is_empty():
		return []

	# Check project C# classes first (merges custom C# class members + its Godot base class members)
	var project_class_info := _find_project_class_members(clean_type)
	if not project_class_info.is_empty():
		var combined: Array = []
		var seen: Dictionary = {}
		for m in project_class_info.get("members", []):
			var m_name: String = str(m.get("name", ""))
			if not seen.has(m_name):
				seen[m_name] = true
				combined.append(m)
		var base_cls: String = str(project_class_info.get("base_class", ""))
		if not base_cls.is_empty() and base_cls != clean_type:
			for bm in get_members_for_type(base_cls):
				var bm_name: String = str(bm.get("name", ""))
				if not seen.has(bm_name):
					seen[bm_name] = true
					combined.append(bm)
		return combined

	if resolved_members_cache.has(clean_type):
		return resolved_members_cache[clean_type]

	if not class_set.has(clean_type):
		# Handle singletons where Godot's ClassDB registers e.g. "Input" or "_Engine"
		if class_set.has("_" + clean_type):
			clean_type = "_" + clean_type
		else:
			return []

	var result: Array = []
	var seen_names: Dictionary = {}
	var type_lookup: Dictionary = {}
	var cursor := clean_type
	var guard := 0
	while not cursor.is_empty() and guard < 24:
		guard += 1
		var direct: Array = class_members.get(cursor, [])
		for m in direct:
			var m_name: String = str(m.get("name", ""))
			if not seen_names.has(m_name):
				seen_names[m_name] = true
				result.append(m)
				type_lookup[m_name] = str(m.get("return_type", ""))
		cursor = str(parent_map.get(cursor, ""))

	resolved_members_cache[clean_type] = result
	member_type_cache[clean_type] = type_lookup
	return result


## Resolves the return/property type of `member_name` on `owner_type`
func get_member_return_type(owner_type: String, member_name: String) -> String:
	var clean_owner := normalize_type_name(owner_type)
	if clean_owner.is_empty() or member_name.is_empty():
		return ""
	# Ensure cache is populated
	var members := get_members_for_type(clean_owner)
	if member_type_cache.has(clean_owner):
		var t_map: Dictionary = member_type_cache[clean_owner]
		if t_map.has(member_name):
			return str(t_map[member_name])
	for m in members:
		if str(m.get("name", "")) == member_name:
			return str(m.get("return_type", ""))
	return ""


static func normalize_type_name(raw_type: String) -> String:
	var t := raw_type.strip_edges()
	if t.is_empty():
		return ""
	if t.begins_with("Godot.Collections.Dictionary"):
		return "Dictionary"
	if t.begins_with("Godot.Collections.Array") or t.ends_with("[]"):
		return "List"
	if t.begins_with("Godot."):
		t = t.substr(6)
	if t.begins_with("System.Collections.Generic."):
		t = t.substr(27)
	var generic_idx := t.find("<")
	if generic_idx > 0:
		t = t.substr(0, generic_idx)
	if t.ends_with("?"):
		t = t.substr(0, t.length() - 1)
	return t.strip_edges()


## Recursively scans `res://` (skipping `.godot`, `bin`, `obj`, `addons`) for `.cs` files
func scan_project_cs_files(root_dir: String = "res://") -> void:
	var stack: Array[String] = [root_dir]
	while not stack.is_empty():
		var current_dir: String = stack.pop_back()
		var dir := DirAccess.open(current_dir)
		if dir == null:
			continue
		dir.list_dir_begin()
		var entry := dir.get_next()
		while not entry.is_empty():
			if not entry.begins_with("."):
				var full_path := current_dir.path_join(entry) if current_dir != "res://" else "res://" + entry
				if dir.current_is_dir():
					if entry != "bin" and entry != "obj" and entry != "addons":
						stack.append(full_path)
				elif entry.to_lower().ends_with(".cs"):
					var mtime: int = FileAccess.get_modified_time(full_path)
					var cached: Dictionary = project_cs_cache.get(full_path, {})
					if int(cached.get("mtime", -1)) != mtime:
						var content := FileAccess.get_file_as_string(full_path)
						if not content.is_empty():
							var parsed := parse_csharp_source(content)
							parsed["mtime"] = mtime
							project_cs_cache[full_path] = parsed
			entry = dir.get_next()
		dir.list_dir_end()


## Parses a C# source string to extract classes, base class, methods, fields, properties, parameters, and local variable types
func parse_csharp_source(source: String) -> Dictionary:
	var classes: Array[String] = []
	var base_map: Dictionary = {}
	var methods: Array[Dictionary] = []
	var symbols: Dictionary = {} # var_name -> type_name
	var members_by_class: Dictionary = {}

	var primary_class := ""
	var primary_base := ""

	for match_cls in _rx_class.search_all(source):
		var cls_name := match_cls.get_string(1)
		if not cls_name.is_empty() and not classes.has(cls_name):
			classes.append(cls_name)
			if primary_class.is_empty():
				primary_class = cls_name
		var bases_raw := match_cls.get_string(2).strip_edges()
		if not bases_raw.is_empty():
			var first_base := bases_raw.split(",")[0].strip_edges()
			first_base = normalize_type_name(first_base)
			base_map[cls_name] = first_base
			if cls_name == primary_class and primary_base.is_empty():
				primary_base = first_base

	var csharp_reserved := {
		"if": true, "else": true, "for": true, "foreach": true, "while": true, "switch": true,
		"case": true, "return": true, "new": true, "var": true, "using": true, "namespace": true,
		"class": true, "struct": true, "interface": true, "enum": true, "void": true, "await": true,
		"throw": true, "try": true, "catch": true, "finally": true, "lock": true, "in": true, "out": true
	}

	var cls_member_list: Array = []
	var seen_members: Dictionary = {}

	# Methods & their parameters
	for m in _rx_method.search_all(source):
		var ret_type := normalize_type_name(m.get_string(1))
		var fn_name := m.get_string(2)
		var params_str := m.get_string(3).strip_edges()
		if csharp_reserved.has(fn_name) or classes.has(fn_name):
			continue
		var has_params := not params_str.is_empty()
		var m_entry := {
			"name": fn_name,
			"insert": fn_name + ("(" if has_params else "()"),
			"kind": KIND_FUNCTION,
			"return_type": ret_type,
			"detail": ret_type
		}
		if not seen_members.has(fn_name):
			seen_members[fn_name] = true
			methods.append(m_entry)
			cls_member_list.append(m_entry)

		if has_params:
			for p_part in params_str.split(","):
				var pm := _rx_param.search(p_part.strip_edges())
				if pm != null:
					var p_type := normalize_type_name(pm.get_string(1))
					var p_name := pm.get_string(2).trim_prefix("@")
					if not p_name.is_empty() and not csharp_reserved.has(p_type):
						symbols[p_name] = p_type

	# Typed fields, properties, and local declarations (e.g. `private Area2D _hitbox;`, `Vector2 targetPos = ...`)
	for td in _rx_typed_decl.search_all(source):
		var t_name := normalize_type_name(td.get_string(1))
		var v_name := td.get_string(2).trim_prefix("@")
		if csharp_reserved.has(t_name) or csharp_reserved.has(v_name) or t_name == "return" or t_name == "await":
			continue
		symbols[v_name] = t_name
		if not seen_members.has(v_name):
			seen_members[v_name] = true
			cls_member_list.append({
				"name": v_name,
				"insert": v_name,
				"kind": KIND_VARIABLE,
				"return_type": t_name,
				"detail": t_name
			})

	# foreach (Type item in ...)
	for fe in _rx_foreach.search_all(source):
		var fe_type := normalize_type_name(fe.get_string(1))
		var fe_var := fe.get_string(2).trim_prefix("@")
		if fe_type != "var" and not fe_var.is_empty():
			symbols[fe_var] = fe_type

	# var x = new Foo(...)
	for vn in _rx_var_new.search_all(source):
		symbols[vn.get_string(1)] = normalize_type_name(vn.get_string(2))

	# var x = GetNodeOrNull<Area2D>(...) / Load<PackedScene>(...)
	for vg in _rx_var_generic.search_all(source):
		symbols[vg.get_string(1)] = normalize_type_name(vg.get_string(2))

	# var x = y as AnimatedSprite2D
	for va in _rx_var_as.search_all(source):
		symbols[va.get_string(1)] = normalize_type_name(va.get_string(2))

	# var x = GetWorld2D().DirectSpaceState;
	for vas in _rx_var_assign.search_all(source):
		var var_id := vas.get_string(1)
		if not symbols.has(var_id):
			var rhs_chain := vas.get_string(2)
			var inferred := resolve_chain_type(rhs_chain, primary_base, symbols)
			if not inferred.is_empty():
				symbols[var_id] = inferred

	if not primary_class.is_empty():
		members_by_class[primary_class] = {
			"base_class": primary_base,
			"members": cls_member_list
		}

	return {
		"primary_class": primary_class,
		"primary_base": primary_base,
		"classes": classes,
		"base_map": base_map,
		"methods": methods,
		"symbols": symbols,
		"members_by_class": members_by_class
	}


## Resolves the type of a dot-chain expression before a trailing `.`
## Examples:
##   "Input" -> "Input"
##   "GD" -> "GD"
##   "_animSprite" -> "AnimatedSprite2D"
##   "_animSprite.SpriteFrames" -> "SpriteFrames"
##   "GetTree().CreateTimer(0.2)" -> "SceneTreeTimer"
##   "this" -> current script's primary class / base class
func resolve_chain_type(chain_expr: String, current_base_class: String, local_symbols: Dictionary, current_class_name: String = "") -> String:
	var expr := chain_expr.strip_edges()
	if expr.is_empty():
		return ""

	var segments := _split_dot_chain(expr)
	if segments.is_empty():
		return ""

	var current_type := ""
	for i in range(segments.size()):
		var seg: String = segments[i].strip_edges()
		if seg.is_empty():
			return ""

		# Check generic call like GetNodeOrNull<Area2D>(...) or Instantiate<Node2D>()
		var gen_open := seg.find("<")
		var gen_close := seg.find(">", gen_open + 1) if gen_open >= 0 else -1
		if gen_open > 0 and gen_close > gen_open:
			var generic_arg := normalize_type_name(seg.substr(gen_open + 1, gen_close - gen_open - 1))
			var base_call := seg.substr(0, gen_open).strip_edges()
			if base_call in ["GetNode", "GetNodeOrNull", "Instantiate", "Load", "GetChild"]:
				current_type = generic_arg
				continue

		# Strip trailing (...) or [...]
		var paren_idx := seg.find("(")
		var is_call := paren_idx > 0
		var ident := seg.substr(0, paren_idx).strip_edges() if is_call else seg
		var bracket_idx := ident.find("[")
		if bracket_idx > 0:
			ident = ident.substr(0, bracket_idx).strip_edges()
		ident = ident.trim_prefix("@")

		if i == 0:
			if ident == "this":
				current_type = current_class_name if not current_class_name.is_empty() else current_base_class
			elif ident == "base":
				current_type = current_base_class
			elif local_symbols.has(ident):
				current_type = str(local_symbols[ident])
			elif class_set.has(ident):
				current_type = ident
			elif not _find_project_class_members(ident).is_empty():
				current_type = ident
			elif not current_base_class.is_empty():
				current_type = get_member_return_type(current_base_class, ident)
			if current_type.is_empty():
				return ""
		else:
			current_type = get_member_return_type(current_type, ident)
			if current_type.is_empty():
				return ""

	return current_type


static func _split_dot_chain(expr: String) -> Array[String]:
	var parts: Array[String] = []
	var depth := 0
	var start := 0
	for i in range(expr.length()):
		var ch := expr[i]
		if ch == "(" or ch == "[" or ch == "<":
			depth += 1
		elif ch == ")" or ch == "]" or ch == ">":
			depth = maxi(0, depth - 1)
		elif ch == "." and depth == 0:
			parts.append(expr.substr(start, i - start))
			start = i + 1
	parts.append(expr.substr(start))
	return parts


func _find_project_class_members(cls_name: String) -> Dictionary:
	for path in project_cs_cache.keys():
		var file_data: Dictionary = project_cs_cache[path]
		var mbc: Dictionary = file_data.get("members_by_class", {})
		if mbc.has(cls_name):
			return mbc[cls_name]
	return {}
