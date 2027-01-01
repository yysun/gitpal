# A small viewport lifted off the History surface, in the same local coordinates.
extends SubViewport

signal chosen(value)

const Tokens = preload("res://design_tokens.gd")
const ThemeEngine = preload("res://theme_engine.gd")
const PAD := 10
var plane := MeshInstance3D.new()
var list := Tree.new()
var card := PanelContainer.new()
var palette: Dictionary
var accent: Color
var which: int
var count_width := 0
var pointer_inside := false

# A projected viewport gets no window-level mouse entry or exit events.
func track_pointer(inside: bool):
	if inside != pointer_inside:
		pointer_inside = inside
		if inside:
			notify_mouse_entered()
		else:
			notify_mouse_exited()

func step(down: bool):
	var row := list.get_selected()
	if row:
		var neighbor := row.get_next() if down else row.get_prev()
		if neighbor:
			neighbor.select(0)
			list.ensure_cursor_is_visible()

func setup(kind: int, active: Dictionary):
	palette = active
	which = kind
	accent = palette.BRANCH_ACCENT if which == 0 else palette.WORKTREE_ACCENT
	render_target_update_mode = UPDATE_ALWAYS
	transparent_bg = true
	disable_3d = true
	size_2d_override_stretch = true
	# Keep tooltip text at menu scale despite the double-resolution viewport.
	gui_embed_subwindows = true
	list.theme = Theme.new()
	list.theme.set_font_size("font_size","TooltipLabel",Tokens.FONT_UI)
	var face := StyleBoxFlat.new()
	face.bg_color = palette.MENU_BACKGROUND
	face.set_corner_radius_all(Tokens.MENU_RADIUS)
	face.set_border_width_all(1)
	face.border_color = palette.MENU_BORDER
	face.set_content_margin_all(7)
	face.shadow_color = palette.MENU_SHADOW
	face.shadow_size = Tokens.MENU_SHADOW_SIZE
	face.shadow_offset = Tokens.MENU_SHADOW_OFFSET
	card.add_theme_stylebox_override("panel",face)
	card.position = Vector2(PAD,PAD)
	add_child(card)
	var stack := VBoxContainer.new()
	card.add_child(stack)
	var heading := Label.new()
	heading.text = "  LOCAL BRANCHES" if which == 0 else "  WORKTREES"
	heading.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	heading.custom_minimum_size.y = 24
	heading.add_theme_font_size_override("font_size",Tokens.FONT_CAPTION)
	heading.add_theme_color_override("font_color",palette.DESCRIPTION_FOREGROUND)
	stack.add_child(heading)
	list.columns = 4
	list.hide_root = true
	list.hide_folding = true
	list.select_mode = Tree.SELECT_ROW
	list.allow_reselect = true
	list.scroll_horizontal_enabled = false
	list.add_theme_font_size_override("font_size",Tokens.FONT_BODY)
	list.add_theme_constant_override("draw_guides",0)
	list.add_theme_constant_override("v_separation",5)
	list.add_theme_constant_override("h_separation",5)
	list.add_theme_constant_override("inner_item_margin_left",4)
	list.add_theme_constant_override("inner_item_margin_right",4)
	list.add_theme_color_override("font_color",palette.MENU_FOREGROUND)
	list.add_theme_color_override("font_selected_color",palette.MENU_FOREGROUND)
	# Tree has independent hovered text roles, including on the selected row.
	if not is_same(palette,ThemeEngine.original()):
		for key in ["font_hovered_color","font_hovered_selected_color","font_hovered_dimmed_color"]:
			list.add_theme_color_override(key,palette.MENU_FOREGROUND)
		var tooltip := StyleBoxFlat.new()
		tooltip.bg_color = palette.MENU_BACKGROUND
		tooltip.border_color = palette.MENU_BORDER
		tooltip.set_border_width_all(1)
		tooltip.set_corner_radius_all(Tokens.CONTROL_RADIUS)
		tooltip.set_content_margin_all(6)
		list.theme.set_stylebox("panel","TooltipPanel",tooltip)
		list.theme.set_color("font_color","TooltipLabel",palette.MENU_FOREGROUND)
	for key in ["panel","focus","cursor","cursor_unfocused"]:
		list.add_theme_stylebox_override(key,StyleBoxEmpty.new())
	for key in ["selected","selected_focus","hovered","hovered_selected","hovered_selected_focus"]:
		var row := StyleBoxFlat.new()
		row.set_corner_radius_all(Tokens.CONTROL_RADIUS)
		row.bg_color = palette.PICKER_HOVER_BACKGROUND if key == "hovered" else Color(accent,palette.PICKER_SELECTION_OPACITY)
		if key.ends_with("_focus"):
			row.set_border_width_all(1)
			row.border_color = palette.MENU_BORDER.lerp(accent,Tokens.PICKER_BORDER_TINT)
		list.add_theme_stylebox_override(key,row)
	for col in [0,3]:
		list.set_column_expand(col,false)
	list.set_column_custom_minimum_width(0,24)
	list.set_column_clip_content(1,true)
	list.set_column_clip_content(2,true)
	list.size_flags_vertical = Control.SIZE_EXPAND_FILL
	stack.add_child(list)
	list.create_item()
	list.item_mouse_selected.connect(func(_pos,button):
		if button == MOUSE_BUTTON_LEFT:
			choose())
	list.item_activated.connect(choose)

func add_row(title: String, detail: String, counts: String, value, active: bool, hint: String):
	var row := list.create_item()
	row.set_custom_minimum_height(26)
	row.set_metadata(0,value)
	row.set_text(1,title)
	var linked := which == 0 and not detail.is_empty()
	row.set_text(2,"↗" if linked else detail)
	if linked and counts.is_empty():
		row.set_expand_right(2,true)
	if not counts.is_empty():
		var text := counts.strip_edges()
		var width := list.get_theme_font("font").get_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,-1,Tokens.FONT_UI).x
		count_width = maxi(count_width,ceili(width)+20)
		row.set_text(3,text)
	for col in 4:
		row.set_tooltip_text(col,"Open existing worktree\n"+detail if linked and col == 2 else hint)
	for col in [2,3]:
		row.set_text_alignment(col,HORIZONTAL_ALIGNMENT_RIGHT)
		row.set_custom_font_size(col,Tokens.FONT_UI)
		row.set_custom_color(col,palette.DESCRIPTION_FOREGROUND if col == 2 else palette.PICKER_COUNTS_FOREGROUND)
	if active:
		row.set_text(0,"✓")
		row.set_custom_color(0,accent)
		row.set_custom_color(1,accent)
		row.select(0)

func show_on(orbit):
	list.set_column_custom_minimum_width(3,count_width)
	var panel = orbit.panels[1]
	var rect: Rect2 = panel.picker_rect(which)
	var width := minf(440,panel.size.x-28)
	# Include the header and the Tree's vertical spacing above and below each row.
	var height := clampf(52+list.get_root().get_child_count()*36,88,maxf(88,minf(320,panel.size.y-104)))
	card.size = Vector2(width,height)
	var dim := card.size + Vector2.ONE*PAD*2
	size_2d_override = Vector2i(dim)
	size = size_2d_override*2
	var center := Vector2(rect.position.x+width/2 if which == 0 else rect.end.x-width/2,rect.end.y+5+height/2)
	plane.mesh = QuadMesh.new()
	plane.mesh.size = dim
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.render_priority = 2
	material.albedo_texture = get_texture()
	plane.material_override = material
	orbit.surfaces[1].add_child(plane)
	plane.position = Vector3(center.x-panel.size.x/2,panel.size.y/2-center.y,10)
	list.grab_focus()
	list.ensure_cursor_is_visible.call_deferred()

func choose():
	var row := list.get_selected()
	if row:
		chosen.emit(row.get_metadata(0))

func _exit_tree():
	if is_instance_valid(plane):
		plane.queue_free()
