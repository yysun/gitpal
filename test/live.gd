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

func until(condition, reason):
	var deadline = Time.get_ticks_msec() + 7500
	while not condition.call():
		check(Time.get_ticks_msec() < deadline,reason)
		await process_frame

func write(path, body):
	var stream = FileAccess.open(config.a.path_join(path),FileAccess.WRITE)
	stream.store_string(body)
	stream.close()

func git(args):
	check(OS.execute(config.snapshot.git,["-C",config.a,"-c","user.name=Tester",
		"-c","user.email=test@example.org","-c","commit.gpgsign=false"] + args) == 0,str(args))

func watch_changes():
	var body = "text\n".repeat(200)
	write(config.path,body)
	for i in 25:
		write("item%02d" % i,"x")
	await until(func(): return w.data.files().size() == 26,"native additions")
	w.panels[0].expanded.append("keep")
	w.panels[0].scroll(4*w.panels[0].ROW)
	w.open(config.path,"File")
	await loaded()
	var editor = w.panels[1].editor
	editor.select(41,0,41,3)
	editor.scroll_vertical = 40
	var pose = w.orbit.target.duplicate()
	var history = w.back.duplicate()
	write("000","x")
	write(config.path,body+"updated")
	await until(func(): return editor.text.ends_with("updated"),"same status edit")
	check(editor.scroll_vertical == 40 and editor.get_selected_text() == "tex","editor position")
	check(w.back == history and w.orbit.target == pose and w.panels[0].expanded.has("keep"),"view state")
	check(w.panels[0].offset == 5*w.panels[0].ROW,"list anchor")
	check(DirAccess.remove_absolute(config.a.path_join(config.path)) == OK,"delete")
	await until(func(): return editor.text.contains("Missing file"),"missing preview")
	w.menu()
	write(config.path,"restored")
	await create_timer(1.2).timeout
	check(w.dialog.visible and editor.text.contains("Missing file"),"dialog preserved")
	w.dialog.hide()
	await until(func(): return editor.text == "restored","recreated preview")
	w.previous()
	git(["add","--",config.path])
	await until(func(): return w.data.codes.get(config.path) == "M.","staged change")
	w.select_revision(0)
	await loaded()
	w.open(config.path,"Diff")
	await loaded()
	var patch = editor.text
	var oid = w.data.commits[0].oid
	git(["add","--","000"])
	await until(func(): return w.snapshot.status.contains("A.  000"),"stage during patch")
	check(editor.text == patch and not w.data.codes.has("000"),"commit changes stay pinned")
	git(["commit","-m","Second"])
	await until(func(): return w.data.commits.size() == 2,"new head")
	check(w.data.revision == 1 and editor.text == patch and w.data.codes[config.path] == "A","pinned patch")
	git(["switch","--orphan","empty"])
	await until(func(): return root.title.contains("empty") and w.data.commits.is_empty(),"branch")
	check(editor.text == patch and w.data.pinned_oid == oid,"off-log patch")
	w.previous()
	w.open(config.path,"Diff")
	await loaded()
	check(editor.text == patch and patch.contains("+original"),"reopen pinned patch")
	var meta = config.a.path_join(".git")
	check(DirAccess.rename_absolute(meta,meta+".hidden") == OK,"hide git")
	await until(func(): return w.background.is_started(),"failure read")
	await until(func(): return not w.background.is_started(),"failure handled")
	check(not w.dialog.visible and editor.text == patch,"quiet failure")
	check(DirAccess.rename_absolute(meta+".hidden",meta) == OK,"restore git")
	git(["switch","main"])
	await until(func(): return w.data.commits.size() == 2,"retry")
	# A retry can observe the checkout before its trailing notification arrives.
	await until(func(): return w.cooldown <= 0 and not w.background.is_started() and not w.dirty,"settle after checkout")
	var idle_start = Time.get_ticks_msec()
	while Time.get_ticks_msec() - idle_start < 1300:
		check(not w.background.is_started() and not w.dirty,"idle")
		await process_frame
	check(w.backup > 290,"five minute idle interval")
	w.set_process(false)
	w.watch_repo(0,true)
	write("minimized","x")
	w.watch_repo(310,true)
	check(w.watcher.is_empty() and not w.background.is_started(),"suspended while minimized")
	w.set_process(true)
	await until(func(): return w.data.files().has("minimized"),"restore catches up")
	w.menu()
	write("backup","x")
	await until(func(): return w.dirty,"notification before simulated loss")
	w.dirty = false
	w.dialog.hide()
	await create_timer(0.4).timeout
	check(not w.background.is_started() and not w.data.files().has("backup"),"signal dropped")
	w.backup = 0
	await until(func(): return w.data.files().has("backup"),"backup scan")
	write("again","x")
	await until(func(): return w.background.is_started(),"read before switch")
	w.read_repo("inspect",config.b)
	await loaded()
	write("only-a","x")
	FileAccess.open(config.b.path_join("only-b"),FileAccess.WRITE).close()
	await until(func(): return w.data.files().has("only-b"),"new watcher")
	check(not w.data.files().has("only-a") and root.title.contains(config.b),"switch isolation")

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
	await watch_changes()
	print("PASS live repositories")
	quit()
