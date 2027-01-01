# Host the workspace. Acknowledge the first rendered frame and later focus requests.
extends Node

var folder: String
var token: String
var last_request := ""
var tick := 0.0
var workspace
var session := preload("res://session.gd").new()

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

# Window sizes are physical pixels, half as large as they sound on a Retina screen.
func scale_window() -> float:
	var density := DisplayServer.screen_get_scale(get_window().current_screen)
	get_window().content_scale_factor = density
	get_window().min_size = Vector2i(Vector2(560, 360) * density)
	return density

const WINDOW_CONFIG := "user://window.cfg"
var last_size := Vector2i.ZERO

func remember_size() -> void:
	var window := get_window()
	if window.mode != Window.MODE_WINDOWED or window.size == last_size or last_size == Vector2i.ZERO:
		return
	last_size = window.size
	var config := ConfigFile.new()
	config.set_value("window", "size", Vector2(last_size) / window.content_scale_factor)
	config.save(WINDOW_CONFIG)

func _exit_tree() -> void:
	remember_size()
	if is_instance_valid(workspace):
		session.save(workspace)

# Restore the last windowed size in logical pixels, fitting smaller screens.
func fit_screen() -> void:
	var area := DisplayServer.screen_get_usable_rect(get_window().current_screen)
	var density := scale_window()
	if area.size.x <= 0:
		return
	var wanted := Vector2(1440, 900) * density
	var available := Vector2(area.size) * 0.9
	var config := ConfigFile.new()
	if config.load(WINDOW_CONFIG) == OK:
		var saved = config.get_value("window", "size", null)
		if saved is Vector2 and saved.is_finite() and saved.x >= 560 and saved.y >= 360:
			wanted = saved * density
			var frame := get_window().get_size_with_decorations() - get_window().size
			available = Vector2(area.size - frame)
	var room := available / wanted
	var extent := Vector2i((wanted * minf(1, minf(room.x, room.y))).round())
	get_window().size = extent
	last_size = get_window().size
	get_window().position = area.position + (area.size - extent) / 2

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
	fit_screen()
	get_window().dpi_changed.connect(scale_window)
	workspace = preload('res://workspace.gd').new()
	workspace.snapshot = data
	workspace.themes.restore("user://theme.json")
	workspace.appearance.restore("user://")
	add_child(workspace)
	session.restore(workspace, "user://session-%s.cfg" % data.root.sha256_text())
	await RenderingServer.frame_post_draw
	if not owns_window():
		get_tree().quit(1)
		return
	write_local("ack", token)
	set_process(true)

func _process(delta: float) -> void:
	tick += delta
	if tick < 0.25:
		return
	tick = 0
	if not owns_window():
		get_tree().quit()
		return
	remember_size()
	session.save(workspace)
	write_local("pulse", str(int(Time.get_unix_time_from_system() * 1000)))
	var request := read_local("focus")
	if request != last_request and request.begins_with(token + "\n"):
		last_request = request
		if get_window().mode == Window.MODE_MINIMIZED:
			get_window().mode = Window.MODE_WINDOWED
		get_window().grab_focus()
		write_local("ack", request.get_slice("\n", 1))
