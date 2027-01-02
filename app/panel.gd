# Panel coordinates are independent of camera motion. Keep the native editor
# mounted across camera changes to retain text selection and reading position.
extends Control

const Tokens = preload("res://design_tokens.gd")
const ThemeEngine = preload("res://theme_engine.gd")
const CODE = preload("res://code.tres")
const ROW = 24
const TOP = 92
var index: int
var faced_camera := false
var returns := false # Changes fills the window, so it offers a way back to History
var data
var rows := []
var folders := {}
var expanded := ["src"]
var offset := 0.0
var wanted := 0.0
var hover := -1
var over := -1 # the History dropdown under the pointer
var editor := CodeEdit.new()
const BASE_TEXT_SIZE := Tokens.EDITOR_FONT_SIZE
var text_size := BASE_TEXT_SIZE
var viewer_family := ""
var preview_sizes := {}
var heading_size := RegEx.create_from_string("\\[font_size=(\\d+)\\]")
var preview: RichTextLabel
var picture: TextureRect
var rendered = null
var illustrations := []
var raw := false
var folded := {} # the worktrees whose files Changes hides
var document := ""
var form # Commit, which shares the last panel with Changes
var palette: Dictionary
var colors: CodeHighlighter

# Static inline colors let a selected Markdown passage survive a palette change.
class MarkdownTone extends RichTextEffect:
	var bbcode = "tone"
	var palette: Dictionary
	func _process_custom_fx(fx: CharFXTransform) -> bool:
		# Godot evaluates the inner link before its enclosing quote.
		if fx.env.role == "link":
			fx.color = palette.TEXT_LINK_FOREGROUND
		elif fx.color != palette.TEXT_LINK_FOREGROUND:
			fx.color = palette.DESCRIPTION_FOREGROUND
		return true

var tone := MarkdownTone.new()
var font := ThemeDB.fallback_font
var strong: SystemFont = preload("res://font.tres").duplicate()

func _ready():
	strong.font_weight = 700
	set_process(false)
	clip_contents = true
	if index == 1:
		add_child(editor)
		editor.position = Vector2(12,TOP)
		editor.editable = false
		editor.context_menu_enabled = false
		editor.add_theme_constant_override("line_spacing",6)
		editor.add_theme_font_override("font",CODE)
		editor.add_theme_font_size_override("font_size",roundi(text_size))
		editor.indent_wrapped_lines = true
		preview = RichTextLabel.new()
		add_child(preview)
		preview.position = editor.position
		preview.bbcode_enabled = true
		preview.selection_enabled = true
		for key in ["normal_font_size","bold_font_size","italics_font_size","bold_italics_font_size","mono_font_size"]:
			preview_sizes[key] = preview.get_theme_font_size(key)
		preview.install_effect(tone)
		preview.deselect_on_focus_loss_enabled = false
		preview.add_theme_font_override("mono_font",CODE)
		preview.add_theme_constant_override("line_separation",4)
		picture = TextureRect.new()
		add_child(picture)
		picture.position = editor.position
		picture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		picture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	else:
		editor.free()
	if form:
		add_child(form)
		form.position = Vector2(12,TOP+6)
	apply_palette(palette)
	refresh()
	resize(size)

# The row to keep in view: the selected commit, or the open file in the list it came from.
func marked() -> int:
	return rows.find(data.revision) if index == 1 else rows.find(data.place(data.file,data.content.root)) if index == 2 and data.follows() else -1

func sees(row: int) -> bool:
	return row >= 0 and row*ROW >= offset and TOP+(row+1)*ROW-offset <= size.y-12

# A faced graph that gets shorter keeps its selected commit in view if it was.
# Changes does so at any place, because opening a file from it can make it shorter.
# Text wraps for the width that the panel is on its way to, because wrapping a large file
# again in every frame would make the move stutter.
func resize(dim: Vector2, faced := false, goal := dim.x):
	var hidden := 0.0
	if (faced or index == 2) and sees(marked()):
		hidden = maxf(0,TOP+(marked()+1)*ROW-offset-dim.y+12)
	size = dim
	if index == 1:
		editor.size = Vector2(goal-24,size.y-TOP-12)
		picture.size = editor.size
		if preview.size.x != editor.size.x:
			preview.size.x = editor.size.x
			fit_images()
		preview.size.y = editor.size.y
	elif form:
		form.size = size - Vector2(24,TOP+18)
	scroll(hidden)

# A side position has no room for authors and hashes.
func wide() -> bool:
	return size.x > 600

func decode_picture(item) -> Texture2D:
	var image := Image.new()
	var bytes := Marshalls.base64_to_raw(item.data)
	var error := FAILED
	match item.type:
		"png": error = image.load_png_from_buffer(bytes)
		"jpg": error = image.load_jpg_from_buffer(bytes)
		"webp": error = image.load_webp_from_buffer(bytes)
	return ImageTexture.create_from_image(image) if error == OK else null

func fit_images():
	for i in illustrations.size():
		var texture: Texture2D = illustrations[i]
		if not texture:
			continue
		var width := mini(texture.get_width(),maxi(1,int(preview.size.x)-48))
		preview.update_image(i,RichTextLabel.UPDATE_SIZE,texture,width,0)

func set_viewer_font(family: String, pixels: float):
	viewer_family = family
	var face: SystemFont = CODE
	if not family.is_empty():
		face = CODE.duplicate()
		face.font_names = PackedStringArray([family])+CODE.font_names
	editor.add_theme_font_override("font",face)
	preview.add_theme_font_override("mono_font",face)
	text_size = clampf(pixels,8,40)
	apply_text_size()

func apply_text_size():
	var pixels := roundi(text_size)
	editor.add_theme_font_size_override("font_size",pixels)
	preview.begin_bulk_theme_override()
	for key in preview_sizes:
		preview.add_theme_font_size_override(key,roundi(preview_sizes[key]*pixels/BASE_TEXT_SIZE))
	preview.end_bulk_theme_override()
	if rendered is Array:
		layout_markdown()

# Headings have explicit pixel sizes. Always scale from the original Markdown markup.
func scaled_markup(part: String) -> String:
	part = part.replace("[color=textLink.foreground]","[tone role=link]")
	part = part.replace("[color=descriptionForeground]","[tone role=quote]").replace("[/color]","[/tone]")
	var pixels := roundi(text_size)
	if pixels == BASE_TEXT_SIZE:
		return part
	var result := ""
	var start := 0
	for tag in heading_size.search_all(part):
		result += part.substr(start,tag.get_start()-start)
		result += "[font_size=%d]" % roundi(tag.get_string(1).to_int()*pixels/BASE_TEXT_SIZE)
		start = tag.get_end()
	return result+part.substr(start)

func render_document():
	rendered = data.markup
	picture.texture = null
	illustrations.clear()
	if rendered is Array:
		# Keep one slot per image, including failed decodes, across zoom changes.
		for part in rendered:
			if not part is String:
				illustrations.append(decode_picture(part))
		layout_markdown()
	else:
		preview.clear()
		if rendered is Dictionary and rendered.has("data"):
			picture.texture = decode_picture(rendered)

func layout_markdown():
	preview.clear()
	var image := 0
	for part in rendered:
		if part is String:
			preview.append_text(scaled_markup(part))
		else:
			var texture: Texture2D = illustrations[image]
			if texture:
				preview.add_image(texture,0,0,Color.WHITE,INLINE_ALIGNMENT_CENTER,Rect2(),image)
			else:
				preview.add_text(part.alt)
			image += 1
	# The effect has no animation. Avoid continuous idle redraws.
	preview.set_process_internal(false)
	fit_images()
	preview.scroll_to_line(0)

func apply_palette(active: Dictionary):
	palette = active
	if index == 1:
		var preview_scroll := preview.get_v_scroll_bar().value
		colors = CodeHighlighter.new()
		# These default to black, which hides them on the dark background.
		colors.number_color = palette.EDITOR_FOREGROUND
		colors.symbol_color = palette.EDITOR_FOREGROUND
		colors.function_color = palette.EDITOR_FOREGROUND
		colors.member_variable_color = palette.EDITOR_FOREGROUND
		colors.add_color_region("@@", "", palette.DIFF_HUNK_FOREGROUND)
		colors.add_color_region("+", "", palette.GIT_DECORATION_ADDED_RESOURCE_FOREGROUND)
		colors.add_color_region("-", "", palette.GIT_DECORATION_DELETED_RESOURCE_FOREGROUND)
		# The diff highlighter takes its unstyled text from font_color.
		if is_same(palette,ThemeEngine.original()):
			editor.remove_theme_color_override("font_color")
		else:
			editor.add_theme_color_override("font_color",palette.EDITOR_FOREGROUND)
		editor.add_theme_color_override("font_readonly_color", palette.EDITOR_FOREGROUND)
		editor.add_theme_color_override("line_number_color", palette.EDITOR_LINE_NUMBER_FOREGROUND)
		editor.add_theme_color_override("background_color",palette.EDITOR_BACKGROUND)
		var background := StyleBoxFlat.new()
		background.bg_color = palette.EDITOR_BACKGROUND
		background.set_content_margin_all(14)
		preview.add_theme_stylebox_override("normal",background)
		tone.palette = palette
		preview.add_theme_color_override("default_color",palette.EDITOR_FOREGROUND)
		if preview_scroll > 0:
			preview.get_content_height()
			preview.get_v_scroll_bar().value = preview_scroll
		preview.queue_redraw()
		style_diff()
	redraw()

func style_diff():
	# Only a diff gives a leading plus or minus a meaning.
	var diff: bool = data.content.get("kind") == "Diff"
	editor.syntax_highlighter = colors if diff else null
	# New text keeps the background of the first line.
	editor.set_line_background_color(0,Color.TRANSPARENT)
	for i in editor.get_line_count() if diff else 0:
		var prefix := editor.get_line(i).left(1)
		if palette.DIFF_LINE_BACKGROUNDS.has(prefix):
			editor.set_line_background_color(i,palette.DIFF_LINE_BACKGROUNDS[prefix])

func refresh():
	rows.clear()
	if index == 0:
		folders.clear()
		for path in data.files():
			var folder = path.get_base_dir()
			if folder != "" and not folders.has(folder):
				folders[folder] = true
				rows.append(folder)
			if folder == "" or expanded.has(folder):
				rows.append(path)
	elif index == 1:
		if document != data.file:
			document = data.file
			raw = false
			# Keep source lines intact, including extensionless scripts.
			var prose := (document.get_extension().to_lower() in ["txt","md","markdown","rst","adoc"]
				or document.get_file().to_upper() in ["LICENSE","README","CHANGELOG","NOTICE","COPYING"])
			editor.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY if prose else TextEdit.LINE_WRAPPING_NONE
			editor.scroll_horizontal = 0
		# Diff rows don't correspond to source line numbers.
		editor.gutters_draw_line_numbers = (data.mode == "File" and editor.wrap_mode == TextEdit.LINE_WRAPPING_NONE
			and data.markup == null and not data.content.get("failed",false))
		if typeof(rendered) != typeof(data.markup) or rendered != data.markup:
			render_document()
		picture.visible = data.mode == "File" and picture.texture != null
		preview.visible = data.mode == "File" and rendered is Array and not raw
		editor.visible = data.mode != "Graph" and not preview.visible and not picture.visible
		get_viewport().render_target_update_mode = SubViewport.UPDATE_ALWAYS if data.mode != "Graph" else SubViewport.UPDATE_ONCE
		# A hidden file follows its changes too, so its place can be kept.
		var lines: String = data.lines
		if rendered is Dictionary and picture.texture == null:
			lines = rendered.get("error","Could not decode this image. It may be damaged.")
		if editor.text != lines:
			editor.text = lines
			style_diff()
			editor.scroll_vertical = 0
			editor.scroll_horizontal = 0
			editor.deselect()
		rows = range(data.first(),data.end_id())
	else:
		rows = data.change_rows(folded)
		get_viewport().render_target_update_mode = SubViewport.UPDATE_ALWAYS if form.visible else SubViewport.UPDATE_ONCE
		form.mark()
	scroll(0)

func limit() -> float:
	return maxf(0,rows.size()*ROW - (size.y-TOP-12))

func scroll(amount: float):
	offset = clampf(offset+amount,0,limit())
	wanted = offset
	set_process(false)
	redraw()

# Scroll only as far as needed to show a row.
func seek(row: int):
	var y := row*ROW
	if row >= 0:
		scroll(minf(0,y-offset)+maxf(0,y+ROW-offset-(size.y-TOP-12)))

# Wheel steps are coarse, so ease to where they lead.
func glide(amount: float):
	wanted = clampf(wanted+amount,0,limit())
	set_process(true)

func _process(delta):
	offset = lerpf(offset,wanted,1-exp(-16*minf(delta,0.034)))
	if absf(offset-wanted) < 0.4:
		scroll(wanted-offset)
	redraw()

func redraw():
	queue_redraw()
	if get_viewport().render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		get_viewport().render_target_update_mode = SubViewport.UPDATE_ONCE

# Whether the controls of the open file or of Commit are at this point.
func native(p: Vector2) -> bool:
	return p.y >= TOP and (index == 1 and data.mode != "Graph" or index == 2 and form.visible)

func row_at(p: Vector2) -> int:
	if native(p) or p.y < TOP or p.y >= size.y-12 or p.x < 0 or p.x >= size.x-14:
		return -1
	var r := floori((p.y-TOP+offset)/ROW)
	return r if r < rows.size() else -1

func box(rect: Rect2, color: Color, radius := Tokens.DROPDOWN_RADIUS, outline := Color.TRANSPARENT):
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(2 if outline.a else 0)
	style.border_color = outline
	draw_style_box(style,rect)

# Side positions are angled toward the viewer, which enlarges them. Smaller text there
# looks the same size as in the middle.
func sized(px: int) -> int:
	return px if wide() else roundi(px*Tokens.SIDE_FONT_SCALE)

func label(x: float,y: float,s: String,c = null,px := Tokens.FONT_BODY,width := -1,face: Font = font,align := HORIZONTAL_ALIGNMENT_LEFT):
	draw_string(face,Vector2(x,y),s,align,width,sized(px),palette.FOREGROUND if c == null else c)

# Crowded graphs squeeze their lanes. Sharing one would join unrelated branches.
func lane_x(lane: int) -> float:
	return 24.0 + lane*minf(14,(98.0 if wide() else 48.0)/maxi(1,data.graph.lanes-1))

# Gold means something is waiting to be committed.
func waiting() -> Color:
	return palette.GIT_DECORATION_MODIFIED_RESOURCE_FOREGROUND if data.working else palette.DESCRIPTION_FOREGROUND

func link(from: Vector2, to: Vector2, lane: int, pending := false):
	if pending:
		draw_dashed_line(from,to,waiting(),2,5,true,true)
	else:
		draw_line(from,to,palette.GRAPH_LANES[lane%palette.GRAPH_LANES.size()],2,true)

func width_of(s: String,px: int,face: Font = font) -> float:
	return face.get_string_size(s,HORIZONTAL_ALIGNMENT_LEFT,-1,sized(px)).x

# Similar names often differ only at the end, so shorten the middle.
func shorten(s: String,px: int,widest: float,face: Font = font) -> String:
	var text := s
	var kept := s.length()
	while kept > 2 and width_of(text,px,face) > widest:
		kept -= 1
		text = s.left(kept/2)+"…"+s.right(kept-kept/2)
	return text

# The size of the repository, or only its commits where the rest does not fit.
func totals(widest: float) -> String:
	var commits := counted(data.commits.size() if data.live else rows.size(),"commit")
	if data.trees.is_empty():
		return commits
	var text := "  ·  ".join([commits,counted(data.branches.size(),"branch","branches"),counted(data.trees.size(),"worktree")])
	return text if width_of(text,Tokens.FONT_BODY) <= widest else commits

func counted(amount: int, one: String, many := "") -> String:
	return "%d %s" % [amount,one if amount == 1 else many if many != "" else one+"s"]

const REMOTE := 2

func picker_rect(which: int) -> Rect2:
	var button_width := 62 if wide() else 46
	var room := size.x-44-button_width
	var branch_width := floorf(room/2)+12
	if which == REMOTE:
		return Rect2(22+branch_width,53,button_width,30)
	if which == 1:
		return Rect2(30+branch_width+button_width,53,room-branch_width,30)
	return Rect2(14,53,branch_width,30)

func picker_at(p: Vector2) -> int:
	if index == 1 and data.mode == "Graph" and not data.trees.is_empty():
		for which in 3:
			if picker_rect(which).has_point(p):
				return which
	return -1

func markdown() -> bool:
	return data.file.get_extension().to_lower() in ["md","markdown"]

func kind_area(kind: String) -> Rect2:
	if size.x < 460:
		match kind:
			"Preview": return Rect2(136,14,60,32)
			"Open in browser": return Rect2(198 if markdown() else 136,14,32,32)
			"Diff": return Rect2(98,14,36,32)
			_: return Rect2(56,14,40,32)
	if kind == "Preview":
		return Rect2(206,14,70,32)
	if kind == "Open in browser":
		return Rect2(278 if markdown() else 206,14,32,32)
	return Rect2(110 if kind in ["Text","Image"] else 158,14,46,32)

func kinds() -> Array:
	var choices := ["Text","Diff"]
	# A diff of a working tree image can show the picture next. Stored versions have no picture.
	var image: bool = (data.live and data.mode == "Diff" and data.content.source == "" and data.content.side != "staged"
		and data.file.get_extension().to_lower() in ["png","jpg","jpeg","webp"])
	if picture.visible or image:
		choices[0] = "Image"
	# Diffs have no rendered body yet. The path identifies the available views.
	if data.markup is Array or data.mode == "Diff" and markdown():
		choices.append("Preview")
	var html: bool = data.file.get_extension().to_lower() in ["html","htm"] and not ("/"+data.file).contains("/.")
	if data.live and (html or markdown()):
		choices.append("Open in browser")
	return choices

func kind_at(p: Vector2) -> String:
	if index == 1 and data.mode != "Graph":
		for kind in kinds():
			if kind_area(kind).has_point(p):
				return kind
	return ""

func draw_kinds():
	var choices := kinds()
	for kind in choices:
		var area := kind_area(kind)
		if kind == "Open in browser":
			var c := area.get_center()
			draw_polyline([c+Vector2(-1,-6),c+Vector2(-7,-6),c+Vector2(-7,7),c+Vector2(6,7),c+Vector2(6,1)],palette.TEXT_LINK_FOREGROUND,1.8,true)
			draw_polyline([c+Vector2(1,-7),c+Vector2(7,-7),c+Vector2(7,-1)],palette.TEXT_LINK_FOREGROUND,1.8,true)
			draw_line(c+Vector2(-2,2),c+Vector2(7,-7),palette.TEXT_LINK_FOREGROUND,1.8,true)
			continue
		var current: bool = kind == ("Preview" if preview.visible else "Diff" if data.mode == "Diff" else choices[0])
		if current:
			box(area.grow_individual(0,-4,0,-4),palette.BUTTON_BACKGROUND,Tokens.CONTROL_RADIUS)
		var enabled: bool = data.has_other() or data.mode == "File" and kind != "Diff"
		var ink: Color = palette.FOREGROUND if current else palette.TEXT_LINK_FOREGROUND if enabled else palette.DISABLED_FOREGROUND
		label(area.position.x,36,kind,ink,Tokens.FONT_BODY,int(area.size.x),font,HORIZONTAL_ALIGNMENT_CENTER)
	var x := kind_area(choices.back()).end.x+12
	if size.x-x > 78:
		var title_text: String = data.content.label if wide() or data.content.source != "" or data.content.side != "" or data.content.root != "" else "Local"
		label(x,36,shorten(title_text,Tokens.FONT_UI,size.x-x-48),palette.DESCRIPTION_FOREGROUND,Tokens.FONT_UI)

# What the panel shows, and what it can show instead.
func title() -> String:
	return names()[0]

func other() -> String:
	return names()[1]

func names() -> Array:
	var pair: Array = [["Files",""],["History","File"],["Changes","Commit"]][index]
	if index == 1 and data.mode != "Graph" or index == 2 and form.visible:
		pair.reverse()
	return pair

func switchable() -> bool:
	return index == 1 and not data.content.is_empty() or index == 2 and data.live and not data.chooser

# The name of the other view, at the right of the header. File has Back in its place.
func switch_area() -> Rect2:
	return Rect2(size.x-128,14,70,32)

func switch_at(p: Vector2) -> bool:
	return switchable() and title() != "File" and switch_area().has_point(p)

# Previous and next sit at the right of the File header, around the position.
func step_area(way: int) -> Rect2:
	var width := 166.0 if wide() else 126.0
	return Rect2(size.x-46 if way > 0 else size.x-width,52,36,TOP-52)

# -1 on previous, 1 on next, 0 elsewhere. Includes the ends, where they do nothing.
func step_at(p: Vector2) -> int:
	if index == 1 and data.mode != "Graph" and data.content.listed:
		for way in [-1,1]:
			if step_area(way).has_point(p):
				return way
	return 0

func draw_steps():
	for way in [-1,1]:
		var area := step_area(way)
		var ink: Color = palette.TEXT_LINK_FOREGROUND if data.beside(way) != "" else palette.DISABLED_FOREGROUND
		label(area.position.x,73,"‹" if way < 0 else "›",ink,Tokens.FONT_TITLE,int(area.size.x),font,HORIZONTAL_ALIGNMENT_CENTER)
	var list: Array = data.listing()
	var spot := list.find(data.file)+1
	if spot:
		var left := step_area(-1).end.x
		label(left,73,("%d of %d" if wide() else "%d/%d") % [spot,list.size()],palette.DESCRIPTION_FOREGROUND,Tokens.FONT_UI,int(step_area(1).position.x-left),font,HORIZONTAL_ALIGNMENT_CENTER)

func draw_picker(which: int, text: String, color: Color, counts := ""):
	var rect := picker_rect(which)
	var x := rect.position.x
	var field := StyleBoxFlat.new()
	field.shadow_color = palette.DROPDOWN_SHADOW
	field.shadow_size = Tokens.DROPDOWN_SHADOW_SIZE
	field.shadow_offset = Tokens.DROPDOWN_SHADOW_OFFSET
	field.bg_color = palette.PICKER_HOVER_BACKGROUND if over == which else palette.DROPDOWN_BACKGROUND
	field.set_corner_radius_all(Tokens.DROPDOWN_RADIUS)
	field.set_border_width_all(1)
	field.border_color = palette.DROPDOWN_BORDER.lerp(color,Tokens.PICKER_BORDER_TINT) if over == which else palette.DROPDOWN_BORDER
	draw_style_box(field,rect)
	# In a side slot, give tracked names the space normally used by the icon.
	var compact := not wide() and counts != ""
	if not compact:
		icon(Vector2(x+15,68),"branch" if which == 0 else "folder",color)
	var inset := 8 if compact else 28
	var room := rect.size.x-inset-27
	var extra := width_of(counts.strip_edges(),Tokens.FONT_UI)+6 if counts != "" else 0.0
	var available := maxi(0,int(room-extra))
	label(x+inset,73,shorten(text,Tokens.FONT_BODY,available),palette.FOREGROUND,Tokens.FONT_BODY,available)
	if counts != "":
		label(x+inset,73,counts.strip_edges(),color,Tokens.FONT_UI,int(room),font,HORIZONTAL_ALIGNMENT_RIGHT)
	var tip := rect.end.x-14
	draw_polyline(PackedVector2Array([Vector2(tip-4,66),Vector2(tip,70),Vector2(tip+4,66)]),color,1.5,true)

func graph(id: int,y: float):
	var middle := y+ROW/2.0
	var x := lane_x(data.graph.lanes-1)+20
	if data.live and id < 0:
		if data.head >= 0:
			link(Vector2(lane_x(0),middle),Vector2(lane_x(0),y+ROW),0,true)
		draw_circle(Vector2(lane_x(0),middle),5,palette.GRAPH_NODE_BACKGROUND)
		draw_circle(Vector2(lane_x(0),middle),5,waiting(),false,2,true)
		label(x,y+17,data.subject(id),waiting())
		return
	var row: Dictionary = data.lane_row(id)
	var dot := Vector2(lane_x(row.lane),middle)
	for k in row.through:
		link(Vector2(lane_x(k),y),Vector2(lane_x(k),y+ROW),k,row.pending and k == 0)
	for k in row.up:
		link(Vector2(lane_x(k),y),dot,k,row.pending and k == 0)
	for k in row.down:
		link(dot,Vector2(lane_x(k),y+ROW),k)
	draw_circle(dot,5,palette.GRAPH_LANES[row.lane%palette.GRAPH_LANES.size()],true,-1,true)
	draw_circle(dot,3,palette.GRAPH_NODE_BACKGROUND)
	var badges: Array = data.badges(id)
	var tint: Color = palette.GRAPH_LANES[row.lane%palette.GRAPH_LANES.size()]
	# Labels come first, but leave room for the start of the subject. Author and hash stay at the right.
	var end := size.x-308 if wide() else 175.0
	var widths := badge_widths(badges,end-x)
	for i in badges.size():
		if widths[i]:
			x = badge(x,y,badges[i],tint,widths[i])
		else:
			# Labels without room for a name keep their icon. Many of them overlap.
			badge(x,y,badges[i],tint,0)
			x += 26 if i == badges.size()-1 else clampf((end-x-26)/maxi(1,badges.size()-1-i),6,26)
	# Commits outside the open branch step back, unless one is selected.
	var fade := 1.0 if data.in_head(id) or id == data.revision else Tokens.GRAPH_INACTIVE_OPACITY
	label(x,y+17,data.subject(id),Color(palette.FOREGROUND,fade),Tokens.FONT_BODY,int(size.x-(188 if wide() else 18)-x))
	if not wide():
		return
	label(size.x-176,y+17,data.commits[id].author if data.live else data.AUTHORS[posmod(id,4)],Color(palette.DESCRIPTION_FOREGROUND,fade),Tokens.FONT_UI,84)
	label(size.x-88,y+17,data.hash_for(id),Color(palette.GRAPH_HASH_FOREGROUND,fade),Tokens.FONT_CAPTION,-1,CODE)

# Share the room between the labels of a commit. Short names stay whole and long ones shrink
# equally. When names would get too short to read, the last labels show only their icon, as width 0.
func badge_widths(badges: Array,room: float) -> Array:
	var full := badges.map(badge_width)
	for named in range(badges.size(),0,-1):
		var left := room-26*(badges.size()-named)-6*named
		var share := INF
		var sizes := full.slice(0,named)
		sizes.sort()
		for i in named:
			if sizes[i] > left/(named-i):
				share = left/(named-i)
				break
			left -= sizes[i]
		if share >= 72 or named == 1:
			return range(badges.size()).map(func(i): return minf(full[i],maxf(share,60)) if i < named else 0.0)
	return []

const DOT := 11 # room for the gold dot of uncommitted changes

func badge_width(ref: Dictionary) -> float:
	return 33+(DOT if ref.edited else 0)+width_of(ref.name,Tokens.FONT_CAPTION,strong if ref.current else font)+remote_width(ref)

func remote_width(ref: Dictionary) -> float:
	return width_of(", ".join(ref.remotes),Tokens.FONT_CAPTION)+12 if ref.remotes else 0.0

# Only the icon block has the color of the line, so that color always means the line. The icon
# tells a branch, a tag and the folder of a detached worktree apart. The open branch is bold and
# outlined in that color too. A gold dot means uncommitted changes, as gold does everywhere.
func badge(x: float,y: float,ref: Dictionary,tint: Color,widest: float) -> float:
	var face: Font = strong if ref.current else font
	var more := remote_width(ref)
	var dot := DOT if ref.edited else 0
	var room := widest-33-dot
	# A short name matters more than the remote.
	if more and room-more < minf(60,width_of(ref.name,Tokens.FONT_CAPTION,face)):
		more = 0
	var text := shorten(ref.name,Tokens.FONT_CAPTION,room-more,face) if widest else ""
	var split := x+32+dot+width_of(text,Tokens.FONT_CAPTION,face)
	var width := split+1+more-x if widest else 20.0
	var ink: Color = palette.FOREGROUND
	var outline := tint if ref.current else Color(ink,Tokens.REF_BORDER_OPACITY)
	box(Rect2(x,y+3,width,18),Color(ink,Tokens.REF_TINT),Tokens.BADGE_RADIUS,outline)
	var block := StyleBoxFlat.new()
	block.bg_color = tint
	block.corner_radius_top_left = Tokens.BADGE_RADIUS
	block.corner_radius_bottom_left = Tokens.BADGE_RADIUS
	if not widest:
		block.set_corner_radius_all(Tokens.BADGE_RADIUS)
		block.border_color = palette.PANEL_BACKGROUND
		block.border_width_left = 1
	draw_style_box(block,Rect2(x,y+3,20,18))
	icon(Vector2(x+10,y+12),"folder" if ref.kind == "worktree" else "tag" if ref.kind == "tag" else "branch",palette.CURRENT_REF_FOREGROUND)
	label(x+26,y+16,text,ink,Tokens.FONT_CAPTION,-1,face)
	if dot:
		var spot := Vector2(split-8,y+12) if widest else Vector2(x+17,y+5)
		if not widest:
			draw_circle(spot,4.5,palette.PANEL_BACKGROUND,true,-1,true)
		draw_circle(spot,3,palette.GIT_DECORATION_MODIFIED_RESOURCE_FOREGROUND,true,-1,true)
	if more:
		draw_line(Vector2(split,y+5),Vector2(split,y+19),Color(ink,Tokens.REF_DIVIDER_OPACITY),1)
		label(split+5,y+16,", ".join(ref.remotes),Color(ink,Tokens.REF_REMOTE_OPACITY),Tokens.FONT_CAPTION)
	return x+width+6

func icon(c: Vector2,kind: String,ink: Color):
	match kind:
		"folder":
			draw_rect(Rect2(c+Vector2(-5,-4),Vector2(4,2)),ink)
			draw_rect(Rect2(c+Vector2(-5,-2.5),Vector2(10,6.5)),ink)
		"tag":
			draw_colored_polygon(PackedVector2Array([c+Vector2(-5,0),c+Vector2(-1,-4),c+Vector2(5,-4),c+Vector2(5,4),c+Vector2(-1,4)]),ink)
		"branch":
			draw_line(c+Vector2(-2,-3),c+Vector2(-2,4),ink,1.3,true)
			draw_line(c+Vector2(-2,2),c+Vector2(3,-2),ink,1.3,true)
			for spot in [Vector2(-2,-4),Vector2(-2,4),Vector2(3,-3)]:
				draw_circle(c+spot,1.9,ink,true,-1,true)

# A worktree in Changes: its branch, and how many files it has. Another one than the open can be opened.
func heading(value: Array,y: float,r: int):
	if value[0] == data.CLEAN:
		label(20,y+17,shorten("No changes: "+value[1],Tokens.FONT_UI,size.x-44),palette.DESCRIPTION_FOREGROUND,Tokens.FONT_UI)
		return
	var tree: Dictionary = data.group(value[0])
	if r > 0:
		draw_line(Vector2(14,y),Vector2(size.x-18,y),palette.PANEL_SECTION_HEADER_BORDER,1)
	var count := "unreadable" if tree.failed else str(tree.paths.size())
	label(20,y+17,"+" if folded.has(tree.root) else "−",palette.DESCRIPTION_FOREGROUND)
	var end := size.x-24-width_of(count,Tokens.FONT_UI)
	label(end,y+17,count,palette.GIT_DECORATION_MODIFIED_RESOURCE_FOREGROUND,Tokens.FONT_UI)
	var hint := "Switch" if tree.root != "" else "open"
	end = switch_tree_x()
	label(end,y+17,hint,palette.TEXT_LINK_FOREGROUND if tree.root != "" else palette.DESCRIPTION_FOREGROUND,Tokens.FONT_UI)
	label(36,y+17,shorten(tree.title,Tokens.FONT_BODY,end-46,strong),palette.FOREGROUND,Tokens.FONT_BODY,-1,strong)

func switch_tree_x() -> float:
	return size.x-66-width_of("Switch",Tokens.FONT_UI)

# The worktree to open when its heading is pressed here, or nothing.
func tree_at(p: Vector2) -> String:
	var r := row_at(p)
	if index != 2 or r < 0 or not rows[r] is Array or rows[r][1] != "" or p.x < switch_tree_x()-6 or p.x > size.x-60:
		return ""
	return rows[r][0]

func _draw():
	var bounds := Rect2(Vector2(2,2),size-Vector2(4,4))
	box(bounds,palette.PANEL_BACKGROUND,Tokens.PANEL_RADIUS,palette.FOCUS_BORDER if faced_camera else palette.PANEL_BORDER)
	if not native(Vector2(0,TOP)):
		var open_row := marked()
		for r in range(floori(offset/ROW),mini(rows.size(),ceili((offset+size.y-TOP)/ROW))):
			var y := TOP+r*ROW-offset
			var value = rows[r]
			var selected: bool = r == open_row if index > 0 else value == data.file and data.content.root == ""
			if selected or r == hover:
				var gold: bool = index == 1 and data.live and value == -1
				var fill: Color = palette.LIST_ACTIVE_SELECTION_BACKGROUND if selected else palette.LIST_HOVER_BACKGROUND
				if gold:
					fill = Color(waiting(),Tokens.PENDING_SELECTION_OPACITY if selected else Tokens.PENDING_HOVER_OPACITY)
				box(Rect2(10,y+1,size.x-24,ROW-2),fill)
			match index:
				0:
					if folders.has(value):
						label(20,y+17,("−   " if expanded.has(value) else "+   ")+value,palette.FOLDER_FOREGROUND)
					else:
						label(43 if "/" in value else 20,y+17,"·   "+value.get_file())
				1: graph(value,y)
				2:
					var away: bool = value is Array
					if away and (value[1] == "" or value[0] == data.CLEAN):
						heading(value,y,r)
						continue
					var inset := 18 if data.grouped() else 0
					var path: String = value[1] if away else value
					var code = (data.group(value[0]).codes if away else data.codes)[path] if data.live else ("A" if r == 1 else "M")
					label(16+inset,y+17,code,palette.GIT_DECORATION_ADDED_RESOURCE_FOREGROUND if "A" in code else palette.GIT_DECORATION_MODIFIED_RESOURCE_FOREGROUND,Tokens.FONT_UI)
					label(44+inset,y+17,path)
		if rows.is_empty() or (index == 1 and data.live and data.commits.is_empty()):
			label(20,TOP+30+rows.size()*ROW,["No files","No commits yet","No changes"][index],palette.DESCRIPTION_FOREGROUND)
		if limit() > 0:
			var track := size.y-TOP-12
			var thumb := maxf(32,track*track/(rows.size()*ROW))
			box(Rect2(size.x-13,TOP+offset/limit()*(track-thumb),6,thumb),palette.SCROLLBAR_SLIDER_BACKGROUND,3)
	box(Rect2(5,5,size.x-10,TOP-5),palette.PANEL_SECTION_HEADER_BACKGROUND,Tokens.HEADER_RADIUS)
	draw_line(Vector2(5,TOP-1),Vector2(size.x-5,TOP-1),palette.PANEL_SECTION_HEADER_BORDER,1)
	var reading: bool = index == 1 and data.mode != "Graph"
	label(20,36,title(),palette.FOREGROUND,Tokens.FONT_TITLE)
	label(size.x-42,36,"[ %d ]" % (index+1),palette.TEXT_LINK_FOREGROUND,Tokens.FONT_UI)
	if switchable() and not reading:
		label(switch_area().position.x,36,other()+" ›",palette.TEXT_LINK_FOREGROUND,Tokens.FONT_UI,int(switch_area().size.x),font,HORIZONTAL_ALIGNMENT_RIGHT)
	if index == 1:
		if reading:
			label(20,73,"‹ Back",palette.TEXT_LINK_FOREGROUND)
			draw_kinds()
			var room := size.x-130
			if data.content.listed:
				room = step_area(-1).position.x-114
				draw_steps()
			label(110,73,shorten(data.file,Tokens.FONT_BODY,room),palette.TEXT_LINK_FOREGROUND)
		else:
			if data.trees.is_empty():
				label(20,73,totals(size.x-40),palette.DESCRIPTION_FOREGROUND)
			else:
				label(110,36,totals(size.x-164),palette.DESCRIPTION_FOREGROUND)
				for tree in data.trees:
					if tree.current:
						var branch: String = tree.get("branch","")
						draw_picker(0,branch if branch != "" else "Detached HEAD",palette.BRANCH_ACCENT,data.branch_counts(branch))
						var action := picker_rect(REMOTE)
						box(action,Color(palette.TEXT_LINK_FOREGROUND,Tokens.ACTION_HOVER_TINT if over == REMOTE else Tokens.ACTION_TINT))
						label(action.position.x,73,data.remote_action,palette.TEXT_LINK_FOREGROUND,Tokens.FONT_UI,int(action.size.x),font,HORIZONTAL_ALIGNMENT_CENTER)
						draw_picker(1,tree.name,palette.WORKTREE_ACCENT)
						break
	elif index == 2:
		if returns:
			label(20,73,"‹ Back",palette.TEXT_LINK_FOREGROUND)
		var place: String = "%d staged    /    %d not staged" % [data.found.staged.size(),data.found.unstaged.size()+data.found.conflicts.size()] if form.visible else data.hash_for(data.revision)+"    /    %d files" % rows.size()
		if data.grouped() and not form.visible:
			var busy: Array = data.groups().filter(func(tree): return not tree.paths.is_empty())
			var files: int = busy.reduce(func(sum,tree): return sum+tree.paths.size(),0)
			place = "%d file%s    /    %d worktree%s" % [files,"" if files == 1 else "s",busy.size(),"" if busy.size() == 1 else "s"]
		label(110 if returns else 20,73,place,palette.TEXT_LINK_FOREGROUND)
	else:
		label(20,73,data.branch if data.live else ("preview" if data.tree else "main"),palette.BRANCH_ACCENT,Tokens.FONT_BODY,size.x-34)
