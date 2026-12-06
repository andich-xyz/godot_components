@tool
extends EditorPlugin


const IDENTIFIER_CHARS: StringName = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz1234567890_"

var _context_menu_plugin: EditorContextMenuPlugin = preload("uid://b56wemuefoxsm").new()
var _ce: CodeEdit


func _enter_tree() -> void:

	add_context_menu_plugin(EditorContextMenuPlugin.CONTEXT_SLOT_SCRIPT_EDITOR_CODE, _context_menu_plugin)

	var script_editor := EditorInterface.get_script_editor()
	script_editor.editor_script_changed.connect(_on_editor_script_changed)

	_refresh_ce()


func _exit_tree() -> void:

	remove_context_menu_plugin(_context_menu_plugin)


func _refresh_ce() -> void:

	var new_ce: CodeEdit = null
	var seb := EditorInterface.get_script_editor().get_current_editor()
	if seb:
		new_ce = seb.get_base_editor() as CodeEdit

	if _ce:
		if _ce.code_completion_requested.is_connected(_on_code_completion_requested):
			_ce.code_completion_requested.disconnect(_on_code_completion_requested)

	_ce = new_ce

	if _ce:
		if not _ce.code_completion_requested.is_connected(_on_code_completion_requested):
			_ce.code_completion_requested.connect(_on_code_completion_requested)


func _on_editor_script_changed(script: Object) -> void:

	_refresh_ce()


func _on_code_completion_requested() -> void:

	if not _ce:
		return
	if _ce.get_caret_count() != 1:
		return

	var text := _ce.get_text_for_code_completion()
	var request_idx := text.find(char(0xFFFF))

	var pre_text := text.substr(0, request_idx)
	var line_begin := pre_text.rfind("\n")
	if line_begin != -1:
		pre_text = pre_text.substr(line_begin + 1)
	if not pre_text.ends_with(".connect(") and not pre_text.ends_with(".disconnect("):
		return

	var post_text := text.substr(request_idx + 1)
	var line_end := post_text.find("\n")
	if line_end != -1:
		post_text = post_text.substr(0, line_end)
	if not post_text.is_empty() and post_text[0].is_valid_ascii_identifier():
		return

	var last_dot := pre_text.rfind(".")
	var signal_name := _get_last_symbol(pre_text, last_dot)
	if signal_name.is_empty():
		return

	var obj_name: String
	var second_last_dot := pre_text.rfind(".", last_dot - signal_name.length())
	if second_last_dot != -1:
		obj_name = _get_last_symbol(pre_text, second_last_dot)

	obj_name = _trim_underscores(obj_name)
	signal_name = _trim_underscores(signal_name)

	var format_values := {
		"NodeName": obj_name.to_pascal_case(),
		"nodeName": obj_name.to_camel_case(),
		"node_name": obj_name.to_snake_case(),
		"SignalName": signal_name.to_pascal_case(),
		"signalName": signal_name.to_camel_case(),
		"signal_name": signal_name.to_snake_case() }

	var callback_name: String
	if obj_name.is_empty():
		callback_name = ProjectSettings.get_setting_with_override("editor/naming/default_signal_callback_to_self_name").format(format_values)
	else:
		callback_name = ProjectSettings.get_setting_with_override("editor/naming/default_signal_callback_name").format(format_values)

	_ce.add_code_completion_option(
			CodeEdit.KIND_SIGNAL,
			callback_name,
			callback_name,
			Color.WHITE,
			EditorInterface.get_editor_theme().get_icon(&"Slot", &"EditorIcons"),
			null,
			CodeEdit.CodeCompletionLocation.LOCATION_PARENT_MASK)
	_ce.update_code_completion_options(true)


func _get_last_symbol(s: String, end: int = -1) -> String:

	var symbol := ""
	if end == 0:
		end = s.length()
	for i in range(end - 1, -1, -1):
		var c := s[i]
		if c in IDENTIFIER_CHARS:
			symbol = c + symbol
		else:
			break
	return symbol


func _trim_underscores(s: String) -> String:

	for i in 100:
		var trimmed_s := s.trim_prefix("_").trim_suffix("_")
		if trimmed_s == s:
			break
		s = trimmed_s
	return s
