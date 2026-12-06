@tool
extends Control

#- 🔧This is a backsplash!



# INSTRUCTIONS: 					#------- 🤓
# Hashtag, dash, space, then whatever you want.
# Add more dashes to control scaling.
# By default, backsplash starts BELOW comment (hashtag is top-left corner).
# Use ">" after dashes to make backsplash start AFTER the comment instead.
# Use "|" after dashes to make backsplash text flow vertically.
# If comment is a texture resource path, backsplash will be texture instead of text.
# If comment is a scene resource path, backsplash will be a render of scene.
# Use 🖌️ button in script editor status bar to toggle backsplashes.
# Use 🖼️ button in script editor status bar to toggle 3D viewport passthrough.
# Customizations in editor settings under "cozy_cube/hashtag_backsplash".
# Examples in script! #---> 👇
#
# Format for scene backsplash (ADVANCED FANCY STUFF!):
# <path> <aspect> <cam_pos> <cam_rot> <fov> <slide_speed> <orbit_speed> <flags>
# All arguments except <path> are optional. Use _ to leave an argument as default.
# <cam_pos> and <cam_rot> are formatted like (x,y,z) with no spaces.
# <flags> can be the following letters:
#   'c': clear background
#   'u': unlit

const DEFAULT_BACKSPLASH_OPACITY: float = 0.25
const DEFAULT_SCROLLING_EXTRA_OPACITY: float = 0.15
const DEFAULT_VIEWPORT_PASSTHROUGH_OPACITY: float = 0.25

var backsplash_opacity: float = DEFAULT_BACKSPLASH_OPACITY
var scrolling_extra_opacity: float = DEFAULT_SCROLLING_EXTRA_OPACITY
var viewport_passthrough_opacity: float = DEFAULT_VIEWPORT_PASSTHROUGH_OPACITY
var bg_color: Color

var _ce: CodeEdit
var _separator: VSeparator
var _bs_toggle_button: Button
var _vp_toggle_button: Button
var _bs_coords: Array[Vector2i]
var _bs_scalars: PackedInt32Array
var _bs_outwards: Array[bool]
var _bs_verticals: Array[bool]
var _bs_strings: PackedStringArray
var _bs_extras: Array
var _bs_scn_vps: Dictionary[PackedScene, SubViewport]
var _prev_scroll: Vector2
var _scrolling_highlight_ratio: float
var _orig_stylebox: StyleBoxFlat
var _stylebox_override: StyleBoxFlat

static var _bs_on: bool = true
static var _vp_on: bool = false


func _enter_tree() -> void:

	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	show_behind_parent = true

	_ce = get_parent() as CodeEdit
	if _ce:
#-| 🫳|||||||||🫴
		if not _separator:
			_separator = VSeparator.new()
		if not _bs_toggle_button:
			_bs_toggle_button = Button.new()
			_bs_toggle_button.toggle_mode = true
			_bs_toggle_button.set_pressed_no_signal(_bs_on)
			_bs_toggle_button.flat = true
			_bs_toggle_button.icon = EditorInterface.get_editor_theme().get_icon(&"Paint", &"EditorIcons")
			_bs_toggle_button.toggled.connect(_on_bs_toggle_button_toggled)
		if not _vp_toggle_button:
			_vp_toggle_button = Button.new()
			_vp_toggle_button.toggle_mode = true
			_vp_toggle_button.set_pressed_no_signal(_vp_on)
			_vp_toggle_button.flat = true
			_vp_toggle_button.icon = EditorInterface.get_editor_theme().get_icon(&"ViewportTexture", &"EditorIcons")
			_vp_toggle_button.toggled.connect(_on_vp_toggle_button_toggled)

		var status_bar := _ce.get_parent().get_child(_ce.get_index() + 1)
		status_bar.add_child(_separator)
		status_bar.add_child(_bs_toggle_button)
		status_bar.add_child(_vp_toggle_button)

		_ce.remove_theme_stylebox_override(&"normal")
		_stylebox_override = _ce.get_theme_stylebox(&"normal").duplicate()
		_stylebox_override.bg_color = Color.TRANSPARENT
		_ce.add_theme_stylebox_override(&"normal", _stylebox_override)

		_ce.text_changed.connect(_on_text_changed)
		_ce.draw.connect(queue_redraw)

	_analyze()
	_refresh_processing()


func _exit_tree() -> void:

	if _separator and _separator.get_parent():
		_separator.get_parent().remove_child(_separator)
	if _bs_toggle_button and _bs_toggle_button.get_parent():
		_bs_toggle_button.get_parent().remove_child(_bs_toggle_button)
	if _vp_toggle_button and _vp_toggle_button.get_parent():
		_vp_toggle_button.get_parent().remove_child(_vp_toggle_button)

	if _ce:
		_ce.remove_theme_stylebox_override(&"normal")
		_ce.text_changed.disconnect(_on_text_changed)
		_ce.draw.disconnect(queue_redraw)
		_ce = null

	_stylebox_override = null

	_scrolling_highlight_ratio = 0

	for vp in _bs_scn_vps.values():
		if vp and not vp.is_queued_for_deletion():
			vp.free()
	_bs_scn_vps.clear()

	_bs_coords.clear()
	_bs_scalars.clear()
	_bs_outwards.clear()
	_bs_verticals.clear()
	_bs_strings.clear()
	_bs_extras.clear()


func _ready() -> void:

	set_anchors_preset(Control.PRESET_FULL_RECT, true)


func _validate_property(property: Dictionary) -> void:

	property.usage |= PROPERTY_USAGE_READ_ONLY


func _notification(what: int) -> void:

	match what:
		NOTIFICATION_PREDELETE:
			if _separator:
				_separator.free()
				_separator = null
			if _bs_toggle_button:
				_bs_toggle_button.free()
				_bs_toggle_button = null
			if _vp_toggle_button:
				_vp_toggle_button.free()
				_vp_toggle_button = null


func _input(event: InputEvent) -> void:

	if event is InputEventMouseMotion:
		if event.button_mask & MOUSE_BUTTON_MASK_LEFT:
			_prev_scroll = Vector2(_ce.scroll_horizontal, _ce.scroll_vertical)
			set_process(true)


func _process(delta: float) -> void:

	var scroll := Vector2(_ce.scroll_horizontal, _ce.scroll_vertical)
	var scroll_delta := scroll - _prev_scroll
	_prev_scroll = scroll

	if not scroll_delta.is_zero_approx() and Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		_scrolling_highlight_ratio = 1
	else:
		_scrolling_highlight_ratio = maxf(0, _scrolling_highlight_ratio - delta / 0.5)
		if _scrolling_highlight_ratio <= 0:
			_refresh_processing()

	if _vp_on:
		for i in 4:
			var edvp: SubViewport = EditorInterface.get_editor_viewport_3d(i)
			if not edvp or not edvp.is_inside_tree() or not edvp.get_parent().get_parent().visible:
				continue
			if edvp.render_target_update_mode != SubViewport.UPDATE_ALWAYS:
				edvp.render_target_update_mode = SubViewport.UPDATE_ONCE
		queue_redraw()


func _draw() -> void:

	draw_rect(get_rect(), bg_color)
	if _vp_on:
		_draw_3d_viewports()
	if _bs_on:
		_draw_backsplashes()


func _draw_backsplashes() -> void:
										#--- 👻
	var backsplash_font := _ce.get_theme_default_font()
	var line_height := _ce.get_line_height()
	var code_font := _ce.get_theme_font(&"font")
	var font_size := _ce.get_theme_font_size(&"font_size")
	var color := _ce.get_theme_color(&"font_color")
	color.a = (backsplash_opacity + scrolling_extra_opacity) if (_scrolling_highlight_ratio > 0) else backsplash_opacity
	var space_width := code_font.get_char_size(32, font_size).x
	var first_vis_line_idx := _ce.get_first_visible_line()
	var corner := Vector2(
			_ce.get_total_gutter_width() -_ce.scroll_horizontal,
			-_ce.scroll_vertical * line_height)

	var prev_row: int = 0
	var wrapped_row: int = 0
					# BUG: (not really)! #------- 🪲

	var already_resized_scn_vps: Array[SubViewport]

	for i in _bs_coords.size():

		var coord := _bs_coords[i]
		var pos: Vector2
		pos.x = corner.x + coord.y * space_width
		for j in range(prev_row, coord.x):
			if _ce.get_visible_line_count_in_range(j, j) > 0:
				wrapped_row += 1 + _ce.get_line_wrap_count(j)
		prev_row = coord.x

		if _ce.get_visible_line_count_in_range(coord.x, coord.x) == 0:
			continue

		pos.y = corner.y + (wrapped_row + 1) * line_height
		var scalar := _bs_scalars[i]
		var outward := _bs_outwards[i]
		var vertical := _bs_verticals[i]
		var str := _bs_strings[i]
		var extra = _bs_extras[i]
		var height := scalar * line_height

		var tex: Texture2D
		if extra is Texture2D: #----> uid://pae66ec8j7el
			tex = extra
		elif extra is Array:
			var scn := extra[0] as PackedScene
											#----------- uid://dmlikm6scy06c 2:1 (5,1,5)
			if scn:
				var vp: SubViewport = _bs_scn_vps.get(scn)
				if vp:
					tex = vp.get_texture()
					if vp not in already_resized_scn_vps:
						already_resized_scn_vps.append(vp)
						if extra.size() > 1:
							vp.size = Vector2i(extra[1] * height, height)
							var cam := vp.get_camera_3d()
							if extra.size() > 2:
								var cam_tf: Transform3D = extra[2]
								if extra.size() > 3:
									cam.fov = extra[3]
									if extra.size() > 4:
										var scroll_offset := (pos.y + height / 2 - size.y / 2) / height
										cam_tf.origin.y += scroll_offset * extra[4]
										if extra.size() > 5:
											cam_tf = Transform3D(Basis(cam_tf.basis.y, scroll_offset * extra[5]), Vector3.ZERO) * cam_tf
								cam.transform = cam_tf

		if tex:

			var tex_size: Vector2 = tex.get_size()
			var s := height / tex_size.y
			if outward:
				pos.x += space_width * (str.length() + scalar + 5)
				pos.y -= height / 2 + line_height / 2

			if pos.y > size.y or pos.y + height < 0:
				continue

			draw_set_transform(pos, 0, Vector2(s, s))
			draw_texture(tex, Vector2.ZERO, color)

		else:

			if outward:
				pos.x += space_width * (str.length() + scalar + 5)
				if vertical:
					pos.x += font_size * scalar
					pos.y -= height / 2 + line_height / 2
				else:
					pos.y += scalar * font_size / 2
			else:
				if vertical:
					pos.x += font_size * scalar
				else:
					pos.y += height

			if vertical:
				if pos.y > size.y:
					continue
				var total_height := height * (str.length() + 5)
				if pos.y < -total_height:
					continue
			else:
				if pos.y < -line_height or pos.y > size.y + height:
					continue

			draw_set_transform_matrix(Transform2D.IDENTITY)
			draw_string(
				backsplash_font,
				pos,
				str,
				HorizontalAlignment.HORIZONTAL_ALIGNMENT_LEFT,
				-1,
				height,
				color,
				3,
				TextServer.DIRECTION_AUTO,
				TextServer.ORIENTATION_VERTICAL if vertical else TextServer.ORIENTATION_HORIZONTAL)


func _draw_3d_viewports() -> void:

	var script_window := get_window()
	var main_window := get_tree().root as Window
	var window_delta := Vector2(
			script_window.position.x - main_window.position.x,
			script_window.position.y - main_window.position.y)
	var is_separate_window := script_window != main_window
	var color := Color(1, 1, 1, viewport_passthrough_opacity)

	for i in 4:

		var edvp: SubViewport = EditorInterface.get_editor_viewport_3d(i)
		if not edvp or not edvp.is_inside_tree() or not edvp.get_parent().get_parent().visible:
			continue

		var edvp_tex := edvp.get_texture()
		var dst_rect: Rect2
		var src_rect: Rect2
		src_rect.position = position + get_global_rect().position - edvp.get_parent().get_global_rect().position
		if is_separate_window:
			src_rect.position += window_delta
		if src_rect.position.x < 0:
			dst_rect.position.x -= src_rect.position.x
			src_rect.position.x = 0
		if src_rect.position.y < 0:
			dst_rect.position.y -= src_rect.position.y
			src_rect.position.y = 0
		src_rect.size = size.min(edvp_tex.get_size() - src_rect.position)
		dst_rect.size = src_rect.size
		src_rect.position.x = roundf(src_rect.position.x)
		src_rect.position.y = roundf(src_rect.position.y)
		draw_texture_rect_region(edvp_tex, dst_rect, src_rect, color)


func _refresh_processing() -> void:

	set_process(_vp_toggle_button.button_pressed or _scrolling_highlight_ratio > 0)


func _analyze() -> void:
		#--> 😬CRINGE

	_bs_coords.clear()
	_bs_scalars.clear()
	_bs_outwards.clear()
	_bs_verticals.clear()
	_bs_strings.clear()
	_bs_extras.clear()

	var needed_scns := []

	var tab_size := _ce.get_tab_size()
	for line_idx in _ce.get_line_count():
		var line := _ce.get_line(line_idx).strip_edges(false, true)
		var comment_start := line.rfind("#-")
		if comment_start == -1:
			continue
		var col: int = 0
		var quote_count: int = 0
		var was_escaped: bool
		for i in comment_start:
			var escaped: bool
			var ch := line[i]
			match ch:
				"\\":
					escaped = true
				"'", "\"":
					if not was_escaped:
						quote_count += 1
			match ch:
				"\t": col += tab_size
				_: col += 1
			was_escaped = escaped
		if quote_count % 2 == 1:
			continue
		var tokens := line.substr(comment_start + 1).split(" ", true, 1)
		if tokens.size() < 2:
			continue
								#------- ✏️
								#-- Tokens
		var dashes := tokens[0]
		var dash_count: int = 0
		var outward: bool
		var vertical: bool
		for i in dashes.length():
			match dashes[i]:
				"-": dash_count += 1
				">": outward = true
				"|": vertical = true
				_:
					dash_count = -1
					break
		if dash_count == -1:
			continue
														#-->|  💧💧💧
													#----| 淋雨
		_bs_coords.append(Vector2i(line_idx, col))
		_bs_scalars.append(dash_count + 1)
		_bs_outwards.append(outward)
		_bs_verticals.append(vertical)
		var str := tokens[1]
		var extra: Variant = null



		if str.begins_with("res://") or str.begins_with("uid://"):

			var more_tokens := str.split(" ", false)
			var path := more_tokens[0]
			var valid_path: bool
			if path.begins_with("uid://"):
				valid_path = ResourceUID.has_id(ResourceUID.text_to_id(path))
			else:
				valid_path = true
			if valid_path and ResourceLoader.exists(path):
				var res := load(path)
				if res is Texture2D:
					extra = res
	#-------------------- uid://bveuwa0kpauds 1:8 (0,0.15,1.2) (0,0,0) 35 -1 0 c
				elif res is PackedScene:
					var just_added_scn: bool
					if res not in needed_scns:
						just_added_scn = true
						needed_scns.append(res)
					extra = [res]
					var aspect: float = 1.0
					if more_tokens.size() > 1:
						var aspect_str := more_tokens[1]
						var aspect_tokens := aspect_str.split(":", false, 1)
						if aspect_tokens.size() == 2 and aspect_tokens[0].is_valid_int() and aspect_tokens[1].is_valid_int():
							aspect = float(str_to_var(aspect_tokens[0])) / str_to_var(aspect_tokens[1])
					extra.append(aspect)
					var cam_anchor: Transform3D
					if more_tokens.size() > 2:
						var cam_pos_str := more_tokens[2]
						var cam_pos_tokens := cam_pos_str.trim_prefix("(").trim_suffix(")").split(",", true)
						if cam_pos_tokens.size() == 3 and\
								cam_pos_tokens[0].is_valid_float() and\
								cam_pos_tokens[1].is_valid_float() and\
								cam_pos_tokens[2].is_valid_float():
							cam_anchor.origin = Vector3(str_to_var(cam_pos_tokens[0]), str_to_var(cam_pos_tokens[1]), str_to_var(cam_pos_tokens[2]))
					if more_tokens.size() > 3:
						var cam_rot_str := more_tokens[3]
						var cam_rot_tokens := cam_rot_str.trim_prefix("(").trim_suffix(")").split(",", true)
						if cam_rot_tokens.size() == 3 and\
								cam_rot_tokens[0].is_valid_float() and\
								cam_rot_tokens[1].is_valid_float() and\
								cam_rot_tokens[2].is_valid_float():
							cam_anchor.basis = Basis.from_euler(Vector3(
									deg_to_rad(str_to_var(cam_rot_tokens[0])),
									deg_to_rad(str_to_var(cam_rot_tokens[1])),
									deg_to_rad(str_to_var(cam_rot_tokens[2]))))
					extra.append(cam_anchor)
					var cam_fov: float = 60.0
					if more_tokens.size() > 4:
						if more_tokens[4].is_valid_float():
							cam_fov = clampf(str_to_var(more_tokens[4]), 1, 179)
					extra.append(cam_fov)
					var cam_slide_speed: float = 0.0
					if more_tokens.size() > 5:
						if more_tokens[5].is_valid_float():
							cam_slide_speed = str_to_var(more_tokens[5])
					extra.append(cam_slide_speed)
					var cam_orbit_speed: float = 0.0
					if more_tokens.size() > 6:
						if more_tokens[6].is_valid_float():
							cam_orbit_speed = str_to_var(more_tokens[6])
					extra.append(cam_orbit_speed)
					var last_token := more_tokens[7] if more_tokens.size() > 7 else ""
					if just_added_scn:
						var vp: SubViewport = _bs_scn_vps.get(res)
						var cam: Camera3D
						if not vp:
							vp = SubViewport.new()
							vp.own_world_3d = true
							vp.render_target_clear_mode = SubViewport.CLEAR_MODE_ALWAYS
							vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
							var scn_root: Node = res.instantiate(PackedScene.GEN_EDIT_STATE_DISABLED)
							if scn_root:
								vp.add_child(scn_root)
								add_child(vp)
							_bs_scn_vps[res as PackedScene] = vp
							cam = Camera3D.new()
							cam.near = 0.05
							cam.far = 1000
							vp.add_child(cam)
							cam.make_current()
						vp.transparent_bg = last_token.contains("c")
						vp.msaa_3d = ProjectSettings.get_setting_with_override("rendering/anti_aliasing/quality/msaa_3d")
						if last_token.contains("u"):
							vp.debug_draw = Viewport.DEBUG_DRAW_UNSHADED
			_bs_strings.append("")
		else:
			_bs_strings.append(str)

		_bs_extras.append(extra)

	for scn in _bs_scn_vps.keys():
		if scn not in needed_scns:
			var vp: SubViewport = _bs_scn_vps.get(scn)
			if vp and not vp.is_queued_for_deletion():
				vp.free()
			_bs_scn_vps.erase(scn)


func _on_text_changed() -> void:

	_analyze()


func _on_bs_toggle_button_toggled(on: bool) -> void:

	_bs_on = on
	_refresh_processing()
	queue_redraw()


func _on_vp_toggle_button_toggled(on: bool) -> void:

	_vp_on = on
	_refresh_processing()
	queue_redraw()
