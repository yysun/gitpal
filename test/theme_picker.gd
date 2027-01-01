# Exercise real discovery, pointer preview and dismissal with disposable settings.
extends SceneTree

var w = preload("res://workspace.gd").new()
var args := OS.get_cmdline_user_args()
var saved := args[2].path_join("preference.json")
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok, reason):
	if not ok:
		push_error(reason)
		failures += 1

func filter_rows(text):
	var search = w.theme_picker.search
	search.text = text
	search.text_changed.emit(text)
	await process_frame
	await process_frame

func open_list():
	w.theme_menu()
	while w.theme_scan.is_started():
		await process_frame
	await filter_rows("fiXTure")
	var list = w.theme_picker.list
	check(list.item_count == 2 and list.get_item_icon(0) == null,"Text-only themes")
	check(w.dialog.size.y <= root.size.y,"Fits minimum size")

func pointer(index, click := false):
	var list = w.theme_picker.list
	var local = list.global_position+list.get_item_rect(index).get_center()-Vector2(w.settings.size_2d_override)/2
	var point = w.settings.plane.to_global(Vector3(local.x,-local.y,0)*w.settings.unit)
	var view = w.orbit.camera.to_local(point)
	var position = w.orbit.center()+Vector2(view.x,-view.y)*w.orbit.RADIUS*w.orbit.pose.y/-view.z
	var motion := InputEventMouseMotion.new()
	motion.position = position
	motion.relative = Vector2.ONE
	root.push_input(motion,true)
	if click:
		click_at(position)

func click_at(position):
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = position
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func run():
	root.size = Vector2i(560,360)
	w.snapshot.node = args[0]
	w.snapshot.helper = args[1]
	w.themes.restore(saved)
	root.add_child(w)
	w.source.switch(true)
	w.source.message.text = "Keep me"
	var panel = w.panels[1]
	w.data.receive(w.data.request(w.data.entry("note.txt","Diff")),"@@ review\n-old\n+new\n context\n")
	panel.refresh()
	await process_frame
	panel.editor.select(2,1,2,3)
	var original = w.palette
	w.theme_menu()
	w.escape()
	await open_list()
	pointer(0)
	check(w.palette.EDITOR_BACKGROUND == Color.WHITE and w.source.palette == w.palette,"Preview day")
	check(not FileAccess.file_exists(saved),"No save on hover")
	pointer(1)
	check(w.palette.EDITOR_BACKGROUND == Color("#123"),"Preview night")
	var escape := InputEventKey.new()
	escape.keycode = KEY_ESCAPE
	escape.pressed = true
	root.push_input(escape,true)
	check(w.palette == original and not w.dialog.visible,"Escape")
	await open_list()
	pointer(1)
	click_at(Vector2(5,5))
	check(w.palette == original and not w.dialog.visible,"Outside")
	await open_list()
	pointer(0)
	w.pick_theme()
	var dialog = w.get_child(-1)
	dialog.hide()
	dialog.canceled.emit()
	check(w.palette == original and w.dialog.visible,"Manual picker")
	pointer(1)
	w.options.get_child(-1).get_child(-1).pressed.emit()
	check(w.palette == original and not w.dialog.visible,"Cancel")
	await open_list()
	pointer(1)
	await filter_rows("FixtureDay")
	check(w.palette == original and w.theme_picker.list.item_count == 1,"Filter clears preview")
	pointer(0,true)
	await process_frame
	check(w.themes.current == "FixtureDay" and w.palette.EDITOR_BACKGROUND == Color.WHITE,"Save clicked row")
	check(panel.editor.get_selected_text() == "ne" and w.source.message.text == "Keep me","Open work")
	var before := FileAccess.get_file_as_string(saved)
	await open_list()
	pointer(1)
	check(w.theme_picker.list.get_item_text(0) == "✓  FixtureDay" and w.themes.current == "FixtureDay","Saved indicator during hover")
	w.themes.path = saved.path_join("missing")
	pointer(1,true)
	check(w.dialog.visible and w.theme_picker == null and w.palette.EDITOR_BACKGROUND == Color.WHITE,"Save failure")
	check(FileAccess.get_file_as_string(saved) == before,"Previous preference unchanged")
	OS.set_environment("VSCODE_EXTENSIONS",saved.path_join("absent"))
	w.themes.restore(saved)
	check(w.themes.current == "FixtureDay" and w.palette.EDITOR_BACKGROUND == Color.WHITE,"Restore without extension")
	w.theme_menu()
	w.options.get_child(0).pressed.emit()
	check(w.themes.current == "GitPal Original" and w.palette == original,"Reset")
	while w.theme_scan.is_started():
		await process_frame
	check(not w.dialog.visible,"No late reopen")
	w.snapshot.erase("node")
	w.theme_menu()
	check(w.theme_picker.status.visible and not w.theme_picker.search.visible,"Unavailable discovery")
	if failures == 0:
		print("Theme picker passed")
	quit(failures)
