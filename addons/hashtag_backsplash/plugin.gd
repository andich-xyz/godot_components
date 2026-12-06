@tool
extends EditorPlugin


const SETTINGS_GROUP: String = "cozy_cube/hashtag_backsplash"
const BACKSPLASH_OPACITY_SETTING_NAME: String = SETTINGS_GROUP + "/backsplash_opacity"
const SCROLLING_EXTRA_OPACITY_SETTING_NAME: String = SETTINGS_GROUP + "/scrolling_extra_opacity"
const VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME: String = SETTINGS_GROUP + "/viewport_passthrough_opacity"

const HashtagBacksplash: GDScript = preload("uid://co024mb8fb7om")

var _backsplash: HashtagBacksplash


func _enter_tree() -> void:

	var settings := EditorInterface.get_editor_settings()

	if not settings.has_setting(BACKSPLASH_OPACITY_SETTING_NAME):
		settings.set_setting(BACKSPLASH_OPACITY_SETTING_NAME, HashtagBacksplash.DEFAULT_BACKSPLASH_OPACITY)
	settings.set_initial_value(BACKSPLASH_OPACITY_SETTING_NAME, HashtagBacksplash.DEFAULT_BACKSPLASH_OPACITY, false)
	settings.add_property_info({
		"name": BACKSPLASH_OPACITY_SETTING_NAME,
		"type": TYPE_FLOAT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "0.0,1.0,0.01"
	})

	if not settings.has_setting(SCROLLING_EXTRA_OPACITY_SETTING_NAME):
		settings.set_setting(SCROLLING_EXTRA_OPACITY_SETTING_NAME, HashtagBacksplash.DEFAULT_SCROLLING_EXTRA_OPACITY)
	settings.set_initial_value(SCROLLING_EXTRA_OPACITY_SETTING_NAME, HashtagBacksplash.DEFAULT_SCROLLING_EXTRA_OPACITY, false)
	settings.add_property_info({
		"name": SCROLLING_EXTRA_OPACITY_SETTING_NAME,
		"type": TYPE_FLOAT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "0.0,1.0,0.01"
	})

	if not settings.has_setting(VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME):
		settings.set_setting(VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME, HashtagBacksplash.DEFAULT_VIEWPORT_PASSTHROUGH_OPACITY)
	settings.set_initial_value(VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME, HashtagBacksplash.DEFAULT_VIEWPORT_PASSTHROUGH_OPACITY, false)
	settings.add_property_info({
		"name": VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME,
		"type": TYPE_FLOAT,
		"hint": PROPERTY_HINT_RANGE,
		"hint_string": "0.0,1.0,0.01"
	})

	for obsolete_setting in [
			"text_editor/backsplash/backsplash_opacity",
			SETTINGS_GROUP + "/opacity"]:
		if settings.has_setting(obsolete_setting):
			settings.set_setting(obsolete_setting, null)

	_embed_backsplash()

	settings.settings_changed.connect(_on_editor_settings_changed)

	var se := EditorInterface.get_script_editor()
	se.editor_script_changed.connect(_on_editor_script_changed)


func _exit_tree() -> void:

	if _backsplash:
		_backsplash.free()

	var settings := EditorInterface.get_editor_settings()
	settings.settings_changed.disconnect(_on_editor_settings_changed)

	var se := EditorInterface.get_script_editor()
	se.editor_script_changed.disconnect(_on_editor_script_changed)


func _disable_plugin() -> void:

	var settings := EditorInterface.get_editor_settings()
	if settings.has_setting(BACKSPLASH_OPACITY_SETTING_NAME):
		settings.set_setting(BACKSPLASH_OPACITY_SETTING_NAME, null)
	if settings.has_setting(SCROLLING_EXTRA_OPACITY_SETTING_NAME):
		settings.set_setting(SCROLLING_EXTRA_OPACITY_SETTING_NAME, null)
	if settings.has_setting(VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME):
		settings.set_setting(VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME, null)


func _embed_backsplash() -> void:

	if _backsplash and _backsplash.get_parent():
		_backsplash.get_parent().remove_child(_backsplash)

	var seb := EditorInterface.get_script_editor().get_current_editor()
	var ce: CodeEdit
	if seb:
		ce = seb.get_base_editor() as CodeEdit
	if ce:
		if not _backsplash:
			_backsplash = HashtagBacksplash.new()
		ce.add_child(_backsplash)
		_apply_settings()


func _apply_settings() -> void:

	if not _backsplash:
		return
	var settings := EditorInterface.get_editor_settings()
	if settings.has_setting(BACKSPLASH_OPACITY_SETTING_NAME):
		_backsplash.backsplash_opacity = settings.get_setting(BACKSPLASH_OPACITY_SETTING_NAME)
	if settings.has_setting(SCROLLING_EXTRA_OPACITY_SETTING_NAME):
		_backsplash.scrolling_extra_opacity = settings.get_setting(SCROLLING_EXTRA_OPACITY_SETTING_NAME)
	if settings.has_setting(VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME):
		_backsplash.viewport_passthrough_opacity = settings.get_setting(VIEWPORT_PASSTHROUGH_OPACITY_SETTING_NAME)
	var bgc: Color = settings.get_setting("text_editor/theme/highlighting/background_color")
	bgc.a = 1
	_backsplash.bg_color = bgc
	_backsplash.queue_redraw()


func _on_editor_script_changed(script: Script) -> void:

	_embed_backsplash()


func _on_editor_settings_changed() -> void:

	var settings := EditorInterface.get_editor_settings()
	if settings.check_changed_settings_in_group("text_editor/theme/highlighting") or\
			settings.check_changed_settings_in_group(SETTINGS_GROUP):
		_apply_settings()
