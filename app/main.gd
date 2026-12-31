# Host the read-only workspace. Acknowledge the first rendered frame and later focus requests.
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
	var workspace = preload('res://workspace.gd').new()
	workspace.snapshot = data
	add_child(workspace)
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
	write_local("pulse", str(int(Time.get_unix_time_from_system() * 1000)))
	var request := read_local("focus")
	if request != last_request and request.begins_with(token + "\n"):
		last_request = request
		if get_window().mode == Window.MODE_MINIMIZED:
			get_window().mode = Window.MODE_WINDOWED
		get_window().grab_focus()
		write_local("ack", request.get_slice("\n", 1))
