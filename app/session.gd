# One session per launch folder, independent of the repository currently shown.
extends RefCounted

var path: String
var previous := {}

func save(workspace) -> void:
	var orbit = workspace.orbit
	if path.is_empty() or workspace.worker.is_started() or orbit.carried >= 0 or orbit.held:
		return
	var state := {
		"root": workspace.snapshot.root,
		"auto_fetch": workspace.auto_fetch,
		"viewer_family": workspace.panels[1].viewer_family,
		"viewer_size": workspace.panels[1].text_size,
		"place": orbit.place,
		"camera": orbit.target,
		"before_fill": workspace.restore if orbit.target.fill else {}
	}
	if state == previous:
		return
	var config := ConfigFile.new()
	config.set_value("session", "state", state)
	if config.save(path) == OK:
		previous = state.duplicate(true)

func valid_view(view) -> bool:
	if not view is Dictionary or not view.get("panel") is int or view.panel not in [-1,0,1,2]:
		return false
	if not view.get("fill") is bool or (view.fill and view.panel < 0):
		return false
	if not view.get("zoom") is float or not (view.zoom >= 0.72 and view.zoom <= 2.4):
		return false
	for key in ["turn","anchor","offset"]:
		if not view.get(key) is Vector2 or not view[key].is_finite():
			return false
	return true

func restore(workspace, file: String) -> void:
	path = file
	var config := ConfigFile.new()
	if config.load(path) != OK:
		return
	var state = config.get_value("session", "state", null)
	if not state is Dictionary:
		return
	workspace.auto_fetch = state.get("auto_fetch",true) != false
	var family = state.get("viewer_family","")
	var pixels = state.get("viewer_size",workspace.panels[1].BASE_TEXT_SIZE)
	if family is String and (pixels is int or pixels is float) and is_finite(pixels):
		workspace.panels[1].set_viewer_font(family,pixels)
	var orbit = workspace.orbit
	var order = state.get("place")
	if order is Array and order.size() == 3 and order.has(0) and order.has(1) and order.has(2):
		orbit.place = order
	var camera = state.get("camera")
	if valid_view(camera):
		var before = state.get("before_fill")
		workspace.restore = before if valid_view(before) and not before.fill else orbit.view(-1)
		orbit.go(camera)
		orbit.finish()
	orbit.sharpen()
	var root = state.get("root")
	if root is String and root != workspace.snapshot.root and root.is_absolute_path() and DirAccess.dir_exists_absolute(root):
		workspace.read_tree(root)
