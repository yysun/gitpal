# Exercise the real packaged reader against disposable Git worktrees.
extends SceneTree

var w = preload("res://workspace.gd").new()
var config

func _initialize():
	call_deferred("run")

func check(condition,reason):
	if not condition:
		push_error(reason)
		quit(1)
		assert(false,reason)

func loaded():
	while w.worker.is_started():
		await process_frame
	await process_frame

func run():
	root.size = Vector2i(1000,650)
	config = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	w.snapshot = config.snapshot
	root.add_child(w)
	await process_frame
	check(w.dialog.visible and w.data.files().is_empty(),"startup chooser")
	w.read_repo("inspect",config.a)
	await loaded()
	check(w.data.subject(0) == "Initial" and w.data.codes[config.path] == ".M","real status")
	w.search()
	w.query.text = "é.txt"
	w.find_matches(w.query.text)
	check(w.results.item_count == 1,"search")
	w.choose(0)
	await loaded()
	check(w.panels[1].editor.text == "modified","read file")
	w.previous()
	w.select_revision(0)
	await loaded()
	check(w.data.codes[config.path] == "A","initial changes")
	w.open(config.path,"Diff")
	await loaded()
	check(w.data.lines.contains("+original"),"initial patch")
	var long_file = FileAccess.open(config.a.path_join(config.path),FileAccess.WRITE)
	long_file.store_string("text\n".repeat(200))
	long_file.close()
	w.open(config.path,"File")
	await loaded()
	w.panels[1].editor.scroll_vertical = 40
	w.open(config.path,"Diff")
	await loaded()
	w.previous()
	await loaded()
	check(w.panels[1].editor.scroll_vertical == 40,"restore file position")
	w.previous()
	await loaded()
	w.switch_tree()
	w.pick(false)
	var picker = w.get_child(-1)
	picker.hide()
	picker.canceled.emit()
	await process_frame
	check(w.dialog.visible and w.data.mode == "Diff","cancel")
	w.read_repo("inspect",config.base)
	await loaded()
	check(w.dialog.visible and w.data.lines.contains("+original"),"failed switch")
	w.read_repo("scan",config.base)
	await loaded()
	var list = w.options.get_child(-2)
	check(list.item_count == 2,"scan")
	list.item_selected.emit(0 if list.get_item_text(0) == config.b else 1)
	await loaded()
	check(root.title.contains(config.b) and w.data.commits.is_empty() and w.data.files()==["new.txt"],"B")
	check(w.query.text.is_empty() and w.back.is_empty() and w.data.file.is_empty(),"reset")
	var file = FileAccess.open(config.b.path_join("extra"),FileAccess.WRITE)
	file.close()
	w.read_repo("inspect",w.snapshot.root)
	await loaded()
	check(w.data.files().has("extra"),"refresh")
	w.switch_tree()
	w.options.get_child(-2).item_selected.emit(1)
	await loaded()
	check(w.data.subject(0) == "Initial","recent")
	print("PASS live repositories")
	quit()
