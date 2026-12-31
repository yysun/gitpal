# Show plain Git text only. Acknowledge the first rendered frame and later focus requests.
extends Node

var folder: String
var token: String
var last_request := ""
var tick := 0.0

func read_local(file: String) -> String:
	var path := folder.path_join(file)
	return FileAccess.get_file_as_string(path) if FileAccess.file_exists(path) else ""

func write_local(file: String, value: String) -> void:
	var stream := FileAccess.open(folder.path_join(file), FileAccess.WRITE)
	if stream:
		stream.store_string(value)
		stream.close()

func owns_window() -> bool:
	return read_local("owner").get_slice("\n", 0) == token

func _ready() -> void:
	set_process(false)
	var args := OS.get_cmdline_user_args()
	if args.size() != 2:
		get_tree().quit(1)
		return
	folder = args[0]
	token = args[1]
	var data = JSON.parse_string(read_local("snapshot.json"))
	if not data is Dictionary or not owns_window():
		get_tree().quit(1)
		return
	get_window().title = "GitPal %s  |  %s  |  %s" % [data.version, data.label, data.root]
	get_window().min_size = Vector2i(560, 360)
	var margin := MarginContainer.new()
	add_child(margin)
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]:
		margin.add_theme_constant_override("margin_" + side, 24)
	var column := VBoxContainer.new()
	margin.add_child(column)
	column.add_theme_constant_override("separation", 12)
	heading(column, "GitPal   /   " + data.version, 15, Color("62dfc2"))
	heading(column, data.label, 26, Color.WHITE)
	heading(column, data.root, 16, Color("adc2dc"))
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	column.add_child(tabs)
	page(tabs, "Recent commits", data.history, "No commits yet")
	page(tabs, "Changes", data.status, "Working tree clean")
	if data.history.is_empty():
		tabs.current_tab = 1
	await RenderingServer.frame_post_draw
	if not owns_window():
		get_tree().quit(1)
		return
	write_local("ack", token)
	set_process(true)

func heading(parent: Control, value: String, size: int, color: Color) -> void:
	var label := Label.new()
	label.text = value
	label.tooltip_text = value
	label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	label.add_theme_font_size_override("font_size", size)
	label.add_theme_color_override("font_color", color)
	parent.add_child(label)

func page(tabs: TabContainer, title: String, content: String, empty: String) -> void:
	var view := TextEdit.new()
	view.name = title
	view.editable = false
	view.text = empty if content.is_empty() else content
	view.add_theme_constant_override("line_spacing", 9)
	view.add_theme_color_override("font_readonly_color", Color("e0eaf7"))
	tabs.add_child(view)

func _process(delta: float) -> void:
	tick += delta
	if tick < 0.25:
		return
	tick = 0
	if not owns_window():
		get_tree().quit()
		return
	write_local("pulse", str(int(Time.get_unix_time_from_system() * 1000)))
	var request := read_local("focus")
	if request != last_request and request.begins_with(token + "\n"):
		last_request = request
		if get_window().mode == Window.MODE_MINIMIZED:
			get_window().mode = Window.MODE_WINDOWED
		get_window().grab_focus()
		write_local("ack", request.get_slice("\n", 1))
