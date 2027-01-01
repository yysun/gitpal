# Camera-relative settings surface. Render controls at double resolution and
# use the same projection for clicks, drags, wheel events and popup dismissal.
extends SubViewport

const Tokens = preload("res://design_tokens.gd")
const ThemeEngine = preload("res://theme_engine.gd")
const PAD := 14
const DEPTH := 300.0
var plane := MeshInstance3D.new()
var card := PanelContainer.new()
var body := VBoxContainer.new()
var nav := VBoxContainer.new()
var scroll := ScrollContainer.new()
var heading := Label.new()
var detail := Label.new()
var close := Button.new()
var motion_state: Label
var rail := PanelContainer.new()
var margins := MarginContainer.new()
var orbit
var palette: Dictionary
var unit := 1.0
var inside := false

func setup(camera_rig):
	orbit = camera_rig
	transparent_bg = true
	disable_3d = true
	gui_embed_subwindows = true
	size_2d_override_stretch = true
	render_target_update_mode = UPDATE_DISABLED
	plane.mesh = QuadMesh.new()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.no_depth_test = true
	material.render_priority = 4
	material.albedo_texture = get_texture()
	plane.material_override = material
	orbit.camera.add_child(plane)
	plane.position.z = -DEPTH
	plane.rotation.y = -0.105
	plane.hide()
	card.hide()
	card.position = Vector2(PAD,PAD)
	add_child(card)
	card.visibility_changed.connect(func():
		plane.visible = card.visible
		render_target_update_mode = UPDATE_ALWAYS if card.visible else UPDATE_DISABLED
		if not card.visible:
			gui_release_focus()
			track(false))
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation",0)
	card.add_child(row)
	row.add_child(rail)
	rail.add_child(nav)
	margins.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(margins)
	var content := VBoxContainer.new()
	content.add_theme_constant_override("separation",8)
	margins.add_child(content)
	var header := HBoxContainer.new()
	content.add_child(header)
	heading.theme_type_variation = &"PopupTitle"
	header.add_child(heading)
	detail.theme_type_variation = &"PopupDetail"
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(detail)
	close.theme_type_variation = &"QuietButton"
	close.text = "×"
	close.tooltip_text = "Close settings (Esc)"
	close.custom_minimum_size.x = 32
	close.add_theme_font_size_override("font_size",Tokens.FONT_TITLE)
	close.pressed.connect(card.hide)
	header.add_child(close)
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.follow_focus = true
	content.add_child(scroll)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation",5)
	scroll.add_child(body)
	set_process_priority(5)

func label(parent, text: String, variation: StringName) -> Label:
	var caption := Label.new()
	caption.text = text
	caption.theme_type_variation = variation
	parent.add_child(caption)
	return caption

func group(text: String):
	var caption := label(body,text,&"PopupSection")
	caption.custom_minimum_size.y = 24
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

# The current setting, at the right edge of its row.
func value(b: Button, text: String) -> Label:
	var caption := label(b,text,&"PopupSection")
	caption.add_theme_color_override("font_color",palette.TEXT_LINK_FOREGROUND)
	caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	caption.offset_right = -Tokens.CONTROL_PADDING_X
	return caption

func tab(text: String, action: Callable, active: bool) -> Button:
	var b := Button.new()
	b.text = text
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.theme_type_variation = &"ActiveButton" if active else &"QuietButton"
	b.pressed.connect(action)
	nav.add_child(b)
	return b

func open(w, page: String):
	palette = w.palette
	card.theme = ThemeEngine.popup_theme(palette)
	# The sidebar reaches the edge, so the card itself has no padding.
	card.add_theme_stylebox_override("panel",ThemeEngine.popup_surface(palette,Tokens.HUD_RADIUS,1))
	var side := ThemeEngine.box(palette.PANEL_SECTION_HEADER_BACKGROUND,Color.TRANSPARENT,10,14)
	side.corner_radius_top_left = Tokens.HUD_RADIUS-1
	side.corner_radius_bottom_left = Tokens.HUD_RADIUS-1
	side.corner_radius_top_right = 0
	side.corner_radius_bottom_right = 0
	side.border_width_right = 1
	side.border_color = palette.PANEL_SECTION_HEADER_BORDER
	rail.add_theme_stylebox_override("panel",side)
	for child in nav.get_children():
		nav.remove_child(child)
		child.queue_free()
	label(nav,"  Settings",&"PopupTitle")
	tab("Workspace",w.menu,page == "Workspace")
	label(nav,"   APPEARANCE",&"PopupSection")
	tab("Theme",w.theme_menu,page == "Theme")
	tab("Background",w.background_menu,page == "Background")
	tab("File viewer font",w.viewer_font,page == "File viewer font")
	var motion = tab("Reduced motion",w.toggle_motion,false)
	motion_state = value(motion,"On" if orbit.reduced else "Off")
	heading.text = page
	detail.text = w.themes.current if page == "Theme" else w.snapshot.get("label","") if page == "Workspace" else ""
	scroll.scroll_vertical = 0
	fit(w.size)
	card.show()

func fit(window: Vector2):
	var compact := window.y < 515 or window.x < 720
	rail.custom_minimum_size.x = 176 if compact else 202
	nav.add_theme_constant_override("separation",3 if compact else 10)
	for edge in ["left","right","top","bottom"]:
		margins.add_theme_constant_override("margin_"+edge,9 if compact else 18)
	card.size = Vector2(minf(740,window.x-58),minf(538,window.y-102)).floor()
	size_2d_override = Vector2i(card.size)+Vector2i.ONE*PAD*2
	size = size_2d_override*2
	project()

func _process(_delta):
	if card.visible:
		project()

func project():
	unit = DEPTH/(orbit.RADIUS*orbit.pose.y)
	var dim := Vector2(size_2d_override)*unit
	if plane.mesh.size != dim:
		plane.mesh.size = dim

func pixel(point: Vector2) -> Vector2:
	return orbit.project_pixel(plane.global_transform,plane.mesh.size,point)/unit

func track(value: bool):
	if value == inside:
		return
	inside = value
	if inside:
		notify_mouse_entered()
	else:
		notify_mouse_exited()

func route(event):
	if event is InputEventMouse or event is InputEventGesture:
		var point := pixel(event.position)
		track(card.get_rect().has_point(point))
		if not inside and event is InputEventMouseButton and event.pressed:
			card.hide()
			return
		var copy = event.duplicate()
		copy.position = point
		if copy is InputEventMouse:
			copy.global_position = point
		push_input(copy,true)
	elif event is InputEventKey:
		push_input(event.duplicate(),true)
