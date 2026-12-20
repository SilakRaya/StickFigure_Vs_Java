@tool
extends EditorPlugin

## 100% Offline Pure-GDScript EditorPlugin for Godot 4's built-in ScriptEditor (.cs files):
## 1. Crash-safe native EditorSyntaxHighlighter (VS Code Dark+ palette) registered with ScriptEditor
## 2. Automatic in-process DOTNET_ROOT + PATH detection (configurable via Editor Settings -> csharp_editor_mod/dotnet_root)
## 3. Context-aware PascalCase ClassDB + workspace RegEx C# autocomplete (including multi-hop dot-completion)
## 4. Fast pure-GDScript live brace/parenthesis/bracket linting via CodeEdit.set_line_background_color()

const ApiCacheScript := preload("res://addons/csharp_editor_mod/csharp_api_cache.gd")
const HighlighterScript := preload("res://addons/csharp_editor_mod/csharp_highlighter.gd")

const SETTING_DOTNET_ROOT := "csharp_editor_mod/dotnet_root"

# VS Code Dark+ Palette
const COL_CONTROL_KW := Color("#c586c0")
const COL_STORAGE_KW := Color("#569cd6")
const COL_PRIMITIVE := Color("#4fc1ff")
const COL_GODOT_CLASS := Color("#4ec9b0")
const COL_ATTRIBUTE := Color("#d7ba7d")
const COL_FUNCTION := Color("#dcdcaa")
const COL_MEMBER := Color("#9cdcfe")
const COL_SYMBOL := Color("#d4d4d4")

const LINT_UNCLOSED_COLOR := Color(0.96, 0.56, 0.18, 0.17)
const LINT_MISMATCH_COLOR := Color(0.96, 0.28, 0.28, 0.20)
const LINT_CLEAR_COLOR := Color(0.0, 0.0, 0.0, 0.0)

const CSHARP_CONTROL_KEYWORDS: Array[String] = [
	"if", "else", "switch", "case", "default", "for", "foreach", "while", "do",
	"break", "continue", "return", "yield", "try", "catch", "finally", "throw",
	"await", "goto", "when"
]

const CSHARP_STORAGE_KEYWORDS: Array[String] = [
	"public", "private", "protected", "internal", "class", "struct", "interface",
	"enum", "record", "void", "override", "virtual", "abstract", "sealed", "partial",
	"static", "readonly", "const", "volatile", "extern", "using", "namespace", "new",
	"var", "async", "this", "base", "true", "false", "null", "in", "out", "ref",
	"params", "is", "as", "typeof", "nameof", "sizeof", "stackalloc", "checked",
	"unchecked", "lock", "fixed", "unsafe", "event", "delegate", "operator",
	"implicit", "explicit", "get", "set", "init", "add", "remove", "value", "where",
	"global", "required", "file", "scoped", "with", "and", "or", "not"
]

const CSHARP_PRIMITIVE_AND_NET_TYPES: Array[String] = [
	"int", "uint", "nint", "nuint", "float", "double", "decimal", "bool", "string",
	"char", "byte", "sbyte", "short", "ushort", "long", "ulong", "object", "dynamic",
	"Int16", "Int32", "Int64", "UInt16", "UInt32", "UInt64", "Single", "Double",
	"Boolean", "String", "Byte", "Char", "Decimal", "Math", "Random", "Guid",
	"DateTime", "TimeSpan", "Uri", "Console", "Convert", "Environment", "Enum",
	"Array", "List", "Dictionary", "HashSet", "Queue", "Stack", "LinkedList",
	"IEnumerable", "IList", "IDictionary", "ICollection", "IReadOnlyList",
	"Task", "ValueTask", "CancellationToken", "CancellationTokenSource",
	"Action", "Func", "Predicate", "EventHandler", "Lazy", "Span", "ReadOnlySpan",
	"Exception", "ArgumentException", "InvalidOperationException", "NullReferenceException"
]

const GODOT_EXTRA_CS_TYPES: Array[String] = [
	"GD", "Mathf", "Vector2", "Vector2I", "Vector3", "Vector3I", "Vector4", "Vector4I",
	"Color", "Rect2", "Rect2I", "Transform2D", "Transform3D", "Basis", "Quaternion",
	"Plane", "Aabb", "Projection", "StringName", "NodePath", "Rid", "Callable",
	"Signal", "SignalAwaiter", "Variant", "Key", "MouseButton", "JoyButton", "JoyAxis",
	"PropertyHint", "PropertyUsageFlags", "Error", "Colors"
]

const CSHARP_ATTRIBUTES: Array[String] = [
	"Export", "ExportGroup", "ExportSubgroup", "ExportCategory", "Signal", "Tool",
	"GlobalClass", "Icon", "MustBeVariant", "Rpc", "Flags", "Serializable", "Obsolete"
]

const VIRTUAL_OVERRIDES: Array[Dictionary] = [
	{"display": "_Ready()", "insert": "_Ready()\n\t{\n\t\t\n\t}"},
	{"display": "_Process(double delta)", "insert": "_Process(double delta)\n\t{\n\t\t\n\t}"},
	{"display": "_PhysicsProcess(double delta)", "insert": "_PhysicsProcess(double delta)\n\t{\n\t\t\n\t}"},
	{"display": "_Input(InputEvent @event)", "insert": "_Input(InputEvent @event)\n\t{\n\t\t\n\t}"},
	{"display": "_UnhandledInput(InputEvent @event)", "insert": "_UnhandledInput(InputEvent @event)\n\t{\n\t\t\n\t}"},
	{"display": "_EnterTree()", "insert": "_EnterTree()\n\t{\n\t\t\n\t}"},
	{"display": "_ExitTree()", "insert": "_ExitTree()\n\t{\n\t\t\n\t}"},
	{"display": "_Draw()", "insert": "_Draw()\n\t{\n\t\t\n\t}"},
	{"display": "_GuiInput(InputEvent @event)", "insert": "_GuiInput(InputEvent @event)\n\t{\n\t\t\n\t}"},
]

var _api_cache
var _registered_highlighter: EditorSyntaxHighlighter
var _shared_token_colors: Dictionary = {}
var _script_editor: ScriptEditor

var _active_code_edit: CodeEdit
var _active_script_path: String = ""
var _last_editor_base: ScriptEditorBase
var _poll_accum: float = 0.0
var _rescan_accum: float = 0.0
var _dotnet_configured_ok: bool = false
var _resolved_dotnet_dir: String = ""

## instance_id -> CodeEdit
var _hooked_editors: Dictionary = {}
## instance_id -> Array[int]
var _lint_lines_by_editor: Dictionary = {}
var _first_lint_issue_line: int = -1
var _active_parsed_doc: Dictionary = {}

# ScriptEditor toolbar widgets (offline lint + .NET status)
var _toolbar_box: HBoxContainer
var _lint_btn: Button
var _dotnet_lbl: Label


func _enter_tree() -> void:
	_configure_dotnet_environment()
	_ensure_builtin_csharp_editor_enabled()

	_api_cache = ApiCacheScript.new()
	_api_cache.build()

	_shared_token_colors = _build_token_color_map()

	_script_editor = EditorInterface.get_script_editor()
	if is_instance_valid(_script_editor):
		var hl_proto: EditorSyntaxHighlighter = HighlighterScript.new()
		hl_proto.call("setup", _shared_token_colors, HighlighterScript)
		_registered_highlighter = hl_proto
		_script_editor.register_syntax_highlighter(_registered_highlighter)

		if not _script_editor.editor_script_changed.is_connected(_on_editor_script_changed):
			_script_editor.editor_script_changed.connect(_on_editor_script_changed)
		_install_toolbar_ui()
		call_deferred("_refresh_active_editor")


func _exit_tree() -> void:
	if is_instance_valid(_script_editor):
		if _script_editor.editor_script_changed.is_connected(_on_editor_script_changed):
			_script_editor.editor_script_changed.disconnect(_on_editor_script_changed)
		if is_instance_valid(_registered_highlighter):
			_script_editor.unregister_syntax_highlighter(_registered_highlighter)
			_registered_highlighter = null

	for id_key in _hooked_editors.keys():
		var ce_var: Variant = _hooked_editors[id_key]
		if ce_var != null and is_instance_valid(ce_var):
			var ce: CodeEdit = ce_var as CodeEdit
			_clear_lint_highlights(ce)
			_disconnect_code_edit(ce)
	_hooked_editors.clear()
	_lint_lines_by_editor.clear()

	if is_instance_valid(_toolbar_box):
		_toolbar_box.queue_free()


func _configure_dotnet_environment() -> void:
	var ed_settings: EditorSettings = EditorInterface.get_editor_settings()
	var configured_root: String = ""
	if is_instance_valid(ed_settings):
		if not ed_settings.has_setting(SETTING_DOTNET_ROOT):
			ed_settings.set_setting(SETTING_DOTNET_ROOT, "")
		configured_root = str(ed_settings.get_setting(SETTING_DOTNET_ROOT)).strip_edges()

	var is_win: bool = OS.get_name() == "Windows"
	var exe_name: String = "dotnet.exe" if is_win else "dotnet"
	var candidates: Array[String] = []
	if not configured_root.is_empty():
		var clean_cfg: String = configured_root
		if clean_cfg.to_lower().ends_with(exe_name):
			clean_cfg = clean_cfg.get_base_dir()
		candidates.append(clean_cfg)

	var env_root: String = OS.get_environment("DOTNET_ROOT").strip_edges()
	if not env_root.is_empty():
		candidates.append(env_root)

	if is_win:
		var user_profile: String = OS.get_environment("USERPROFILE").strip_edges()
		if not user_profile.is_empty():
			candidates.append(user_profile.path_join("dotnet"))
			candidates.append(user_profile.path_join(".dotnet"))
		candidates.append("C:/Program Files/dotnet")
	else:
		var home_dir: String = OS.get_environment("HOME").strip_edges()
		if not home_dir.is_empty():
			candidates.append(home_dir.path_join(".dotnet"))
			candidates.append(home_dir.path_join("dotnet"))
		candidates.append("/usr/share/dotnet")
		candidates.append("/usr/local/share/dotnet")

	_resolved_dotnet_dir = ""
	for dir_path in candidates:
		var normalized: String = dir_path.replace("\\", "/").trim_suffix("/")
		if FileAccess.file_exists(normalized.path_join(exe_name)):
			_resolved_dotnet_dir = normalized.replace("/", "\\") if is_win else normalized
			break

	if not _resolved_dotnet_dir.is_empty():
		_dotnet_configured_ok = true
		OS.set_environment("DOTNET_ROOT", _resolved_dotnet_dir)
		if is_win:
			OS.set_environment("DOTNET_ROOT_X64", _resolved_dotnet_dir)
		OS.set_environment("DOTNET_CLI_TELEMETRY_OPTOUT", "1")
		var path_sep: String = ";" if is_win else ":"
		var cur_path: String = OS.get_environment("PATH")
		if not cur_path.to_lower().contains(_resolved_dotnet_dir.to_lower()):
			OS.set_environment("PATH", _resolved_dotnet_dir + path_sep + cur_path)
	else:
		_dotnet_configured_ok = not env_root.is_empty()


func _ensure_builtin_csharp_editor_enabled() -> void:
	var ed_settings: EditorSettings = EditorInterface.get_editor_settings()
	if not is_instance_valid(ed_settings):
		return
	if ed_settings.has_setting("dotnet/editor/external_editor"):
		if int(ed_settings.get_setting("dotnet/editor/external_editor")) != 0:
			ed_settings.set_setting("dotnet/editor/external_editor", 0)
	if ed_settings.has_setting("dotnet/editor/custom_exec_path"):
		var custom_exec: String = str(ed_settings.get_setting("dotnet/editor/custom_exec_path"))
		if custom_exec.to_lower().contains(".lnk"):
			ed_settings.set_setting("dotnet/editor/custom_exec_path", "")
	if ed_settings.has_setting("text_editor/external/use_external_editor"):
		if bool(ed_settings.get_setting("text_editor/external/use_external_editor")):
			ed_settings.set_setting("text_editor/external/use_external_editor", false)


func _process(delta: float) -> void:
	_poll_accum += delta
	if _poll_accum >= 0.25:
		_poll_accum = 0.0
		if is_instance_valid(_script_editor):
			var cur_base: ScriptEditorBase = _script_editor.get_current_editor()
			if cur_base != _last_editor_base:
				_refresh_active_editor()

	_rescan_accum += delta
	if _rescan_accum >= 6.0:
		_rescan_accum = 0.0
		if _api_cache != null and is_instance_valid(_active_code_edit):
			_api_cache.scan_project_cs_files("res://")


func _on_editor_script_changed(_script: Script) -> void:
	_refresh_active_editor()


func _refresh_active_editor() -> void:
	if not is_instance_valid(_script_editor):
		return

	_last_editor_base = _script_editor.get_current_editor()
	if not is_instance_valid(_last_editor_base):
		_set_toolbar_cs_active(false)
		return

	var base_control: Control = _last_editor_base.get_base_editor()
	if not (base_control is CodeEdit):
		_set_toolbar_cs_active(false)
		return

	var code_edit: CodeEdit = base_control as CodeEdit
	var cs_path: String = _detect_current_cs_path()
	if cs_path.is_empty():
		_active_code_edit = null
		_active_script_path = ""
		_set_toolbar_cs_active(false)
		return

	_active_code_edit = code_edit
	_active_script_path = cs_path
	_set_toolbar_cs_active(true)

	_hook_csharp_code_edit(code_edit)
	_active_parsed_doc = _api_cache.parse_csharp_source(code_edit.text)
	_run_live_lint(code_edit)


func _detect_current_cs_path() -> String:
	var current_script: Script = _script_editor.get_current_script()
	if is_instance_valid(current_script):
		var r_path: String = current_script.resource_path
		if r_path.to_lower().ends_with(".cs"):
			return r_path
		return ""

	var item_list: ItemList = _find_script_item_list(_script_editor)
	if is_instance_valid(item_list):
		var selected: PackedInt32Array = item_list.get_selected_items()
		if not selected.is_empty():
			var idx: int = selected[0]
			var tooltip: String = item_list.get_item_tooltip(idx).strip_edges()
			if tooltip.to_lower().ends_with(".cs"):
				return tooltip
			var title: String = item_list.get_item_text(idx).strip_edges().trim_suffix("(*)")
			if title.to_lower().ends_with(".cs"):
				return title
	return ""


func _find_script_item_list(root: Node) -> ItemList:
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var n: Node = stack.pop_back()
		if n is ItemList:
			return n as ItemList
		for child in n.get_children():
			stack.append(child)
	return null


func _hook_csharp_code_edit(code_edit: CodeEdit) -> void:
	var inst_id: int = code_edit.get_instance_id()

	_apply_dark_plus_theme(code_edit)

	if is_instance_valid(_registered_highlighter):
		var cur_hl: SyntaxHighlighter = code_edit.syntax_highlighter
		if cur_hl == null or cur_hl.get_script() != HighlighterScript:
			var new_hl: EditorSyntaxHighlighter = HighlighterScript.new()
			new_hl.call("setup", _shared_token_colors, HighlighterScript)
			code_edit.syntax_highlighter = new_hl

	code_edit.code_completion_enabled = true
	var prefixes: Array[String] = [".", " "]
	code_edit.code_completion_prefixes = prefixes

	if not _hooked_editors.has(inst_id):
		_hooked_editors[inst_id] = code_edit

	if not code_edit.text_changed.is_connected(_on_code_edit_text_changed):
		code_edit.text_changed.connect(_on_code_edit_text_changed.bind(code_edit))
	if not code_edit.code_completion_requested.is_connected(_on_code_completion_requested):
		code_edit.code_completion_requested.connect(_on_code_completion_requested.bind(code_edit))


func _disconnect_code_edit(code_edit: CodeEdit) -> void:
	if code_edit.text_changed.is_connected(_on_code_edit_text_changed):
		code_edit.text_changed.disconnect(_on_code_edit_text_changed)
	if code_edit.code_completion_requested.is_connected(_on_code_completion_requested):
		code_edit.code_completion_requested.disconnect(_on_code_completion_requested)


func _apply_dark_plus_theme(code_edit: CodeEdit) -> void:
	code_edit.add_theme_color_override("background_color", Color("#1e1e1e"))
	code_edit.add_theme_color_override("current_line_color", Color("#2a2d2e"))
	code_edit.add_theme_color_override("font_color", Color("#d4d4d4"))
	code_edit.add_theme_color_override("selection_color", Color("#264f78"))
	code_edit.add_theme_color_override("caret_color", Color("#aeafad"))
	code_edit.add_theme_color_override("line_number_color", Color("#858585"))
	code_edit.add_theme_color_override("brace_mismatch_color", Color("#f44747"))
	code_edit.add_theme_color_override("completion_background_color", Color("#252526"))
	code_edit.add_theme_color_override("completion_selected_color", Color("#04395e"))
	code_edit.add_theme_color_override("completion_existing_color", Color(0.09, 0.64, 1.0, 0.22))
	code_edit.add_theme_color_override("completion_font_color", Color("#cccccc"))


func _build_token_color_map() -> Dictionary:
	var map: Dictionary = {}

	var engine_cls_list: PackedStringArray = _api_cache.engine_classes
	for cls_item in engine_cls_list:
		var cls_name: String = str(cls_item)
		if not cls_name.begins_with("_"):
			map[cls_name] = COL_GODOT_CLASS

	for g_type in GODOT_EXTRA_CS_TYPES:
		map[g_type] = COL_GODOT_CLASS

	for p_type in CSHARP_PRIMITIVE_AND_NET_TYPES:
		map[p_type.strip_edges()] = COL_PRIMITIVE

	for kw in CSHARP_STORAGE_KEYWORDS:
		map[kw] = COL_STORAGE_KW

	for ckw in CSHARP_CONTROL_KEYWORDS:
		map[ckw] = COL_CONTROL_KW

	for attr in CSHARP_ATTRIBUTES:
		map[attr] = COL_ATTRIBUTE

	return map


# ==============================================================================
# OFFLINE AUTOCOMPLETE ENGINE (ClassDB + Built-ins + Workspace RegEx + Dot)
# ==============================================================================

func _on_code_edit_text_changed(code_edit: CodeEdit) -> void:
	if code_edit != _active_code_edit:
		return

	_active_parsed_doc = _api_cache.parse_csharp_source(code_edit.text)
	if not _active_script_path.is_empty():
		_api_cache.project_cs_cache[_active_script_path] = _active_parsed_doc

	_run_live_lint(code_edit)

	var line_idx: int = code_edit.get_caret_line()
	var col_idx: int = code_edit.get_caret_column()
	if col_idx <= 0:
		return
	var line_before: String = code_edit.get_line(line_idx).substr(0, col_idx)
	if _is_inside_comment_or_string_on_line(line_before):
		return

	var last_ch: String = line_before.substr(line_before.length() - 1, 1)
	if last_ch == ".":
		code_edit.request_code_completion(true)
	elif last_ch == " ":
		var trimmed: String = line_before.strip_edges()
		if trimmed.ends_with("new") or trimmed.ends_with("override") or trimmed.ends_with("void") or trimmed.ends_with(":"):
			code_edit.request_code_completion(true)
	elif _is_ident_char(last_ch):
		var word: String = _extract_trailing_word(line_before)
		var before_word_idx: int = line_before.length() - word.length()
		var after_dot: bool = before_word_idx > 0 and line_before.substr(before_word_idx - 1, 1) == "."
		if after_dot or word.length() >= 2:
			code_edit.request_code_completion(true)


func _on_code_completion_requested(code_edit: CodeEdit) -> void:
	if code_edit != _active_code_edit:
		return

	var line_idx: int = code_edit.get_caret_line()
	var col_idx: int = code_edit.get_caret_column()
	var line_before: String = code_edit.get_line(line_idx).substr(0, col_idx)

	if _is_inside_comment_or_string_on_line(line_before):
		return

	var prefix: String = _extract_trailing_word(line_before)
	var prefix_lower: String = prefix.to_lower()
	var before_prefix: String = line_before.substr(0, line_before.length() - prefix.length())

	# 1. Context-aware dot-completion (e.g. `Input.`, `GD.`, `Vector2.`, `_animSprite.`, `GetTree().`)
	if before_prefix.ends_with("."):
		var chain_expr: String = _extract_dot_receiver_expression(before_prefix.substr(0, before_prefix.length() - 1))
		if not chain_expr.is_empty():
			var primary_base: String = str(_active_parsed_doc.get("primary_base", ""))
			var primary_cls: String = str(_active_parsed_doc.get("primary_class", ""))
			var local_syms: Dictionary = _active_parsed_doc.get("symbols", {})
			var resolved_type: String = _api_cache.resolve_chain_type(chain_expr, primary_base, local_syms, primary_cls)
			if not resolved_type.is_empty():
				var members: Array = _api_cache.get_members_for_type(resolved_type)
				for m_v in members:
					if not (m_v is Dictionary):
						continue
					var m: Dictionary = m_v
					var m_name: String = str(m.get("name", ""))
					if prefix_lower.is_empty() or m_name.to_lower().begins_with(prefix_lower) or m_name.to_lower().contains(prefix_lower):
						var insert_txt: String = str(m.get("insert", m_name))
						var detail: String = str(m.get("detail", ""))
						var display_txt: String = m_name + ("  [" + detail + "]" if not detail.is_empty() else "")
						var m_kind: int = int(m.get("kind", CodeEdit.KIND_MEMBER))
						var loc: int = CodeEdit.LOCATION_LOCAL if m_name.to_lower().begins_with(prefix_lower) else CodeEdit.LOCATION_PARENT_MASK
						code_edit.add_code_completion_option(m_kind, display_txt, insert_txt, _color_for_kind(m_kind), null, null, loc)
				code_edit.update_code_completion_options(true)
				return

	# 2. Virtual method override context (`public override ` / `public override void `)
	var trimmed_ctx: String = before_prefix.strip_edges()
	if trimmed_ctx.ends_with("override") or trimmed_ctx.ends_with("override void"):
		for ov in VIRTUAL_OVERRIDES:
			var disp: String = str(ov["display"])
			if prefix_lower.is_empty() or disp.to_lower().contains(prefix_lower):
				var ins: String = ("void " if trimmed_ctx.ends_with("override") else "") + str(ov["insert"])
				code_edit.add_code_completion_option(CodeEdit.KIND_FUNCTION, disp, ins, COL_FUNCTION, null, null, CodeEdit.LOCATION_LOCAL)
		code_edit.update_code_completion_options(true)
		return

	# 3. `new <Type>` context
	if trimmed_ctx.ends_with("new"):
		_populate_type_completions(code_edit, prefix_lower, true)
		code_edit.update_code_completion_options(true)
		return

	# 4. General C# scope completion
	var added: Dictionary = {}
	var local_symbols: Dictionary = _active_parsed_doc.get("symbols", {})
	for sym_name_v in local_symbols.keys():
		var sym_name: String = str(sym_name_v)
		if _matches_prefix(sym_name, prefix_lower) and not added.has(sym_name):
			added[sym_name] = true
			var sym_type: String = str(local_symbols[sym_name])
			var disp: String = sym_name + ("  [" + sym_type + "]" if not sym_type.is_empty() else "")
			code_edit.add_code_completion_option(CodeEdit.KIND_VARIABLE, disp, sym_name, COL_MEMBER, null, null, CodeEdit.LOCATION_LOCAL)

	for m_entry_v in _active_parsed_doc.get("methods", []):
		if not (m_entry_v is Dictionary):
			continue
		var m_entry: Dictionary = m_entry_v
		var fn_name: String = str(m_entry.get("name", ""))
		if _matches_prefix(fn_name, prefix_lower) and not added.has(fn_name):
			added[fn_name] = true
			var fn_ins: String = str(m_entry.get("insert", fn_name + "("))
			var fn_ret: String = str(m_entry.get("detail", ""))
			var disp: String = fn_name + "()" + ("  [" + fn_ret + "]" if not fn_ret.is_empty() else "")
			code_edit.add_code_completion_option(CodeEdit.KIND_FUNCTION, disp, fn_ins, COL_FUNCTION, null, null, CodeEdit.LOCATION_LOCAL)

	var cur_base: String = str(_active_parsed_doc.get("primary_base", ""))
	if not cur_base.is_empty():
		var base_members: Array = _api_cache.get_members_for_type(cur_base)
		for bm_v in base_members:
			if not (bm_v is Dictionary):
				continue
			var bm: Dictionary = bm_v
			var bm_name: String = str(bm.get("name", ""))
			if _matches_prefix(bm_name, prefix_lower) and not added.has(bm_name):
				added[bm_name] = true
				var bm_ins: String = str(bm.get("insert", bm_name))
				var bm_kind: int = int(bm.get("kind", CodeEdit.KIND_MEMBER))
				var bm_det: String = str(bm.get("detail", ""))
				var disp: String = bm_name + ("  [" + bm_det + "]" if not bm_det.is_empty() else "")
				code_edit.add_code_completion_option(bm_kind, disp, bm_ins, _color_for_kind(bm_kind), null, null, CodeEdit.LOCATION_PARENT_MASK)

	var cached_files: Dictionary = _api_cache.project_cs_cache
	for path_k in cached_files.keys():
		if str(path_k) == _active_script_path:
			continue
		var other_doc: Dictionary = cached_files[path_k]
		for cls_v in other_doc.get("classes", []):
			var cls_s: String = str(cls_v)
			if _matches_prefix(cls_s, prefix_lower) and not added.has(cls_s):
				added[cls_s] = true
				code_edit.add_code_completion_option(CodeEdit.KIND_CLASS, cls_s + "  [project]", cls_s, COL_GODOT_CLASS, null, null, CodeEdit.LOCATION_OTHER_USER_CODE)

	for kw in CSHARP_CONTROL_KEYWORDS:
		if _matches_prefix(kw, prefix_lower) and not added.has(kw):
			added[kw] = true
			code_edit.add_code_completion_option(CodeEdit.KIND_PLAIN_TEXT, kw, kw, COL_CONTROL_KW, null, null, CodeEdit.LOCATION_OTHER)
	for kw in CSHARP_STORAGE_KEYWORDS:
		if _matches_prefix(kw, prefix_lower) and not added.has(kw):
			added[kw] = true
			code_edit.add_code_completion_option(CodeEdit.KIND_PLAIN_TEXT, kw, kw, COL_STORAGE_KW, null, null, CodeEdit.LOCATION_OTHER)
	for attr in CSHARP_ATTRIBUTES:
		if _matches_prefix(attr, prefix_lower) and not added.has(attr):
			added[attr] = true
			code_edit.add_code_completion_option(CodeEdit.KIND_CONSTANT, attr, attr, COL_ATTRIBUTE, null, null, CodeEdit.LOCATION_OTHER)

	_populate_type_completions(code_edit, prefix_lower, false, added)
	code_edit.update_code_completion_options(true)


func _populate_type_completions(code_edit: CodeEdit, prefix_lower: String, append_parens: bool, seen: Dictionary = {}) -> void:
	for p_raw in CSHARP_PRIMITIVE_AND_NET_TYPES:
		var pt: String = p_raw.strip_edges()
		if _matches_prefix(pt, prefix_lower) and not seen.has(pt):
			seen[pt] = true
			var ins: String = pt + ("<" if append_parens and pt in ["List", "Dictionary", "HashSet", "Queue", "Stack"] else ("(" if append_parens and pt.substr(0, 1) == pt.substr(0, 1).to_upper() else ""))
			code_edit.add_code_completion_option(CodeEdit.KIND_CLASS, pt, ins, COL_PRIMITIVE, null, null, CodeEdit.LOCATION_OTHER)

	for gt in GODOT_EXTRA_CS_TYPES:
		if _matches_prefix(gt, prefix_lower) and not seen.has(gt):
			seen[gt] = true
			var ins: String = gt + ("(" if append_parens and not (gt in ["GD", "Mathf", "Key", "MouseButton", "PropertyHint", "Colors"]) else "")
			code_edit.add_code_completion_option(CodeEdit.KIND_CLASS, gt, ins, COL_GODOT_CLASS, null, null, CodeEdit.LOCATION_OTHER)

	var count: int = 0
	var engine_cls_list: PackedStringArray = _api_cache.engine_classes
	for cls_item in engine_cls_list:
		var cls_s: String = str(cls_item)
		if cls_s.begins_with("_"):
			continue
		if _matches_prefix(cls_s, prefix_lower) and not seen.has(cls_s):
			seen[cls_s] = true
			var ins: String = cls_s + ("()" if append_parens else "")
			code_edit.add_code_completion_option(CodeEdit.KIND_CLASS, cls_s, ins, COL_GODOT_CLASS, null, null, CodeEdit.LOCATION_OTHER)
			count += 1
			if prefix_lower.is_empty() and count >= 220:
				break


static func _matches_prefix(candidate: String, prefix_lower: String) -> bool:
	if prefix_lower.is_empty():
		return true
	return candidate.to_lower().begins_with(prefix_lower)


static func _color_for_kind(kind: int) -> Color:
	match kind:
		CodeEdit.KIND_FUNCTION: return COL_FUNCTION
		CodeEdit.KIND_MEMBER, CodeEdit.KIND_VARIABLE: return COL_MEMBER
		CodeEdit.KIND_SIGNAL: return COL_ATTRIBUTE
		CodeEdit.KIND_CLASS: return COL_GODOT_CLASS
		CodeEdit.KIND_CONSTANT, CodeEdit.KIND_ENUM: return COL_PRIMITIVE
		_: return COL_SYMBOL


static func _is_ident_char(ch: String) -> bool:
	if ch.is_empty():
		return false
	var code: int = ch.unicode_at(0)
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 95


static func _extract_trailing_word(line_before: String) -> String:
	var idx: int = line_before.length() - 1
	while idx >= 0 and _is_ident_char(line_before.substr(idx, 1)):
		idx -= 1
	return line_before.substr(idx + 1)


static func _extract_dot_receiver_expression(text_before_dot: String) -> String:
	var i: int = text_before_dot.length() - 1
	var paren_depth: int = 0
	var bracket_depth: int = 0
	var angle_depth: int = 0

	while i >= 0:
		var ch: String = text_before_dot.substr(i, 1)
		if ch == ")":
			paren_depth += 1
		elif ch == "(":
			if paren_depth > 0:
				paren_depth -= 1
			else:
				break
		elif ch == "]":
			bracket_depth += 1
		elif ch == "[":
			if bracket_depth > 0:
				bracket_depth -= 1
			else:
				break
		elif ch == ">":
			if i > 0 and text_before_dot.substr(i - 1, 1) != "=" and text_before_dot.substr(i - 1, 1) != "-":
				angle_depth += 1
			elif angle_depth == 0:
				break
		elif ch == "<":
			if angle_depth > 0:
				angle_depth -= 1
			else:
				break
		elif paren_depth == 0 and bracket_depth == 0 and angle_depth == 0:
			if not (_is_ident_char(ch) or ch == "." or ch == "@"):
				break
		i -= 1

	return text_before_dot.substr(i + 1).strip_edges()


static func _is_inside_comment_or_string_on_line(line_before: String) -> bool:
	var in_str: bool = false
	var in_char: bool = false
	var i: int = 0
	var n: int = line_before.length()
	while i < n:
		var ch: String = line_before[i]
		var nxt: String = line_before[i + 1] if i + 1 < n else ""
		if not in_str and not in_char:
			if ch == "/" and nxt == "/":
				return true
			if ch == "\"":
				in_str = true
			elif ch == "'":
				in_char = true
		elif in_str:
			if ch == "\\":
				i += 1
			elif ch == "\"":
				in_str = false
		elif in_char:
			if ch == "\\":
				i += 1
			elif ch == "'":
				in_char = false
		i += 1
	return in_str or in_char


# ==============================================================================
# LIGHTWEIGHT PURE-GDSCRIPT LIVE LINTER (Unclosed / Mismatched {}, (), [])
# ==============================================================================

func _run_live_lint(code_edit: CodeEdit) -> void:
	if not is_instance_valid(code_edit):
		return

	_clear_lint_highlights(code_edit)

	var src: String = code_edit.text
	var n: int = src.length()
	var line_count: int = code_edit.get_line_count()

	var stack: Array = []
	var mismatch_lines: Dictionary = {}
	var unclosed_lines: Dictionary = {}
	var first_msg: String = ""
	_first_lint_issue_line = -1

	var line: int = 0
	var i: int = 0
	var state: int = 0 # 0=code, 1=line_comment, 2=block_comment, 3=normal_str, 4=verbatim_str, 5=char_lit

	while i < n:
		var ch: String = src[i]
		var nxt: String = src[i + 1] if i + 1 < n else ""

		if ch == "\n":
			line += 1
			if state == 1 or state == 3 or state == 5:
				state = 0
			i += 1
			continue

		if state == 0:
			if ch == "/" and nxt == "/":
				state = 1
				i += 2
				continue
			elif ch == "/" and nxt == "*":
				state = 2
				i += 2
				continue
			elif ch == "@" and nxt == "\"":
				state = 4
				i += 2
				continue
			elif ch == "$" and nxt == "@" and i + 2 < n and src[i + 2] == "\"":
				state = 4
				i += 3
				continue
			elif ch == "\"":
				state = 3
				i += 1
				continue
			elif ch == "'":
				state = 5
				i += 1
				continue
			elif ch == "{":
				stack.push_back(["}", "{", line])
			elif ch == "(":
				stack.push_back([")", "(", line])
			elif ch == "[":
				stack.push_back(["]", "[", line])
			elif ch == "}" or ch == ")" or ch == "]":
				if stack.is_empty():
					mismatch_lines[line] = true
					if first_msg.is_empty():
						first_msg = "⚠ Unexpected '" + ch + "' (Ln " + str(line + 1) + ")"
						_first_lint_issue_line = line
				else:
					var top: Array = stack.pop_back()
					if str(top[0]) != ch:
						mismatch_lines[line] = true
						unclosed_lines[int(top[2])] = true
						if first_msg.is_empty():
							first_msg = "⚠ Unclosed '" + str(top[1]) + "' on Ln " + str(int(top[2]) + 1) + " (got '" + ch + "' Ln " + str(line + 1) + ")"
							_first_lint_issue_line = int(top[2])
		elif state == 2:
			if ch == "*" and nxt == "/":
				state = 0
				i += 2
				continue
		elif state == 3:
			if ch == "\\":
				i += 2
				continue
			elif ch == "\"":
				state = 0
		elif state == 4:
			if ch == "\"" and nxt == "\"":
				i += 2
				continue
			elif ch == "\"":
				state = 0
		elif state == 5:
			if ch == "\\":
				i += 2
				continue
			elif ch == "'":
				state = 0

		i += 1

	for remaining in stack:
		var rem_arr: Array = remaining
		var open_ln: int = int(rem_arr[2])
		unclosed_lines[open_ln] = true
		if first_msg.is_empty():
			first_msg = "⚠ Unclosed '" + str(rem_arr[1]) + "' (Ln " + str(open_ln + 1) + ")"
			_first_lint_issue_line = open_ln

	var touched: Array[int] = []
	for u_ln_v in unclosed_lines.keys():
		var u_ln: int = int(u_ln_v)
		if u_ln >= 0 and u_ln < line_count:
			code_edit.set_line_background_color(u_ln, LINT_UNCLOSED_COLOR)
			touched.append(u_ln)
	for m_ln_v in mismatch_lines.keys():
		var m_ln: int = int(m_ln_v)
		if m_ln >= 0 and m_ln < line_count:
			code_edit.set_line_background_color(m_ln, LINT_MISMATCH_COLOR)
			if not touched.has(m_ln):
				touched.append(m_ln)

	_lint_lines_by_editor[code_edit.get_instance_id()] = touched
	_update_lint_badge(first_msg)


func _clear_lint_highlights(code_edit: CodeEdit) -> void:
	var inst_id: int = code_edit.get_instance_id()
	if not _lint_lines_by_editor.has(inst_id):
		return
	var prev_lines: Array = _lint_lines_by_editor[inst_id]
	var total: int = code_edit.get_line_count()
	for ln_v in prev_lines:
		var ln: int = int(ln_v)
		if ln >= 0 and ln < total:
			code_edit.set_line_background_color(ln, LINT_CLEAR_COLOR)
	_lint_lines_by_editor.erase(inst_id)


# ==============================================================================
# SCRIPT EDITOR TOOLBAR UI (Offline C# Lint Badge + .NET Root Indicator)
# ==============================================================================

func _install_toolbar_ui() -> void:
	if not is_instance_valid(_script_editor):
		return

	var menu_hbox: HBoxContainer = null
	for child in _script_editor.get_children():
		if child is VBoxContainer:
			for sub in child.get_children():
				if sub is HBoxContainer:
					menu_hbox = sub as HBoxContainer
					break
		if menu_hbox != null:
			break

	if menu_hbox == null:
		return

	_toolbar_box = HBoxContainer.new()
	_toolbar_box.add_theme_constant_override("separation", 8)
	_toolbar_box.visible = false
	menu_hbox.add_child(_toolbar_box)

	var sep: VSeparator = VSeparator.new()
	_toolbar_box.add_child(sep)

	_lint_btn = Button.new()
	_lint_btn.flat = true
	_lint_btn.text = "✓ C# Lint OK"
	_lint_btn.tooltip_text = "Offline pure-GDScript C# live brace & parenthesis linter (click to jump to issue)"
	_lint_btn.add_theme_color_override("font_color", Color(0.42, 0.85, 0.58))
	_lint_btn.pressed.connect(_on_lint_badge_pressed)
	_toolbar_box.add_child(_lint_btn)

	_dotnet_lbl = Label.new()
	_dotnet_lbl.text = "• .NET Ready" if _dotnet_configured_ok else "• .NET Not Found"
	_dotnet_lbl.tooltip_text = ("DOTNET_ROOT: " + _resolved_dotnet_dir) if not _resolved_dotnet_dir.is_empty() else "Set Editor Settings -> csharp_editor_mod/dotnet_root"
	_dotnet_lbl.add_theme_font_size_override("font_size", 12)
	_dotnet_lbl.add_theme_color_override("font_color", Color(0.48, 0.78, 0.98) if _dotnet_configured_ok else Color(0.95, 0.65, 0.30))
	_toolbar_box.add_child(_dotnet_lbl)


func _set_toolbar_cs_active(active: bool) -> void:
	if is_instance_valid(_toolbar_box):
		_toolbar_box.visible = active


func _update_lint_badge(issue_msg: String) -> void:
	if not is_instance_valid(_lint_btn):
		return
	if issue_msg.is_empty():
		_lint_btn.text = "✓ C# Lint OK"
		_lint_btn.add_theme_color_override("font_color", Color(0.42, 0.85, 0.58))
	else:
		_lint_btn.text = issue_msg
		_lint_btn.add_theme_color_override("font_color", Color(0.98, 0.65, 0.25))


func _on_lint_badge_pressed() -> void:
	if _first_lint_issue_line >= 0 and is_instance_valid(_active_code_edit):
		_active_code_edit.set_caret_line(_first_lint_issue_line)
		_active_code_edit.center_viewport_to_caret()
		_active_code_edit.grab_focus()
