# Camera-relative settings surface. Render controls at double resolution and
# use the same projection for clicks, drags, wheel events and popup dismissal.
extends SubViewport

const Tokens = preload("res://design_tokens.gd")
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
	heading.add_theme_font_size_override("font_size",Tokens.FONT_TITLE)
	header.add_child(heading)
	detail.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	detail.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	detail.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	header.add_child(detail)
	close.flat = true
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

func face(color: Color, radius: int, padding: int) -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_content_margin_all(padding)
	return style

func label(parent, text: String, pixels: int, color: Color) -> Label:
	var caption := Label.new()
	caption.text = text
	caption.add_theme_font_size_override("font_size",pixels)
	caption.add_theme_color_override("font_color",color)
	parent.add_child(caption)
	return caption

func group(text: String):
	var caption = label(body,text,Tokens.FONT_CAPTION,palette.DESCRIPTION_FOREGROUND)
	caption.custom_minimum_size.y = 22
	caption.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM

func style_button(b: Button, active := false, sidebar := false):
	b.flat = false
	b.focus_mode = Control.FOCUS_ALL
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.clip_text = true
	var normal: Color = palette.LIST_ACTIVE_SELECTION_BACKGROUND if active else palette.INPUT_BACKGROUND
	if sidebar and not active:
		normal = Color.TRANSPARENT
	for state in ["normal","hover","pressed","hover_pressed"]:
		var fill: Color = normal if state == "normal" else palette.LIST_HOVER_BACKGROUND
		var style := face(fill,Tokens.CONTROL_RADIUS,6)
		style.content_margin_left = 12
		b.add_theme_stylebox_override(state,style)
		b.add_theme_color_override("font_color" if state == "normal" else "font_"+state+"_color",palette.FOREGROUND)
	b.add_theme_color_override("font_focus_color",palette.FOREGROUND)
	var focus := face(Color.TRANSPARENT,Tokens.CONTROL_RADIUS,0)
	focus.set_border_width_all(1)
	focus.border_color = palette.FOCUS_BORDER
	b.add_theme_stylebox_override("focus",focus)

func tab(text: String, action: Callable, active: bool):
	var b := Button.new()
	b.text = text
	b.pressed.connect(action)
	nav.add_child(b)
	style_button(b,active,true)
	if active:
		var edge := ColorRect.new()
		edge.color = palette.TEXT_LINK_FOREGROUND
		edge.mouse_filter = Control.MOUSE_FILTER_IGNORE
		b.add_child(edge)
		edge.set_anchors_preset(Control.PRESET_LEFT_WIDE)
		edge.offset_right = 3
		edge.offset_top = 5
		edge.offset_bottom = -5
	return b

func open(w, page: String):
	palette = w.palette
	card.theme = w.theme
	var frame := face(palette.PANEL_BACKGROUND,Tokens.PANEL_RADIUS,1)
	frame.set_border_width_all(1)
	frame.border_color = palette.PANEL_BORDER
	frame.shadow_color = palette.MENU_SHADOW
	frame.shadow_size = Tokens.MENU_SHADOW_SIZE
	frame.shadow_offset = Tokens.MENU_SHADOW_OFFSET
	card.add_theme_stylebox_override("panel",frame)
	var side := face(palette.PANEL_SECTION_HEADER_BACKGROUND,Tokens.PANEL_RADIUS-1,10)
	side.corner_radius_top_right = 0
	side.corner_radius_bottom_right = 0
	side.border_width_right = 1
	side.border_color = palette.PANEL_SECTION_HEADER_BORDER
	rail.add_theme_stylebox_override("panel",side)
	for child in nav.get_children():
		nav.remove_child(child)
		child.queue_free()
	label(nav," Settings",Tokens.FONT_TITLE,palette.FOREGROUND)
	tab("Workspace",w.menu,page == "Workspace")
	label(nav,"  APPEARANCE",Tokens.FONT_CAPTION,palette.DESCRIPTION_FOREGROUND)
	tab("Theme",w.theme_menu,page == "Theme")
	tab("Background",w.background_menu,page == "Background")
	tab("File viewer font",w.viewer_font,page == "File viewer font")
	var motion = tab("Reduced motion",w.toggle_motion,false)
	motion_state = label(motion,"On" if orbit.reduced else "Off",Tokens.FONT_CAPTION,palette.TEXT_LINK_FOREGROUND)
	motion_state.custom_minimum_size.x = 26
	motion_state.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	motion_state.set_anchors_and_offsets_preset(Control.PRESET_CENTER_RIGHT)
	motion_state.position.x -= 8
	heading.text = page
	heading.add_theme_color_override("font_color",palette.FOREGROUND)
	detail.text = w.themes.current if page == "Theme" else w.snapshot.get("label","") if page == "Workspace" else ""
	detail.add_theme_color_override("font_color",palette.DESCRIPTION_FOREGROUND)
	close.add_theme_color_override("font_color",palette.FOREGROUND)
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
