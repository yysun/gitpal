# A searchable list of resolved local palettes. Keep row metadata with its
# swatch so filtering cannot commit a previously hovered result.
extends VBoxContainer

const EngineTheme = preload("res://theme_engine.gd")
signal preview(item: Dictionary)
signal chosen(item: Dictionary)

var search := LineEdit.new()
var list := ItemList.new()
var status := Label.new()
var items := []
var hovered := -1

func _init(palette: Dictionary):
	search.placeholder_text = "Search VS Code themes"
	search.clear_button_enabled = true
	search.text_changed.connect(filter_items)
	add_child(search)
	status.text = "Looking for VS Code themes…"
	status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	add_child(status)
	list.hide()
	list.add_theme_color_override("font_color",palette.FOREGROUND)
	list.add_theme_color_override("guide_color",Color.TRANSPARENT)
	list.add_theme_constant_override("v_separation",6)
	list.add_theme_constant_override("h_separation",10)
	list.gui_input.connect(func(event):
		if event is InputEventMouseMotion:
			hover(list.get_item_at_position(event.position,true)))
	list.mouse_exited.connect(hover.bind(-1))
	list.item_clicked.connect(func(index, _position, mouse):
		if mouse == MOUSE_BUTTON_LEFT:
			chosen.emit(list.get_item_metadata(index)))
	list.item_activated.connect(func(index):
		if is_visible_in_tree():
			chosen.emit(list.get_item_metadata(index)))
	list.get_v_scroll_bar().value_changed.connect(func(_value): hover(-1))
	add_child(list)

func fit(height: float):
	list.custom_minimum_size.y = clampf(height-210,110,284)
	status.custom_minimum_size.y = list.custom_minimum_size.y if search.visible else 0

func populate(result: Dictionary):
	items.clear()
	for item in result.get("items",[]):
		var colors := EngineTheme.normalized(item.colors)
		if colors.is_empty():
			continue
		var title: String = item.name
		if title == EngineTheme.ORIGINAL:
			title += " (VS Code)"
		items.append({"name":title,"extension":item.extension,"colors":colors,
			"icon":swatch(EngineTheme.resolve(colors))})
	if items.is_empty():
		status.text = "No supported VS Code themes found." if not result.has("error") else "Could not read VS Code themes."
		search.hide()
		return
	filter_items(search.text)

func swatch(p: Dictionary) -> Texture2D:
	var image := Image.create(48,16,false,Image.FORMAT_RGBA8)
	image.fill(p.EDITOR_BACKGROUND)
	image.fill_rect(Rect2i(18,0,10,16),p.EDITOR_FOREGROUND)
	image.fill_rect(Rect2i(28,0,10,16),p.BRANCH_ACCENT)
	image.fill_rect(Rect2i(38,0,10,16),p.WORKTREE_ACCENT)
	return ImageTexture.create_from_image(image)

func filter_items(text: String):
	if items.is_empty():
		return
	hover(-1)
	list.clear()
	var query := text.strip_edges()
	for item in items:
		if query != "" and item.name.findn(query) == -1 and item.extension.findn(query) == -1:
			continue
		var index := list.add_item(item.name,item.icon)
		list.set_item_metadata(index,item)
		list.set_item_tooltip(index,item.name+"  ·  "+item.extension)
	status.text = "No matching themes"
	status.visible = list.item_count == 0
	list.visible = not status.visible
	list.get_v_scroll_bar().value = 0

func hover(index: int):
	if index == hovered:
		return
	hovered = index
	preview.emit({} if index == -1 else list.get_item_metadata(index))
