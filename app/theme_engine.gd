# Resolve one immutable palette per workspace. Preferences store portable color
# inputs only, so upgrading GitPal can add roles without migrating old palettes.
extends RefCounted

const Tokens = preload("res://design_tokens.gd")
const Mapping = preload("res://vscode_theme.gd")
const ORIGINAL = "GitPal Original"
const LIGHT = "GitPal Light"
const LIGHT_COLORS = {
	"foreground":"#152d43", "descriptionForeground":"#485e73", "textLink.foreground":"#005985",
	"focusBorder":"#0078ac", "panel.background":"#f7fbff", "panel.border":"#67879e",
	"panelSectionHeader.background":"#e6f1f9", "panelSectionHeader.border":"#a2bfd3",
	"scrollbarSlider.background":"#68859c", "list.activeSelectionBackground":"#c6e5f9",
	"list.hoverBackground":"#dceefb", "dropdown.background":"#ffffff", "dropdown.border":"#698396",
	"menu.background":"#ffffff", "menu.foreground":"#152d43", "menu.border":"#698396",
	"input.background":"#ffffff", "input.border":"#718ca2", "button.background":"#c4e5f8",
	"button.hoverBackground":"#acd7ef", "editor.background":"#ffffff", "editor.foreground":"#122739",
	"editorLineNumber.foreground":"#526578", "editorWidget.background":"#e0efff",
	"diffEditor.insertedLineBackground":"#dcf5e7", "diffEditor.removedLineBackground":"#ffe5e7",
	"titleBar.activeBackground":"#f1f8ff", "titleBar.activeForeground":"#163e59",
	"titleBar.border":"#78a7c5", "gitDecoration.addedResourceForeground":"#00623e",
	"gitDecoration.modifiedResourceForeground":"#854900", "gitDecoration.deletedResourceForeground":"#ae253a",
	"charts.blue":"#204ca0", "widget.shadow":"#152d433d", "disabledForeground":"#738699",
	"scmGraph.foreground1":"#00678d", "scmGraph.foreground2":"#00704c",
	"scmGraph.foreground3":"#915100", "scmGraph.foreground4":"#7342aa", "scmGraph.foreground5":"#b32741",
}

static var _original := build_original()
var path := ""
var current := ORIGINAL
var palette := original()

# Native controls in the HUD and Commit share a theme. Leave engine defaults
# untouched in Original, including the default margins and focus indicators.
func control_theme() -> Theme:
	var style := Theme.new()
	style.default_font_size = Tokens.FONT_UI
	if current == ORIGINAL:
		return style
	style.set_color("font_color","Label",palette.HUD_FOREGROUND)
	for control in ["Button","Tree","ItemList","LineEdit","TextEdit","SpinBox"]:
		for key in ["font_color","font_selected_color","font_hover_color","font_pressed_color",
				"font_hovered_color","font_hovered_selected_color","font_hovered_dimmed_color",
				"font_hover_pressed_color","font_readonly_color","caret_color"]:
			style.set_color(key,control,palette.FOREGROUND)
		style.set_color("font_disabled_color",control,palette.DESCRIPTION_FOREGROUND)
		style.set_color("font_placeholder_color",control,palette.DESCRIPTION_FOREGROUND)
		style.set_color("selection_color",control,palette.LIST_ACTIVE_SELECTION_BACKGROUND)
		var states := ["panel","selected","selected_focus","hovered"]
		if control == "Button":
			states = ["hover","pressed","disabled"]
		elif control in ["LineEdit","TextEdit"]:
			states = ["normal","read_only"]
		for state in states:
			var face := StyleBoxFlat.new()
			face.set_corner_radius_all(Tokens.CONTROL_RADIUS)
			face.set_content_margin_all(4)
			face.bg_color = palette.INPUT_BACKGROUND
			if state.begins_with("hover"):
				face.bg_color = palette.LIST_HOVER_BACKGROUND
			elif state.begins_with("selected") or state == "pressed":
				face.bg_color = palette.LIST_ACTIVE_SELECTION_BACKGROUND
			style.set_stylebox(state,control,face)
	return style

static func original() -> Dictionary:
	return _original

static func build_original() -> Dictionary:
	var script: Script = Tokens
	var defaults := script.get_script_constant_map()
	defaults.make_read_only()
	return defaults

static func luminance(color: Color) -> float:
	return color.srgb_to_linear().get_luminance()

static func contrast(a: Color, b: Color) -> float:
	var x := luminance(a)+0.05
	var y := luminance(b)+0.05
	return maxf(x,y)/minf(x,y)

# Move only as far toward the appropriate endpoint as the contrast target needs.
static func readable(color: Color, surface: Color, endpoint: Color, minimum := 4.5) -> Color:
	color = surface.blend(color)
	# A white border can pass against a midtone yet vanish on an adjacent
	# light header. Require the same contrast direction on every surface.
	var target := (luminance(surface)+0.05)*(minimum if endpoint == Color.WHITE else 1.0/minimum)-0.05
	if luminance(color) >= target if endpoint == Color.WHITE else luminance(color) <= target:
		return color
	var low := 0.0
	var high := 1.0
	for i in 10:
		var mid := (low+high)/2
		var value := luminance(color.lerp(endpoint,mid))
		if value < target if endpoint == Color.WHITE else value > target:
			low = mid
		else:
			high = mid
	return color.lerp(endpoint,high)

static func resolve(colors: Dictionary) -> Dictionary:
	var overrides := Mapping.map_colors(colors)
	if overrides.is_empty():
		return {}
	var base: Color = overrides.get("EDITOR_BACKGROUND",overrides.get("PANEL_BACKGROUND",Tokens.EDITOR_BACKGROUND))
	var light := luminance(Color.BLACK.blend(base)) > 0.18
	var paper := Color.WHITE if light else Color.BLACK
	var ink := Color.BLACK if light else Color.WHITE
	var p := original().duplicate()
	if light:
		p.merge(Mapping.map_colors(LIGHT_COLORS),true)
	p.merge(overrides,true)

	# Shared text spans multiple surfaces. Keep them on the same side of the
	# luminance range, even for mixed palettes and transparent overlays.
	var worst := paper
	for key in Mapping.ROLES:
		if not key.ends_with("_BACKGROUND") or key == "SCROLLBAR_SLIDER_BACKGROUND":
			continue
		var background := base if key != "EDITOR_BACKGROUND" else paper
		var surface := paper.blend(background).blend(p[key])
		if contrast(surface,ink) < 7.0:
			surface = readable(surface,ink,paper,7.0)
		p[key] = surface
		if contrast(surface,ink) < contrast(worst,ink):
			worst = surface
	for key in Mapping.ROLES:
		if key.ends_with("_BORDER") or key == "SCROLLBAR_SLIDER_BACKGROUND":
			p[key] = readable(p[key],worst,ink,3.0)
		elif key.ends_with("FOREGROUND") or key.ends_with("_ACCENT") or key in ["HUD_DETAIL","HUD_EMPHASIS"]:
			p[key] = readable(p[key],worst,ink)

	var delta: Color = p.BRANCH_ACCENT-p.WORKTREE_ACCENT
	if Vector3(delta.r,delta.g,delta.b).length() < 0.2:
		p.BRANCH_ACCENT = readable(Color("00623e") if light else Tokens.BRANCH_ACCENT,worst,ink)
		p.WORKTREE_ACCENT = readable(Color("204ca0") if light else Tokens.WORKTREE_ACCENT,worst,ink)

	# A tinted selection sits behind both the checked row and the keyboard
	# cursor. Limit its strength against the actual text, including metadata.
	for accent in [p.BRANCH_ACCENT,p.WORKTREE_ACCENT]:
		for text in [p.MENU_FOREGROUND,p.DESCRIPTION_FOREGROUND,p.PICKER_COUNTS_FOREGROUND,accent]:
			while p.PICKER_SELECTION_OPACITY > 0:
				var overlay := Color(accent,p.PICKER_SELECTION_OPACITY)
				if contrast(text,p.MENU_BACKGROUND.blend(overlay)) >= 4.5:
					break
				p.PICKER_SELECTION_OPACITY = maxf(0,p.PICKER_SELECTION_OPACITY-0.01)

	var lanes := Tokens.GRAPH_LANES.duplicate()
	for i in lanes.size():
		var key := "scmGraph.foreground%d" % (i+1)
		var color = Mapping.parse_color(colors.get(key)) if i < 5 else null
		if color == null and light:
			color = Color(LIGHT_COLORS[key]) if i < 5 else [p.WORKTREE_ACCENT,Color("962865"),Color("4a6075")][i-5]
		lanes[i] = readable(color if color != null else lanes[i],p.PANEL_BACKGROUND,ink)
	lanes.make_read_only()
	p.GRAPH_LANES = lanes
	p.CURRENT_REF_FOREGROUND = paper
	var diff := {}
	for prefix in Mapping.DIFF_ROLES:
		diff[prefix] = p[Mapping.DIFF_ROLES[prefix]]
	diff.make_read_only()
	p.DIFF_LINE_BACKGROUNDS = diff
	p.make_read_only()
	return p

static func normalized(colors: Dictionary) -> Dictionary:
	var result := {}
	for keys in Mapping.ROLES.values():
		for key in keys:
			if Mapping.parse_color(colors.get(key)) != null:
				result[key] = colors[key]
	for i in 5:
		var key := "scmGraph.foreground%d" % (i+1)
		if Mapping.parse_color(colors.get(key)) != null:
			result[key] = colors[key]
	return result

func choose(title: String, colors: Dictionary = {}, save := true) -> Error:
	if title.strip_edges().is_empty() or title.length() > 100 or "\n" in title or "\r" in title:
		return ERR_INVALID_PARAMETER
	var known := normalized(colors)
	var next: Dictionary
	if title in [ORIGINAL,LIGHT]:
		if not colors.is_empty():
			return ERR_INVALID_PARAMETER
		next = original() if title == ORIGINAL else resolve(LIGHT_COLORS)
	else:
		next = resolve(known)
		if next.is_empty():
			return ERR_INVALID_PARAMETER
	if save and path != "":
		var error := store({"version":1,"name":title,"colors":known})
		if error != OK:
			return error
	current = title
	palette = next
	return OK

func store(record: Dictionary) -> Error:
	var temp := path+".%d.tmp" % OS.get_process_id()
	var file := FileAccess.open(temp,FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(record))
	file.flush()
	var error := file.get_error()
	file.close()
	if error == OK:
		error = DirAccess.rename_absolute(temp,path)
	if error != OK:
		DirAccess.remove_absolute(temp)
	return error

func restore(file_path: String):
	path = file_path
	choose(ORIGINAL,{},false)
	var file := FileAccess.open(path,FileAccess.READ)
	if file == null or file.get_length() > 32768:
		return
	var json := JSON.new()
	if json.parse(file.get_as_text()) != OK:
		return
	var record = json.data
	if not record is Dictionary or typeof(record.get("version")) not in [TYPE_INT,TYPE_FLOAT]:
		return
	if record.version != 1 or not record.get("name") is String or not record.get("colors") is Dictionary:
		return
	if normalized(record.colors) == record.colors:
		choose(record.name,record.colors,false)
