# Run with Godot --headless --path app --script ../test/session.gd.
extends SceneTree

class Viewer extends "res://workspace.gd":
	var requested := ""
	func read_tree(path):
		requested = path

func _initialize():
	call_deferred("run")

func run():
	root.size = Vector2i(1440,950)
	var file := "user://test-session-%s.cfg" % OS.get_process_id()
	var session := preload("res://session.gd").new()
	var viewer := Viewer.new()
	root.add_child(viewer)
	var orbit = viewer.orbit
	var repo := ProjectSettings.globalize_path("res://")
	viewer.snapshot.root = repo
	session.restore(viewer,file)
	orbit.drop([2,0,1])
	var before = orbit.view(2,1.25)
	orbit.go(before)
	viewer.expand(2)
	var camera = orbit.view(2,1.5,Vector2(0.3,0.7),true)
	camera.offset = Vector2(12,-30)
	camera.turn = Vector2(0.1,-0.2)
	orbit.go(camera)
	var panel = viewer.panels[1]
	viewer.viewer_font()
	viewer.options.get_child(-2).get_line_edit().text = "15"
	viewer.options.get_child(-1).get_child(-1).pressed.emit()
	if panel.editor.get_theme_font_size("font_size") != 15:
		push_error("Viewer font dialog failed")
		quit(1)
		return
	panel.set_viewer_font("Consolas",17.25)
	viewer.auto_fetch = false
	session.save(viewer)
	panel.set_viewer_font("",12)
	viewer.auto_fetch = true
	viewer.snapshot.root = "other"
	viewer.restore = {}
	orbit.drop([0,1,2])
	orbit.go(orbit.view(-1))
	session.restore(viewer,file)
	DirAccess.remove_absolute(ProjectSettings.globalize_path(file))
	var face = panel.editor.get_theme_font("font")
	if (panel.text_size != 17.25 or panel.editor.get_theme_font_size("font_size") != 17
		or face.font_names[0] != "Consolas" or panel.preview.get_theme_font("mono_font") != face
		or panel.preview.get_theme_font_size("normal_font_size") <= panel.preview_sizes.normal_font_size):
		push_error("Failed to restore viewer font and Markdown zoom")
		quit(1)
		return
	if viewer.auto_fetch or viewer.requested != repo or orbit.place != [2,0,1] or orbit.stable != camera:
		push_error("Failed to restore repository, panel order or camera")
		quit(1)
		return
	viewer.shrink()
	if orbit.target != before:
		push_error("Failed to restore view before full width")
		quit(1)
		return
	print("Session round trip passed")
	quit()
