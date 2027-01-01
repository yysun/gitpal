# Drive the picker callbacks and real reader with disposable preferences.
extends SceneTree

const Workspace = preload("res://workspace.gd")
var w = Workspace.new()
var args := OS.get_cmdline_user_args()
var folder := args[2].replace("\\","/")
var pref := folder.path_join("saved.json")
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok, reason):
	if not ok:
		failures += 1
		push_error(reason)

func press(caption):
	for option in w.options.find_children("*","Button",true,false):
		if option is Button and caption in option.text:
			option.pressed.emit()
			return
	check(false,"Missing "+caption)

func picker():
	w.theme_menu()
	press("Import VS Code")
	var dialog = w.get_child(-1)
	dialog.hide()
	return dialog

func select(file):
	picker().file_selected.emit(folder.path_join(file))
	while w.worker.is_started():
		await process_frame

func restart():
	w.queue_free()
	await process_frame
	w = Workspace.new()
	w.themes.restore(pref)
	root.add_child(w)

func run():
	root.size = Vector2i(1280,800)
	w.snapshot.node = args[0]
	w.snapshot.helper = args[1]
	w.snapshot.branches = ["main"]
	var legacy := FileAccess.open(pref,FileAccess.WRITE)
	legacy.store_string('{"version":1,"name":"GitPal Light","colors":{}}')
	legacy.close()
	w.themes.restore(pref)
	root.add_child(w)
	check(w.themes.current == "GitPal Original","Retired preset")
	w.theme_menu()
	var choices := []
	for option in w.options.find_children("*","Button",true,false):
		if option is Button:
			choices.append(option.text)
	check(choices == ["✓  GitPal Original","Import VS Code theme…","Cancel"],"One built-in")
	var before := FileAccess.get_file_as_string(pref)
	w.data.trees = [{"current":true,"name":"root","branch":"main","path":"root"}]
	var dialog = picker()
	dialog.canceled.emit()
	dialog.file_selected.emit(folder.path_join("night.jsonc"))
	check(not w.worker.is_started() and FileAccess.get_file_as_string(pref) == before and w.dialog.visible,"Cancel")
	await select("night.jsonc")
	check(w.themes.current == "night" and w.palette.EDITOR_BACKGROUND == Color("#121314"),"Child")
	w.history_picker(0)
	check(w.history_menu.card.get_theme_stylebox("panel").bg_color == Color("#181920"),"Inherited menu")
	w.close_history_menu()
	var panel = w.panels[1]
	w.source.switch(true)
	w.source.message.text = "Keep draft"
	panel.set_viewer_font("",17)
	w.data.receive(w.data.request(w.data.entry("note.txt","Diff")),"@@ review\n-old\n+new\n context\n")
	panel.refresh()
	await process_frame
	panel.editor.select(2,1,2,3)
	await select("day.json")
	check(w.themes.current == "GitPal Original (VS Code)" and w.palette.EDITOR_BACKGROUND == Color.WHITE,"Light")
	check(panel.editor.get_selected_text() == "ne" and panel.text_size == 17 and w.source.message.text == "Keep draft","State")
	var saved := FileAccess.get_file_as_string(pref)
	check("unknown" not in saved and "day.json" not in saved,"Known colors only")
	for file in ["invalid.json","unsupported.json","unsafe.json","night.jsonc"]:
		if file == "night.jsonc":
			w.themes.path = folder.path_join("absent/saved.json")
		await select(file)
		check(w.dialog.visible and w.options.get_child(-2) is TextEdit,"Error for "+file)
		check(w.themes.current == "GitPal Original (VS Code)" and FileAccess.get_file_as_string(pref) == saved,"Retained "+file)
	DirAccess.remove_absolute(folder.path_join("day.json"))
	await restart()
	check(w.themes.current == "GitPal Original (VS Code)" and w.palette.EDITOR_BACKGROUND == Color.WHITE,"Restart")
	w.theme_menu()
	press("Restore default")
	await restart()
	check(w.themes.current == "GitPal Original","Reset")
	if failures == 0:
		print("Theme import passed")
	quit(failures)
