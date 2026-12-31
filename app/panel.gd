# Panel coordinates are independent of camera motion. Keep the native editor
# mounted across camera changes to retain text selection and reading position.
extends Control

const INK = Color("eefaff")
const MUTED = Color("a6bfd5")
const CYAN = Color("61edff")
const GREEN = Color("69edb4")
const GOLD = Color("ffd26d")
const ROW = 38
const TOP = 92
var index: int
var data
var rows := []
var folders := {}
var expanded := ["src"]
var offset := 0.0
var hover := -1
var editor := TextEdit.new()
var font := ThemeDB.fallback_font

func _ready():
	clip_contents = true
	if index == 1:
		add_child(editor)
		editor.position = Vector2(12,TOP)
		editor.size = size - Vector2(24,TOP+12)
		editor.editable = false
		var colors := CodeHighlighter.new()
		colors.add_color_region("@@", "", CYAN)
		colors.add_color_region("+", "", GREEN)
		colors.add_color_region("-", "", Color("ff938e"))
		editor.syntax_highlighter = colors
		editor.context_menu_enabled = false
		editor.add_theme_color_override("font_readonly_color", INK)
		editor.add_theme_color_override("background_color",Color("061629"))
		editor.add_theme_constant_override("line_spacing",6)
		editor.add_theme_font_size_override("font_size",17)
	else:
		editor.free()
	refresh()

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
		editor.visible = data.mode != "Graph"
		get_viewport().render_target_update_mode = SubViewport.UPDATE_ALWAYS if editor.visible else SubViewport.UPDATE_ONCE
		if editor.visible and editor.text != data.lines:
			editor.text = data.lines
			for i in editor.get_line_count():
				var prefix := editor.get_line(i).left(1)
				var tint := {"+":"123838", "-":"392331", "@":"0c304c"}
				if tint.has(prefix):
					editor.set_line_background_color(i,Color(tint[prefix]))
			editor.scroll_vertical = 0
			editor.deselect()
		rows = range(data.head,data.end_id())
	else:
		rows = data.changes()
	scroll(0)

func limit() -> float:
	return maxf(0,rows.size()*ROW - (size.y-TOP-12))

func scroll(amount: float):
	offset = clampf(offset+amount,0,limit())
	redraw()

func redraw():
	queue_redraw()
	if get_viewport().render_target_update_mode != SubViewport.UPDATE_ALWAYS:
		get_viewport().render_target_update_mode = SubViewport.UPDATE_ONCE

func row_at(p: Vector2) -> int:
	if p.y < TOP or p.y >= size.y-12 or p.x < 0 or p.x >= size.x-14:
		return -1
	var r := floori((p.y-TOP+offset)/ROW)
	return r if r < rows.size() else -1

func box(rect: Rect2, color: Color, radius := 7, outline := Color.TRANSPARENT):
	var style := StyleBoxFlat.new()
	style.bg_color = color
	style.set_corner_radius_all(radius)
	style.set_border_width_all(2 if outline.a else 0)
	style.border_color = outline
	draw_style_box(style,rect)

func label(x: float,y: float,s: String,c := INK,px := 17,width := -1):
	draw_string(font,Vector2(x,y),s,HORIZONTAL_ALIGNMENT_LEFT,width,px,c)

func graph(id: int,y: float):
	var phase: int = 0 if data.live else id % 12
	if not data.live:
		draw_line(Vector2(28,y),Vector2(28,y+ROW),CYAN,3,true)
	if phase in [2,3,4]:
		var a := Vector2(28,y+19) if phase == 2 else Vector2(52,y)
		var b := Vector2(28,y+19) if phase == 4 else Vector2(52,y+ROW)
		draw_line(a,b,GREEN,3,true)
	var dot := Vector2(52 if phase == 3 else 28,y+19)
	draw_circle(dot,7, GREEN if phase == 3 else CYAN,true,-1,true)
	draw_circle(dot,4,Color("092644"))
	var head: bool = id == data.head
	if head:
		box(Rect2(72,y+6,62,26),Color("12506a"))
		label(79,y+25,"HEAD",CYAN,15)
	label(144 if head else 74,y+25,data.subject(id),INK,17,338 if head else 408)
	label(495,y+25,data.commits[id].author if data.live else data.AUTHORS[posmod(id,4)],MUTED,15,102)
	label(604,y+25,data.hash_for(id),CYAN,15)

func _draw():
	var bounds := Rect2(Vector2(2,2),size-Vector2(4,4))
	box(bounds,Color("05192dfa"),17,CYAN)
	if index != 1 or not editor.visible:
		for r in range(floori(offset/ROW),mini(rows.size(),ceili((offset+size.y-TOP)/ROW))):
			var y := TOP+r*ROW-offset
			var value = rows[r]
			var selected: bool = value == data.revision if index == 1 else value == data.file
			if selected or r == hover:
				box(Rect2(10,y+1,size.x-24,36),Color("164665" if selected else "103451"))
			match index:
				0:
					if folders.has(value):
						label(20,y+25,("−   " if expanded.has(value) else "+   ")+value,GOLD,18)
					else:
						label(43 if "/" in value else 20,y+25,"·   "+value.get_file())
				1: graph(value,y)
				2:
					var code = data.codes[value] if data.live else ("A" if r == 1 else "M")
					label(16,y+25,code,GREEN if "A" in code else GOLD,15)
					label(51,y+25,value,INK,16)
		if rows.is_empty():
			label(20,TOP+30,["No files","No commits yet","No changes"][index],MUTED)
		if limit() > 0:
			var track := size.y-TOP-12
			var thumb := maxf(32,track*track/(rows.size()*ROW))
			box(Rect2(size.x-13,TOP+offset/limit()*(track-thumb),6,thumb),Color("47829d"),3)
	box(Rect2(5,5,size.x-10,TOP-5),Color("09233c"),12)
	draw_line(Vector2(5,TOP-1),Vector2(size.x-5,TOP-1),Color("22516a"),1)
	label(20,36,["Files","Viewer","Changes"][index],INK,21)
	label(size.x-42,36,"[ %d ]" % (index+1),CYAN,15)
	if index == 1:
		if editor.visible:
			label(20,73,"‹ Back",CYAN)
			label(110,73,data.mode+"    /    "+data.file,CYAN)
		else:
			label(20,73,"Log" if data.live else "Graph",CYAN)
			label(110,73,"History   /   %d commits" % rows.size(),MUTED,16)
			draw_line(Vector2(18,89),Vector2(78,89),CYAN,3)
	elif index == 2:
		label(20,73,data.hash_for(data.revision)+"    /    %d files" % rows.size(),CYAN)
	else:
		label(20,73,data.branch if data.live else ("preview" if data.tree else "main"),GREEN,16,size.x-34)
