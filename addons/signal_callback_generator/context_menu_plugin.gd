@tool
extends EditorContextMenuPlugin


var _ce_container: Control


func _popup_menu(paths: PackedStringArray) -> void:

	_ce_container = EditorInterface.get_script_editor().get_current_editor().get_parent()

	var ce: CodeEdit = Engine.get_main_loop().root.get_node(paths[0])
	var callback_name := ce.get_word_at_pos(ce.get_local_mouse_pos())
	if not callback_name:
		return

	var line_col := ce.get_line_column_at_pos(ce.get_local_mouse_pos())
	var line_text := ce.get_line(line_col.y)
	if line_text.find("connect(" + callback_name) == -1:
		return

	var text := ce.get_text_for_symbol_lookup()
	var click_idx := text.find(char(0xFFFF))
	text = text.substr(0, click_idx) + text.substr(click_idx + 1)
	var click_col_offset := click_idx - text.find(callback_name, maxi(0, click_idx - callback_name.length()))

	var is_disconnect := line_text.rfind("disconnect(" + callback_name) != -1
	var signal_name_line := line_col.y
	var signal_name_col := line_col.x - click_col_offset - (12 if is_disconnect else 9)
	add_context_menu_item(
			"Generate Callback",
			_generate_callback.bind(signal_name_line, signal_name_col, callback_name, true),
			EditorInterface.get_editor_theme().get_icon(&"Slot", &"EditorIcons"))
	add_context_menu_item(
			"Copy Callback to Clipboard",
			_generate_callback.bind(signal_name_line, signal_name_col, callback_name, false, ce.get_caret_line(), ce.get_caret_column()),
			EditorInterface.get_editor_theme().get_icon(&"Slot", &"EditorIcons"))


func _get_open_editors_including_docs() -> Array[Control]:

	var editors: Array[Control]
	for child in _ce_container.get_children():
		if child is Control:
			editors.append(child)
	return editors


func _get_current_editor_including_docs() -> Control:

	for child in _ce_container.get_children():
		if child is Control and child.is_visible_in_tree():
			return child
	return null


func _generate_callback(
		ce: CodeEdit,
		signal_name_line: int,
		signal_name_col: int,
		callback_name: StringName,
		insert: bool,
		orig_line: int = 0,
		orig_col: int = 0) -> void:

	var prev_open_editors := _get_open_editors_including_docs()
	var prev_editor := EditorInterface.get_script_editor().get_current_editor()
	var prev_script := EditorInterface.get_script_editor().get_current_script()
	var orig_scroll := ce.scroll_vertical
	var settings := EditorInterface.get_editor_settings()

	var signal_name := ce.get_word_at_pos(ce.get_pos_at_line_column(signal_name_line, signal_name_col))
	ce.call_deferred(&"emit_signal", &"symbol_lookup", signal_name, signal_name_line, signal_name_col)
	await ce.symbol_lookup

	var found: bool
	var args_text: String

	var curr_editor := _get_current_editor_including_docs()
	if curr_editor is ScriptEditorBase:

		var new_ce := curr_editor.get_base_editor() as CodeEdit
		var line_text := new_ce.get_line(new_ce.get_caret_line())
		if line_text.contains("signal "):
			found = true
			var args_start := line_text.find("(") + 1
			var args_end := line_text.find(")", args_start)
			args_text = line_text.substr(args_start, args_end - args_start)

	elif curr_editor.get_class() == &"EditorHelp":

		for signal_info in ClassDB.class_get_signal_list(curr_editor.name):
			if signal_info.name != signal_name:
				continue
			found = true
			var args: Array = signal_info["args"]
			var add_types: bool = settings.get_setting("text_editor/completion/add_type_hints")
			for i in args.size():
				if i > 0:
					args_text += ", "
				var arg: Dictionary = args[i]
				args_text += arg["name"]
				if not add_types:
					continue
				var type: int = arg["type"]
				if type == TYPE_NIL:
					continue
				args_text += ": " + type_string(arg["type"])
				match arg["hint"]:
					PROPERTY_HINT_ARRAY_TYPE, PROPERTY_HINT_DICTIONARY_TYPE:
						args_text += "[" + arg["hint_string"] + "]"
			break

	if curr_editor not in prev_open_editors:
		curr_editor.free()

	if found:

		var callback_code: String
		if insert:
			callback_code += "\n\n"
		callback_code += "func " + callback_name + "(" + args_text + ") -> void:\n\tpass"

		if insert:

			var indent := 0

			for line in range(signal_name_line - 1, -1, -1):
				var line_tokens := _split_line(ce.get_line(line))
				if line_tokens.is_empty():
					continue
				if line_tokens[0] == "set":
					indent = ce.get_indent_level(line) / ce.get_tab_size() - 1
					break
				if line_tokens[0] == "func":
					indent = ce.get_indent_level(line) / ce.get_tab_size()
					break
				if line_tokens[0] == "class":
					indent = ce.get_indent_level(line) / ce.get_tab_size() + 1
					break

			if indent > 0:
				callback_code = callback_code.indent("\t".repeat(indent))
			if settings.get_setting("text_editor/behavior/indent/type") == 1:
				callback_code = callback_code.replace("\t", " ".repeat(settings.get_setting("text_editor/behavior/indent/size")))

			var end := ce.get_line_column_at_pos(Vector2i(INT32_MAX, INT32_MAX))
			ce.insert_text(callback_code, end.y, end.x)
			end = ce.get_line_column_at_pos(Vector2i(INT32_MAX, INT32_MAX))
			if prev_editor:
				prev_editor.request_open_script_at_line.emit(prev_script, end.y + 1)
				ce.set_caret_line(end.y)
				ce.set_caret_column(end.x)
				ce.scroll_vertical = orig_scroll

		else:

			DisplayServer.clipboard_set(callback_code)
			if prev_editor:
				if prev_editor == curr_editor:
					ce.set_caret_line(orig_line)
					ce.set_caret_column(orig_col)
					ce.scroll_vertical = orig_scroll
				else:
					prev_editor.request_open_script_at_line.emit(prev_script, signal_name_line)


func _split_line(s: String) -> PackedStringArray:

	var delims := " \t()"
	var tokens: PackedStringArray
	var start := 0
	var i := 0
	while i < s.length():
		if s[i] in delims:
			if start < i:
				tokens.append(s.substr(start, i - start))
			start = i + 1
		i += 1
	if start < i:
		tokens.append(s.substr(start, i - start))
	for j in range(tokens.size() - 1, -1, -1):
		if tokens[j].begins_with("@"):
			tokens.remove_at(j)
	return tokens
