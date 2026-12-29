@tool
extends EditorSyntaxHighlighter

## Native EditorSyntaxHighlighter for C# (.cs) files in Godot 4's built-in ScriptEditor.
## Extends EditorSyntaxHighlighter (rather than raw CodeHighlighter) so ScriptTextEditor's
## internal Ref<EditorSyntaxHighlighter> state saving never crashes on null casts.

const COL_DEFAULT := Color("#d4d4d4")
const COL_CONTROL_KW := Color("#c586c0")
const COL_STORAGE_KW := Color("#569cd6")
const COL_PRIMITIVE := Color("#4fc1ff")
const COL_GODOT_CLASS := Color("#4ec9b0")
const COL_ATTRIBUTE := Color("#d7ba7d")
const COL_STRING := Color("#ce9178")
const COL_VERBATIM_STR := Color("#d69d85")
const COL_COMMENT := Color("#6a9955")
const COL_PREPROC := Color("#9b9b9b")
const COL_NUMBER := Color("#b5cea8")
const COL_FUNCTION := Color("#dcdcaa")
const COL_MEMBER := Color("#9cdcfe")
const COL_SYMBOL := Color("#d4d4d4")

const STATE_NORMAL := 0
const STATE_BLOCK_COMMENT := 1
const STATE_VERBATIM_STRING := 2

## Shared identifier -> Color map populated once at startup
var token_colors: Dictionary = {}

## Per-instance multi-line state cache: line_index -> end_state (int)
var _line_end_states: Dictionary = {}
var _HighlighterScript: GDScript


func setup(shared_token_colors: Dictionary, self_script: GDScript) -> void:
	token_colors = shared_token_colors
	_HighlighterScript = self_script


func _get_name() -> String:
	return "C# (Dark+)"


func _get_supported_languages() -> PackedStringArray:
	return PackedStringArray(["C#", "CSharpScript", "TextFile"])


func _create() -> EditorSyntaxHighlighter:
	var scr: GDScript = _HighlighterScript if _HighlighterScript != null else (get_script() as GDScript)
	var inst: EditorSyntaxHighlighter = scr.new()
	inst.call("setup", token_colors, scr)
	return inst


func _clear_highlighting_cache() -> void:
	_line_end_states.clear()


func _update_cache() -> void:
	_line_end_states.clear()


func _get_start_state_for_line(target_line: int, te: TextEdit) -> int:
	if target_line <= 0:
		return STATE_NORMAL
	if _line_end_states.has(target_line - 1):
		return int(_line_end_states[target_line - 1])

	# Scan forward from nearest cached line (bounded so huge files stay instant)
	var scan_from: int = maxi(0, target_line - 250)
	var st: int = STATE_NORMAL
	for back in range(target_line - 1, scan_from - 1, -1):
		if _line_end_states.has(back):
			st = int(_line_end_states[back])
			scan_from = back + 1
			break

	var total: int = te.get_line_count()
	for ln in range(scan_from, mini(target_line, total)):
		st = _scan_line_end_state(te.get_line(ln), st)
		_line_end_states[ln] = st
	return st


static func _scan_line_end_state(line_str: String, start_state: int) -> int:
	var st: int = start_state
	var i: int = 0
	var n: int = line_str.length()
	while i < n:
		var c: int = line_str.unicode_at(i)
		var nxt: int = line_str.unicode_at(i + 1) if i + 1 < n else 0
		if st == STATE_NORMAL:
			if c == 47 and nxt == 47: # //
				return STATE_NORMAL
			elif c == 47 and nxt == 42: # /*
				st = STATE_BLOCK_COMMENT
				i += 2
				continue
			elif c == 64 and nxt == 34: # @"
				st = STATE_VERBATIM_STRING
				i += 2
				continue
			elif c == 36 and nxt == 64 and i + 2 < n and line_str.unicode_at(i + 2) == 34: # $@"
				st = STATE_VERBATIM_STRING
				i += 3
				continue
			elif c == 34: # "
				i += 1
				while i < n:
					var sc: int = line_str.unicode_at(i)
					if sc == 92: # \
						i += 2
						continue
					if sc == 34:
						break
					i += 1
			elif c == 39: # '
				i += 1
				while i < n:
					var cc: int = line_str.unicode_at(i)
					if cc == 92:
						i += 2
						continue
					if cc == 39:
						break
					i += 1
		elif st == STATE_BLOCK_COMMENT:
			if c == 42 and nxt == 47: # */
				st = STATE_NORMAL
				i += 2
				continue
		elif st == STATE_VERBATIM_STRING:
			if c == 34:
				if nxt == 34: # "" escaped quote
					i += 2
					continue
				else:
					st = STATE_NORMAL
		i += 1
	return st


func _get_line_syntax_highlighting(line: int) -> Dictionary:
	var te: TextEdit = get_text_edit()
	if not is_instance_valid(te):
		return {}
	if line < 0 or line >= te.get_line_count():
		return {}

	var s: String = te.get_line(line)
	var n: int = s.length()
	if n == 0:
		_line_end_states[line] = _get_start_state_for_line(line, te)
		return {}

	var out: Dictionary = {}
	var st: int = _get_start_state_for_line(line, te)
	var i: int = 0
	var prev_non_ws_char: int = 0

	# Check preprocessor directive at start of line (e.g. #region, #if, #endif)
	if st == STATE_NORMAL:
		var first_non_ws: int = 0
		while first_non_ws < n and (s.unicode_at(first_non_ws) == 32 or s.unicode_at(first_non_ws) == 9):
			first_non_ws += 1
		if first_non_ws < n and s.unicode_at(first_non_ws) == 35: # '#'
			out[first_non_ws] = {"color": COL_PREPROC}
			_line_end_states[line] = STATE_NORMAL
			return out

	while i < n:
		if st == STATE_BLOCK_COMMENT:
			out[i] = {"color": COL_COMMENT}
			var close_idx: int = s.find("*/", i)
			if close_idx < 0:
				_line_end_states[line] = STATE_BLOCK_COMMENT
				return out
			i = close_idx + 2
			st = STATE_NORMAL
			continue

		if st == STATE_VERBATIM_STRING:
			out[i] = {"color": COL_VERBATIM_STR}
			while i < n:
				if s.unicode_at(i) == 34: # "
					if i + 1 < n and s.unicode_at(i + 1) == 34:
						i += 2
						continue
					i += 1
					st = STATE_NORMAL
					break
				i += 1
			if st == STATE_VERBATIM_STRING:
				_line_end_states[line] = STATE_VERBATIM_STRING
				return out
			continue

		var c: int = s.unicode_at(i)

		# Skip whitespace
		if c == 32 or c == 9 or c == 13:
			i += 1
			continue

		var nxt: int = s.unicode_at(i + 1) if i + 1 < n else 0

		# Single-line comment //
		if c == 47 and nxt == 47:
			out[i] = {"color": COL_COMMENT}
			_line_end_states[line] = STATE_NORMAL
			return out

		# Multi-line comment /*
		if c == 47 and nxt == 42:
			out[i] = {"color": COL_COMMENT}
			var end_blk: int = s.find("*/", i + 2)
			if end_blk < 0:
				_line_end_states[line] = STATE_BLOCK_COMMENT
				return out
			i = end_blk + 2
			continue

		# Verbatim string @"..." or $@"..."
		if (c == 64 and nxt == 34) or (c == 36 and nxt == 64 and i + 2 < n and s.unicode_at(i + 2) == 34):
			out[i] = {"color": COL_VERBATIM_STR}
			i += 2 if c == 64 else 3
			st = STATE_VERBATIM_STRING
			while i < n:
				if s.unicode_at(i) == 34:
					if i + 1 < n and s.unicode_at(i + 1) == 34:
						i += 2
						continue
					i += 1
					st = STATE_NORMAL
					break
				i += 1
			if st == STATE_VERBATIM_STRING:
				_line_end_states[line] = STATE_VERBATIM_STRING
				return out
			prev_non_ws_char = 34
			continue

		# Interpolated $"..." or regular "..." string
		if (c == 36 and nxt == 34) or c == 34:
			out[i] = {"color": COL_STRING}
			i += 2 if c == 36 else 1
			while i < n:
				var sc: int = s.unicode_at(i)
				if sc == 92: # \
					i += 2
					continue
				if sc == 34: # "
					i += 1
					break
				i += 1
			prev_non_ws_char = 34
			continue

		# Character literal '...'
		if c == 39:
			out[i] = {"color": COL_STRING}
			i += 1
			while i < n:
				var cc: int = s.unicode_at(i)
				if cc == 92:
					i += 2
					continue
				if cc == 39:
					i += 1
					break
				i += 1
			prev_non_ws_char = 39
			continue

		# Numbers (including hex 0x, floats 0.15f / 1.0d / 1_000)
		if (c >= 48 and c <= 57) or (c == 46 and nxt >= 48 and nxt <= 57):
			out[i] = {"color": COL_NUMBER}
			i += 1
			while i < n:
				var nc: int = s.unicode_at(i)
				var is_num_part: bool = (
					(nc >= 48 and nc <= 57)
					or (nc >= 65 and nc <= 70)
					or (nc >= 97 and nc <= 102)
					or nc == 46 or nc == 95 or nc == 120 or nc == 88
					or nc == 109 or nc == 77 or nc == 117 or nc == 85 or nc == 108 or nc == 76
				)
				if not is_num_part:
					break
				i += 1
			prev_non_ws_char = 48
			continue

		# Identifiers / Keywords / Types / Attributes / Methods
		if _is_ident_start(c) or (c == 64 and _is_ident_start(nxt)):
			var start_col: int = i
			if c == 64:
				i += 1
			var word_start: int = i
			while i < n and _is_ident_part(s.unicode_at(i)):
				i += 1
			var word: String = s.substr(word_start, i - word_start)

			var col: Color = COL_DEFAULT
			if c != 64 and token_colors.has(word):
				col = token_colors[word]
			else:
				# Look ahead past spaces (and optional generic `<...>`) to detect method calls `Foo(`
				var look: int = i
				while look < n and (s.unicode_at(look) == 32 or s.unicode_at(look) == 9):
					look += 1
				var is_call: bool = false
				if look < n and s.unicode_at(look) == 40: # '('
					is_call = true
				elif look < n and s.unicode_at(look) == 60: # '<' generic call check e.g. GetNodeOrNull<Area2D>(
					var close_ang: int = _find_matching_angle(s, look)
					if close_ang > look and close_ang + 1 < n and s.unicode_at(close_ang + 1) == 40:
						is_call = true

				if is_call:
					col = COL_FUNCTION
				elif prev_non_ws_char == 91 and word.length() > 0 and s.unicode_at(word_start) >= 65 and s.unicode_at(word_start) <= 90:
					# PascalCase identifier immediately after `[` -> C# Attribute e.g. [Export], [Signal]
					col = COL_ATTRIBUTE
				elif prev_non_ws_char == 46: # '.'
					col = COL_MEMBER

			out[start_col] = {"color": col}
			prev_non_ws_char = s.unicode_at(i - 1)
			continue

		# Symbols / Punctuation
		out[i] = {"color": COL_SYMBOL}
		prev_non_ws_char = c
		i += 1

	_line_end_states[line] = st
	return out


static func _is_ident_start(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or code == 95


static func _is_ident_part(code: int) -> bool:
	return (code >= 65 and code <= 90) or (code >= 97 and code <= 122) or (code >= 48 and code <= 57) or code == 95


static func _find_matching_angle(s: String, open_idx: int) -> int:
	var depth: int = 0
	var n: int = s.length()
	for idx in range(open_idx, n):
		var c: int = s.unicode_at(idx)
		if c == 60: # '<'
			depth += 1
		elif c == 62: # '>'
			depth -= 1
			if depth == 0:
				return idx
		elif c == 59 or c == 123 or c == 125 or c == 40 or c == 41:
			return -1
	return -1
