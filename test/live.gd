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
	for i in 35:
		write("item%02d" % i,"x")
	await until(func(): return w.data.files().size() == 36,"native additions")
	w.panels[0].expanded.append("keep")
	w.panels[0].scroll(4*w.panels[0].ROW)
	w.open(config.path,"File")
	await loaded()
	var editor = w.panels[1].editor
	editor.select(41,0,41,3)
	editor.scroll_vertical = 40
	var pose = w.orbit.target.duplicate()
	var opened = w.data.content
	write("000","x")
	write(config.path,body+"updated")
	await until(func(): return editor.text.ends_with("updated"),"same status edit")
	check(editor.scroll_vertical == 40 and editor.get_selected_text() == "tex","editor position")
	check(w.data.content == opened and w.orbit.target == pose and w.panels[0].expanded.has("keep"),"view state")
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
	var tip = w.snapshot.head
	git(["switch","--orphan","empty"])
	await until(func(): return root.title.contains("empty") and w.data.commits.size() == 2,"orphan keeps other branches")
	check(w.data.head == -1 and w.jump.disabled and w.data.revision == 1,"no HEAD yet")
	git(["branch","-D","main"])
	await until(func(): return w.data.commits.is_empty(),"branch")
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
	git(["branch","main",tip])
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

# Import n empty-tree commits in one Git process.
func busy(branch, n, from, later = 5):
	var body = ""
	for i in n:
		body += "commit refs/heads/%s\ncommitter T <t@example.org> %d +0000\ndata 4\nbusy\n" % [branch,int(Time.get_unix_time_from_system())+i+later]
		if i == 0:
			body += "from %s\n" % from
		body += "\n"
	var script = "require('child_process').execFileSync(process.argv[1],['-C',process.argv[2],'fast-import','--quiet','--force'],{input:Buffer.from(process.argv[3],'base64')})"
	check(OS.execute(config.snapshot.node,["-e",script,config.snapshot.git,config.a,Marshalls.utf8_to_base64(body)]) == 0,"import "+branch)

func tips():
	return w.data.commits.filter(func(c): return not c.refs.is_empty()).map(func(c): return c.refs[0].name)

func head_visible():
	var graph = w.panels[1]
	var y = graph.TOP + graph.rows.find(w.data.head)*graph.ROW - graph.offset
	return y >= graph.TOP and y+graph.ROW <= graph.size.y-12

func graph_rows():
	var graph = w.panels[1]
	w.read_repo("inspect",config.a)
	await loaded()
	check(graph.rows[0] == -1 and w.data.working == w.snapshot.working.size() and w.data.working > 0,"working tree row")
	check(graph.offset == 0 and w.data.head == 0,"HEAD fits at launch")
	var main = w.snapshot.head
	w.activate(1,Vector2(100,graph.TOP+graph.ROW+5),false)
	await loaded()
	check(w.data.revision == 0 and w.data.subject(-1).begins_with(str(w.snapshot.working.size())),"count beside a commit")
	w.activate(1,Vector2(100,graph.TOP+5),false)
	check(w.data.revision == -1 and w.data.codes.size() == w.snapshot.working.size(),"row returns to working tree")
	# At full width a commit leads to its changes once they are read, and Back to the graph.
	w.expand(1)
	w.activate(1,Vector2(200,graph.TOP+graph.ROW+5),false)
	await loaded()
	check(w.data.revision == 0 and w.filled(2),"commit opens Changes")
	w.open(w.data.changes()[0],"Diff")
	await loaded()
	check(w.filled(1),"diff at full width")
	w.previous()
	check(w.filled(2) and w.data.mode == "Graph","Back to Changes")
	w.previous()
	check(w.filled(1),"Back to the graph")
	w.activate(1,Vector2(200,graph.TOP+5),false)
	check(w.data.revision == -1 and w.filled(2),"working tree opens Changes")
	w.focus(-1)
	# Back keeps the place in Changes.
	for i in 30:
		write("many%02d" % i,"x")
	await until(func(): return w.data.codes.has("many29"),"more changes")
	w.panels[2].scroll(3*graph.ROW)
	w.open("many00","File")
	await loaded()
	w.previous()
	check(w.panels[2].offset == 3*graph.ROW and w.data.revision == -1,"Changes position")
	w.select_revision(0)
	await loaded()
	w.search()
	w.find_matches("Working tree")
	w.choose(0)
	check(w.data.revision == -1 and w.data.codes.has("many00"),"search working tree")
	busy("feature/long-name",40,main)
	await until(func(): return "feature/long-name" in tips(),"branch appears")
	check(graph.offset == 0 and w.snapshot.head == main and root.title.contains(main.left(10)),"refresh keeps the view")
	w.find_matches("feature/long")
	check(w.results.item_count == 1,"search by label")
	w.head()
	await loaded()
	check(graph.offset > 0 and head_visible(),"HEAD in view")
	w.read_repo("inspect",config.a)
	await loaded()
	check(graph.offset > 0 and head_visible(),"HEAD in view at launch")
	# The branch owning the top row disappears while a patch is open.
	busy("doomed",3,main,1000)
	await until(func(): return "doomed" in tips(),"doomed")
	w.select_revision(w.data.head)
	await loaded()
	graph.scroll(graph.ROW+7-graph.offset)
	var next = w.data.commits[3].oid
	w.open(w.data.changes()[0],"Diff")
	await loaded()
	var patch = w.panels[1].editor.text
	git(["branch","-D","doomed"])
	await until(func(): return not "doomed" in tips(),"deleted")
	check(w.data.oid(graph.rows[floori(graph.offset/graph.ROW)]) == next and int(graph.offset)%graph.ROW == 7,"next surviving row")
	busy("flood",230,main,2000)
	await until(func(): return "flood" in tips(),"flood")
	check(w.data.head >= 0 and w.data.commits[w.data.head].oid == main,"HEAD past the limit")
	check(w.data.commits[w.data.revision].oid == main and w.panels[1].editor.text == patch,"pinned past the limit")
	w.previous()
	check(w.data.mode == "Graph" and w.data.commits[w.data.revision].oid == main,"Back")
	# A partly scrolled working tree row stays put.
	graph.scroll(9-graph.offset)
	write("nudge","x")
	await until(func(): return w.data.files().has("nudge"),"nudge")
	check(graph.offset == 9,"working tree row anchor")
	var picker = func(which):
		w.activate(1,graph.picker_rect(which).get_center(),false)
		return w.history_menu.list.get_root()
	check(picker.call(1).get_child_count() == 1,"one worktree")
	w.escape()
	git(["worktree","add","-b","linked",config.base.path_join("linked tree")])
	await until(func(): return w.data.trees.size() == 2,"worktree appears")
	check(graph.offset == 9 and graph.rows[0] == -1,"pickers keep the view")
	var menu = picker.call(1)
	check(menu.get_child_count() == 2 and menu.get_child(1).get_text(2) == "linked","two worktrees")
	var branch_count: int = w.snapshot.branches.size()
	check(branch_count > 1 and graph.totals(10000).ends_with("  ·  %d branches  ·  2 worktrees" % branch_count),"branch and worktree totals")
	check(graph.totals(0) == graph.counted(w.data.commits.size(),"commit"),"narrow header keeps the commit count")
	var arrow := InputEventKey.new()
	arrow.pressed = true
	arrow.keycode = KEY_DOWN
	w._input(arrow)
	check(w.history_menu.list.get_selected() == menu.get_child(1) and menu.get_child(0).get_text(0) == "✓","cursor moves independently of current worktree")
	arrow.keycode = KEY_UP
	w._input(arrow)
	check(w.history_menu.list.get_selected() == menu.get_child(0),"return to current worktree")
	w.history_menu.list.item_activated.emit()
	check(not w.worker.is_started(),"current worktree does nothing")
	var label = func(name): return w.data.commits.find_custom(func(c): return c.refs.any(func(ref): return ref.name == name))
	var at_main = w.data.badges(label.call("main"))
	check(at_main[0].name == "main" and at_main[0].current and at_main.filter(func(b): return b.name == "linked" and not b.current).size() == 1,"one label for each worktree")
	check(at_main.all(func(b): return b.kind != "worktree"),"no folder names beside branches")
	check(w.data.in_head(w.data.head) and not w.data.in_head(label.call("flood")),"commits of another branch step back")
	w.focus(1)
	var pose = w.orbit.target.duplicate()
	w.activate(1,graph.picker_rect(1).get_center(),true)
	check(not w.history_menu,"second press of a double-click")
	var entries = picker.call(1)
	await process_frame
	await process_frame
	var popup = w.history_menu
	var row_rect = popup.list.get_item_area_rect(entries.get_child(1))
	var local = popup.list.global_position+Vector2(60,row_rect.get_center().y)
	var diff = local-popup.plane.mesh.size/2
	var world = popup.plane.to_global(Vector3(diff.x,-diff.y,0))
	var seen = w.orbit.camera.basis.inverse()*(world-w.orbit.camera.position)
	var mouse = InputEventMouseButton.new()
	mouse.button_index = MOUSE_BUTTON_LEFT
	mouse.pressed = true
	mouse.position = w.orbit.center()+Vector2(seen.x,-seen.y)*w.orbit.RADIUS*w.orbit.pose.y/-seen.z
	w._input(mouse)
	check(not w.history_menu,"click projected onto worktree menu")
	await loaded()
	check(w.snapshot.root.ends_with("linked tree") and w.data.working == 0 and w.data.trees[1].current,"picker opens worktree")
	check(w.orbit.target == pose,"picker keeps the framing")
	var choose_branch = func(branch):
		var list = picker.call(0)
		for row in list.get_children():
			if row.get_metadata(0) == branch:
				if branch == "main":
					check(row.get_text(2) == "↗" and row.get_text_alignment(2) == HORIZONTAL_ALIGNMENT_RIGHT,"right-aligned worktree icon")
					check(row.get_tooltip_text(2) == "Open existing worktree\n"+w.data.trees[0].name,"worktree action and destination")
				else:
					check(row.get_text(2) == "" and row.get_tooltip_text(2) == branch,"unoccupied branch")
				row.select(0)
				w.history_menu.list.item_activated.emit()
				return
		check(false,"missing "+branch)
	choose_branch.call("main")
	await loaded()
	check(w.snapshot.root == config.a and w.data.trees[0].current,"back to the first worktree")
	git(["branch","topic/test"])
	await until(func(): return w.snapshot.branches.has("topic/test"),"new local branch")
	choose_branch.call("topic/test")
	await until(func(): return not w.source.busy(),"branch switch")
	await loaded()
	check(w.data.branch.begins_with("topic/test · ") and w.data.revision == w.data.head,"switch and select HEAD")
	check(w.snapshot.root == config.a and w.data.files().has("nudge"),"switch preserves local edits")
	var trees = w.data.trees
	w.data.trees = range(30).map(func(i): return {"name":"worktree number %d" % i,"path":trees[mini(i,1)].path,"current":i == 29})
	check(picker.call(1).get_child_count() == 30,"all worktrees")
	await process_frame
	await process_frame
	check(w.history_menu.list.get_scroll().y > 0,"active worktree scrolled into view")
	w.escape()
	w.data.trees = trees

func remote_actions():
	var remote = config.base.path_join("remote.git")
	git(["init","--bare",remote])
	git(["remote","add","origin",remote])
	git(["push","-u","origin","main:published"])
	git(["update-ref","-d","refs/remotes/origin/published"])
	w.read_repo("inspect",config.a)
	await loaded()
	await until(func(): return w.snapshot.tracking != null and not w.source.busy(),"fetch on open")
	check(w.data.remote_action == "Fetch" and not w.dialog.visible,"quiet initial fetch")
	check(w.next_fetch-Time.get_ticks_msec() > 165000 and w.FETCH_INTERVAL_MS == 180000,"three minutes")
	var graph = w.panels[1]
	var press = func(): w.activate(1,graph.picker_rect(graph.REMOTE).get_center(),false)
	git(["commit","--allow-empty","-m","Local"])
	await until(func(): return w.data.remote_action == "Push","ahead shows Push")
	check(w.quick_actions.get_child(0).text == "Push 1","header push")
	await process_frame
	check(not w.loop_actions.visible and w.reminder_offset == 0.0,"actions fit without scrolling")
	check(w.quick_actions.position.x == 6,"reminders align left")
	var glow = w.quick_actions.get_child(0).get_theme_stylebox("normal")
	w.orbit.reduced = true
	w.layout_reminders(0.8)
	check(glow.shadow_color.is_equal_approx(Color("61edff",0.46)),"reduced motion keeps steady cyan")
	w.orbit.reduced = false
	w.layout_reminders(0.8)
	check(glow.shadow_color.a > 0.6,"cyan halo pulses")
	w.menu()
	for option in w.options.get_children():
		if option is Button and option.text == "Reminders…":
			option.pressed.emit()
			break
	check(w.dialog.visible,"open reminders")
	w.dismiss_reminder(w.reminders[0])
	check(w.quick_actions.get_child_count() == 0 and w.reminders.is_empty(),"dismiss removes quick action")
	w.options.get_child(-1).get_child(0).pressed.emit()
	w.dialog.hide()
	w.quick_actions.get_child(0).pressed.emit()
	check(w.dialog.visible and not w.source.busy(),"quick push asks first")
	w.options.get_child(-1).get_child(0).pressed.emit()
	press.call()
	check(w.dialog.visible and not w.source.busy(),"push waits for confirmation")
	w.options.get_child(-1).get_child(-1).pressed.emit()
	await until(func(): return not w.source.busy(),"push completes")
	check(w.reminders.is_empty() and w.quick_actions.get_child_count() == 0,"push clears reminders")
	check(not w.dialog.visible and w.data.remote_action == "Fetch","pushed confirmed branch")
	var linked = config.base.path_join("finished")
	# A branch without a commit in its log counts as new, not finished.
	git(["branch","done"])
	git(["update-ref","-m","commit: Work","refs/heads/done","HEAD~1"])
	git(["push","-u","origin","done"])
	git(["worktree","add",linked,"done"])
	await until(func(): return not w.reminders.is_empty(),"merged worktree appears")
	check(w.quick_actions.get_child(0).text == "Remove finished","worktree shortcut")
	await process_frame
	var strip_size = w.reminder_strip.size
	w.reminder_strip.size.x = 70
	w.layout_reminders(0.03)
	check(w.loop_actions.visible and w.reminder_offset > 0.0,"overflow scrolls")
	w.reminder_offset = w.quick_actions.size.x+11.9
	w.layout_reminders(0.03)
	check(w.reminder_offset < 2.0,"overflow wraps")
	w.reminder_strip.size = strip_size
	w.layout_reminders(0.03)
	check(not w.loop_actions.visible and w.reminder_offset == 0.0,"wide header stops scrolling")
	w.quick_actions.get_child(0).pressed.emit()
	check(w.dialog.visible and not w.source.busy() and w.options.get_child(-2).text.contains("done"),"confirm both removals")
	w.options.get_child(-1).get_child(0).pressed.emit()
	check(DirAccess.dir_exists_absolute(linked),"cancel keeps worktree")
	w.quick_actions.get_child(0).pressed.emit()
	var also = w.options.get_child(-2)
	check(also is CheckBox and not also.button_pressed and also.text == "Also delete done on origin","remote branch stays by default")
	also.button_pressed = true
	w.options.get_child(-1).get_child(-1).pressed.emit()
	await until(func(): return not w.source.busy(),"cleanup completes")
	check(OS.execute(config.snapshot.git,["-C",remote,"rev-parse","--verify","--quiet","refs/heads/done"]) != 0,"remote branch deleted")
	check(not w.dialog.visible and w.reminders.is_empty() and not w.snapshot.branches.has("done"),"cleanup refresh")
	await remove_all_merged()
	git(["branch","incoming"])
	git(["switch","incoming"])
	git(["commit","--allow-empty","-m","Incoming"])
	git(["push","origin","incoming:published"])
	git(["switch","main"])
	git(["update-ref","refs/remotes/origin/published","main"])
	w.auto_fetch = false
	w.read_repo("inspect",config.a)
	await loaded()
	w.next_fetch = 0
	w.watch_repo(0,false)
	check(not w.source.busy() and w.data.remote_action == "Fetch","auto-fetch off")
	w.auto_fetch = true
	w.watch_repo(0,true)
	check(not w.source.busy(),"minimized")
	await until(func(): return w.data.remote_action == "Pull","timer refreshes counts")
	check(not w.dialog.visible and not w.source.blocked,"silent background fetch")
	press.call()
	await until(func(): return not w.source.busy(),"pull completes")
	await loaded()
	check(not w.dialog.visible and w.data.remote_action == "Fetch" and w.data.subject(w.data.head) == "Incoming","fast-forward")
	git(["reset","--soft","HEAD~1"])
	await until(func(): return w.data.remote_action == "Pull" and w.reminders.size() > 0 and w.reminders[0].action == "Pull","pull reminder")
	check(w.quick_actions.get_child(0).text == "Pull 1","header pull")
	w.quick_actions.get_child(0).pressed.emit()
	await until(func(): return not w.source.busy(),"reminder pull completes")
	await loaded()
	check(w.data.remote_action == "Fetch" and w.data.subject(w.data.head) == "Incoming","reminder pulls")
	git(["commit","--allow-empty","-m","Diverged"])
	git(["switch","incoming"])
	git(["commit","--allow-empty","-m","Other"])
	git(["push","origin","incoming:published"])
	git(["switch","main"])
	w.read_repo("inspect",config.a)
	await loaded()
	await until(func(): return not w.source.busy(),"refreshed divergence")
	check(w.data.remote_action == "Sync…","divergence")
	press.call()
	check(w.dialog.visible and not w.source.busy() and w.options.get_child(-1).get_child(-1).text == "Fetch","sync offers fetch")
	w.dialog.hide()
	check(w.data.codes[config.path] == ".M","preserve uncommitted edit")
	git(["remote","set-url","origin",config.base.path_join("missing.git")])
	w.next_fetch = 0
	await until(func(): return w.fetch_error != "","auto-fetch failure in menu")
	check(not w.dialog.visible and not w.source.blocked,"failure does not interrupt")
	w.menu()
	check(w.options.get_children().any(func(item): return item is Button and item.text == "Fetch"),"manual fetch available")
	w.dialog.hide()
	w.auto_fetch = false
	var loose = config.base.path_join("loose")
	git(["worktree","add","--detach",loose])
	git(["-C",loose,"commit","--allow-empty","-m","Loose"])
	var found = func(): return w.reminders.filter(func(item): return item.kind == "detachedTree")
	await until(func(): return found.call().size() == 1,"loose commit elsewhere appears")
	w.act_on_reminder(found.call()[0])
	await until(func(): return w.snapshot.root.ends_with("loose"),"reminder opens the worktree")
	check(w.reminders.any(func(item): return item.kind == "detached"),"the open worktree keeps the warning")

func remove_all_merged():
	# Opening a repository also fetches, which would get in the way of the steps below.
	w.auto_fetch = false
	var names = ["plain","cached","locked","kept"]
	var at = func(tree): return config.base.path_join("all "+tree)
	var exists = func(tree): return DirAccess.dir_exists_absolute(at.call(tree))
	for tree in names:
		git(["branch",tree])
		git(["update-ref","-m","commit: Work","refs/heads/"+tree,"HEAD~1"])
		git(["worktree","add",at.call(tree),tree])
	git(["config","core.excludesFile",config.base.path_join("ignore")])
	FileAccess.open(config.base.path_join("ignore"),FileAccess.WRITE).store_string("cache\n")
	FileAccess.open(at.call("cached").path_join("cache"),FileAccess.WRITE).store_string("x")
	w.read_repo("inspect",config.a)
	await loaded()
	await until(func(): return w.merged_trees().size() == 4,"merged worktrees appear")
	check(w.quick_actions.get_child(0).text == "Remove 4 merged worktrees","one shortcut for all")
	check(w.quick_actions.get_child(0).get_theme_color("font_color") == w.palette.BRANCH_ACCENT
		and w.quick_actions.get_child(1).get_theme_color("font_color") == w.palette.REMINDER_ACCENT,"its own color")
	w.dismiss_reminder(w.merged_trees().filter(func(item): return item.branch == "kept")[0])
	w.dialog.hide()
	# The watcher may still be reading the new worktrees. Shortcuts do nothing meanwhile.
	await until(func(): return not w.worker.is_started() and not w.source.busy(),"quiet before the removal")
	w.quick_actions.get_child(0).pressed.emit()
	var listed = w.options.get_child(-2).get_child(0).text
	check(listed.contains("plain") and listed.contains("cached") and not listed.contains("kept"),"lists what goes, without dismissed ones")
	w.options.get_child(-1).get_child(0).pressed.emit()
	check(not w.source.busy() and exists.call("plain"),"cancel keeps them all")
	w.quick_actions.get_child(0).pressed.emit()
	git(["worktree","lock",at.call("locked")])
	w.options.get_child(-1).get_child(-1).pressed.emit()
	await until(func(): return not w.source.busy(),"bulk cleanup completes")
	check(not exists.call("plain") and exists.call("cached") and exists.call("locked") and exists.call("kept"),"removes only what is safe")
	listed = w.options.get_child(-2).text
	check(w.dialog.visible and listed.contains("cache") and listed.contains("locked: Nothing was removed"),"one question, with the failure")
	w.options.get_child(-1).get_child(-1).pressed.emit()
	await until(func(): return not w.source.busy(),"ignored files confirmed")
	check(not exists.call("cached") and not w.dialog.visible and not w.source.blocked,"confirmed worktree removed")
	check(not w.snapshot.branches.has("plain") and not w.snapshot.branches.has("cached") and w.snapshot.branches.has("locked"),"branches follow")
	git(["worktree","unlock",at.call("locked")])
	for tree in ["locked","kept"]:
		git(["worktree","remove",at.call(tree)])
		git(["branch","-D",tree])
	w.read_repo("inspect",config.a)
	await loaded()

func fetch_counts():
	w.auto_fetch = false
	git(["branch","topic"])
	git(["remote","add","origin","."])
	git(["config","branch.main.remote","origin"])
	git(["config","branch.main.merge","refs/heads/topic"])
	git(["config","branch.topic.remote","origin"])
	git(["config","branch.topic.merge","refs/heads/main"])
	git(["commit","--allow-empty","-m","Ahead"])
	w.read_repo("inspect",config.a)
	await loaded()
	var graph = w.panels[1]
	var before = w.snapshot.head
	check(w.snapshot.tracking == null,"upstream not fetched yet")
	var point = graph.picker_rect(graph.REMOTE).get_center()
	w.activate(1,point,true)
	check(not w.source.busy(),"ignore double click on Fetch")
	w.activate(1,point,false)
	check(w.source.busy() and w.source.blocked,"fetch starts")
	await until(func(): return not w.source.busy(),"fetch completes")
	check(not w.dialog.visible and w.snapshot.tracking != null,"fetch updates upstream")
	check(w.snapshot.tracking.behind == 0 and w.snapshot.tracking.ahead == 1,"fresh counts")
	check(w.snapshot.head == before and w.data.codes[config.path] == ".M","fetch keeps HEAD and edits")
	w.activate(1,graph.picker_rect(0).get_center(),false)
	var branches = w.history_menu.list.get_root()
	check(branches.get_child(0).get_text(1) == "main" and branches.get_child(0).get_text(3) == "0↓ 1↑","active branch counts")
	check(branches.get_child(1).get_text(1) == "topic" and branches.get_child(1).get_text(3) == "1↓ 0↑","other branch counts")
	var key := InputEventKey.new()
	key.pressed = true
	key.keycode = KEY_DOWN
	w._input(key)
	key.keycode = KEY_ENTER
	w._input(key)
	await until(func(): return not w.source.busy(),"switch after fetch")
	await loaded()
	check(w.data.branch.begins_with("topic · "),"switched to topic")
	check(w.snapshot.tracking.behind == 1 and w.snapshot.tracking.ahead == 0,"switch uses topic's own upstream")

func steps():
	w.read_repo("inspect",config.a)
	await loaded()
	git(["add","-A"])
	git(["commit","-q","-m","Settle"])
	git(["worktree","add","-q","-b","linked",config.base.path_join("linked tree")])
	var long = "line\r\n".repeat(200)
	for name in ["s1","s2","s3","s4","s5"]:
		write(name,"one "+name)
	git(["add","-A"])
	git(["commit","-q","-m","Five"])
	for name in ["s1","s2"]:
		write(name,"two "+name)
	git(["commit","-q","-a","-m","Two"])
	await until(func(): return w.data.head >= 0 and w.data.commits[w.data.head].subject == "Two","commits")
	await until(func(): return w.data.codes.is_empty(),"clean")
	var editor = w.panels[1].editor
	var row = func(subject): return w.data.commits.find_custom(func(c): return c.subject == subject)
	w.select_revision(row.call("Five"))
	await loaded()
	w.move_commit(-1)
	check(w.worker.is_started() and not w.dialog.visible,"commits read quietly")
	await loaded()
	check(w.data.revision == row.call("Two") and w.data.codes.size() == 2,"Up shows the newer commit's files")
	w.move_commit(-1)
	check(w.data.revision == -1 and not w.worker.is_started(),"Up from HEAD reaches the working tree")
	w.move_commit(1)
	await loaded()
	w.move_commit(1)
	await loaded()
	check(w.data.revision == row.call("Five") and w.data.codes.size() == 5,"Down goes back")
	w.open("s1","Diff",true)
	await loaded()
	var five = w.data.content.source
	check(editor.text.contains("+one s1") and w.data.listing() == ["s1","s2","s3","s4","s5"],"first of five")
	# Another selection and a new commit both move the rows. The open diff keeps its own commit.
	w.show_center(false)
	w.select_revision(row.call("Two"))
	await loaded()
	git(["commit","-q","--allow-empty","-m","Later"])
	await until(func(): return row.call("Later") >= 0,"later commit")
	w.show_center(true)
	check(editor.text.contains("+one s1") and w.data.content.label == five.left(8),"its own commit")
	# The old diff stays whole until the next one is read, without a dialog.
	var before = editor.text
	w.step(1)
	check(w.worker.is_started() and not w.dialog.visible and w.data.file == "s1" and editor.text == before,"old diff during the read")
	w.step(1)
	await loaded()
	check(w.data.file == "s2" and editor.text.contains("+one s2") and w.data.content.source == five,"next in the same commit")
	# Text is the file as it was in that commit, not as it is now.
	w.toggle_kind()
	await loaded()
	check(w.data.mode == "File" and editor.text == "one s2" and w.data.content.source == five,"text at the commit")
	w.step(1)
	await loaded()
	check(w.data.file == "s3" and w.data.mode == "File" and editor.text == "one s3","steps keep the text")
	w.step(-1)
	await loaded()
	w.toggle_kind()
	await loaded()
	check(editor.text.contains("+one s2"),"and back to the diff")
	check(w.data.codes.size() == 2 and not w.data.follows(),"Changes keeps the selection")
	w.open("s2","Diff",true)
	await loaded()
	check(editor.text.contains("+two s2") and w.data.follows(),"the same path in the selected commit")
	# A slow read says so.
	w.step(-1)
	w.slow = 1
	w._process(0)
	check(w.dialog.visible or not w.worker.is_started(),"slow read")
	await loaded()
	check(not w.dialog.visible and w.data.file == "s1" and w.slow == 0,"slow read ends")
	# A failed read is tried again.
	var node = w.snapshot.node
	w.snapshot.node = "/missing"
	w.step(1)
	await loaded()
	check(w.data.file == "s2" and editor.text.contains("Could not start"),"failed read")
	w.snapshot.node = node
	w.open("s2","Diff",true)
	await loaded()
	check(editor.text.contains("+two s2"),"read again")
	# A hidden local file with Windows line endings follows its edits and keeps its place.
	w.working_tree()
	for name in ["s1","s2","s3","s4","s5"]:
		write(name,long+name)
	await until(func(): return w.data.codes.size() == 5,"five changed")
	w.open("s2","File",true)
	await loaded()
	var place = func(): return editor.scroll_vertical == 40 and editor.get_selected_text() == "lin"
	editor.select(41,0,41,3)
	editor.scroll_vertical = 40
	w.show_center(false)
	w.show_center(true)
	check(place.call(),"place kept with carriage returns")
	w.show_center(false)
	write("s2",long+"edited")
	await until(func(): return editor.text.ends_with("edited"),"hidden file follows")
	w.show_center(true)
	check(place.call(),"place kept while hidden")
	w.show_center(false)
	write("s2",long+"clicked")
	w.open("s2","File",true)
	await loaded()
	check(editor.text.ends_with("clicked") and place.call(),"a click reads again and keeps the place")
	# The list it was opened from last decides.
	w.open("s2","File")
	await loaded()
	check(w.data.beside(1) == "" and not w.data.follows(),"opened from Files")
	w.open("s2","File",true)
	await loaded()
	check(w.data.beside(1) == "s3" and place.call(),"opened from Changes")
	# The same file as a diff, which follows edits, and back to the same place.
	w.toggle_kind()
	await loaded()
	check(w.data.mode == "Diff" and editor.text.contains("+clicked") and editor.scroll_vertical == 0,"working tree diff")
	editor.scroll_vertical = 30
	write("s2",long+"again")
	await until(func(): return editor.text.contains("+again"),"working tree diff follows")
	check(editor.scroll_vertical == 30,"place in the diff")
	w.toggle_kind()
	await loaded()
	check(w.data.mode == "File" and editor.text.ends_with("again") and place.call(),"back to the text")
	w.toggle_kind()
	await loaded()
	check(editor.scroll_vertical == 30,"back to the diff")
	w.toggle_kind()
	await loaded()
	w.open("s2","Diff",true)
	await loaded()
	check(w.data.mode == "Diff" and editor.scroll_vertical == 30,"its row leads to the same place")
	w.open("s2","Diff",true)
	await loaded()
	w.toggle_kind()
	await loaded()
	check(place.call(),"and so does the text after that")
	w.toggle_kind()
	await loaded()
	w.step(1)
	await loaded()
	check(w.data.file == "s3" and w.data.mode == "Diff" and editor.scroll_vertical == 0 and editor.text.contains("+line"),"steps keep the diff")
	w.step(-1)
	await loaded()
	w.toggle_kind()
	await loaded()
	check(w.data.file == "s2" and w.data.mode == "File" and editor.scroll_vertical == 0,"another visit starts at the top")
	# The open file and the one before it are committed together. None after it is skipped.
	git(["commit","-q","-m","Partial","--","s1","s2"])
	await until(func(): return w.data.codes.size() == 3,"partial commit")
	check(w.data.beside(1) == "s3" and w.data.beside(-1) == "","neighbors of a file that left")
	w.step(1)
	await loaded()
	check(w.data.file == "s3" and w.data.beside(-1) == "" and w.data.beside(1) == "s4","next remaining file")
	git(["commit","-q","-a","-m","Rest"])
	await until(func(): return w.data.codes.is_empty(),"all committed")
	w.step(1)
	check(w.data.file == "s3" and w.data.beside(1) == "" and not w.worker.is_started(),"nothing left")
	write("s1","changed after the open file left")
	await until(func(): return w.data.codes.size() == 1,"a later change")
	check(w.data.beside(1) == "s1","a file that changes later is not skipped")
	git(["rm","-q","--cached","s4"])
	await until(func(): return w.data.codes.has("s4"),"left the index")
	check(w.snapshot.working.size() == 3 and w.data.listing() == w.data.changes() and w.data.listing().size() == 2,"listed once")
	git(["add","s4"])
	await until(func(): return not w.data.codes.has("s4"),"back in the index")
	# Opening a low row makes Changes shorter. The row stays in view, also when others push it down.
	for i in 60:
		write("t%02d" % i,"x")
	await until(func(): return w.data.codes.has("t59"),"a long list")
	w.working_tree()
	check(w.source.visible,"uncommitted work opens Commit")
	w.source.switch(false)
	w.focus(-1)
	await create_timer(0.8).timeout
	var list = w.panels[2]
	var low = list.row_at(Vector2(100,list.size.y-13-list.ROW))
	w.activate(2,Vector2(100,list.size.y-13-list.ROW),false)
	await loaded()
	await create_timer(0.8).timeout
	check(w.data.file == list.rows[low] and w.orbit.stable.panel == 1 and list.sees(low),"the open row stays in view")
	for i in 5:
		write("a%d" % i,"x")
	await until(func(): return w.data.codes.has("a4"),"rows above")
	check(list.sees(list.rows.find(w.data.file)),"in view after a refresh")
	list.scroll(-9999)
	write("a5","x")
	await until(func(): return w.data.codes.has("a5"),"another row")
	check(list.offset == 0,"a refresh leaves a list that was scrolled away")
	w.open("s3","File",true)
	await loaded()
	# Opening another worktree closes the file, and a failed switch does not.
	w.read_repo("inspect",config.base)
	await loaded()
	check(w.data.file == "s3","failed switch keeps the file")
	w.dialog.hide()
	await until(func(): return w.data.trees.size() == 2,"two worktrees")
	w.open_tree(1)
	await loaded()
	check(w.data.mode == "Graph" and w.data.content.is_empty(),"another worktree closes the file")

func browser_markdown(urls, heading):
	var panel = w.panels[1]
	var mode = w.data.mode
	check("Open in browser" in panel.kinds(),"browser action in "+mode)
	w.activate(1,panel.kind_area("Open in browser").get_center(),false)
	await until(func(): return not urls.is_empty(),"Markdown browser URL")
	var url = urls.pop_back()
	check(url.ends_with("/"+w.data.file) and w.data.mode == mode,"browser preserves "+mode)
	var request := HTTPRequest.new()
	root.add_child(request)
	request.timeout = 5
	check(request.request(url) == OK,"read browser preview")
	var response = await request.request_completed
	check(response[1] == 200 and response[3].get_string_from_utf8().contains("<h1>"+heading+"</h1>"),"browser shows "+heading)
	var src = "docs/gitpal.png"
	check(response[3].get_string_from_utf8().contains('src="'+src+'"'),"Markdown references the screenshot")
	check(request.request(url.get_base_dir()+"/"+src) == OK,"read browser image")
	response = await request.request_completed
	var image := Image.new()
	check(response[1] == 200 and image.load_png_from_buffer(response[3]) == OK,"browser image decodes")
	if w.data.content.side == "staged" or w.data.content.source != "":
		check(image.get_size() == Vector2i(48,32),"image comes from Git")
	request.queue_free()

func previews():
	w.read_repo("inspect",config.a)
	await loaded()
	var panel = w.panels[1]
	var changes = w.panels[2]
	var row = changes.rows.find("README.md")
	check(row >= 0,"README in Changes")
	w.activate(2,Vector2(70,changes.TOP+changes.ROW*row+5),false)
	await loaded()
	check(w.data.mode == "Diff" and w.data.content.listed and "Preview" in panel.kinds(),"Markdown preview available from Changes")
	var urls := []
	w.launch_url = func(url):
		urls.append(url)
		return OK
	await browser_markdown(urls,"GitPal")
	w.activate(1,panel.kind_area("Text").get_center(),false)
	await loaded()
	check(panel.editor.visible and panel.editor.text.begins_with("# GitPal"),"Text from a Markdown diff")
	w.activate(1,panel.kind_area("Diff").get_center(),false)
	await loaded()
	w.activate(1,panel.kind_area("Preview").get_center(),false)
	await loaded()
	check(panel.preview.visible and panel.illustrations.size() == 1,"README screenshot")
	var shot = panel.illustrations[0].get_size()
	check(shot.x > 0 and shot.y > 0 and panel.preview.get_parsed_text().contains("Codex toolbar"),"content after the image")
	await until(func(): return not w.orbit.moving and not w.orbit.settling,"file view settled")
	var path = config.a.path_join("docs/gitpal.png")
	var bar = panel.preview.get_v_scroll_bar()
	bar.value = panel.preview.get_paragraph_offset(12)+3
	var place = w.spotted().preview
	check(place.x == 12,"reading after the screenshot")
	var wheel := InputEventMouseButton.new()
	wheel.position = w.orbit.screen(1,Vector2(120,210))
	wheel.pressed = true
	wheel.ctrl_pressed = OS.get_name() != "macOS"
	wheel.meta_pressed = not wheel.ctrl_pressed
	wheel.button_index = MOUSE_BUTTON_WHEEL_UP
	var normal = panel.preview.get_theme_font_size("normal_font_size")
	var mono = panel.preview.get_theme_font_size("mono_font_size")
	var heading = panel.preview.get_paragraph_offset(1)
	var texture = panel.illustrations[0]
	w._input(wheel)
	await process_frame
	check(panel.preview.get_theme_font_size("normal_font_size") > normal and panel.preview.get_theme_font_size("mono_font_size") > mono,"zoom Markdown text and code")
	check(panel.preview.get_paragraph_offset(1) > heading and panel.illustrations[0] == texture,"zoom headings and reuse image")
	check(w.spotted().preview.is_equal_approx(place),"same paragraph after zoom")
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	w._input(wheel)
	await process_frame
	check(panel.preview.get_theme_font_size("normal_font_size") == normal and w.spotted().preview.is_equal_approx(place),"restore Markdown zoom")
	var replacement := Image.create_empty(48,32,false,Image.FORMAT_RGBA8)
	check(replacement.save_png(path) == OK,"replace screenshot in fixture")
	await until(func(): return panel.illustrations.size() == 1 and panel.illustrations[0].get_width() == 48,"image-only refresh")
	check(w.spotted().preview.is_equal_approx(place),"same paragraph after image shrinks %s vs %s" % [place,w.spotted().preview])
	check(DirAccess.remove_absolute(path) == OK,"delete screenshot in fixture")
	await until(func(): return panel.illustrations.is_empty() and panel.preview.get_parsed_text().contains("GitPal showing"),"missing image description")
	check(w.spotted().preview.is_equal_approx(place),"same paragraph after image disappears")
	check(replacement.save_png(path) == OK,"restore screenshot in fixture")
	await until(func(): return panel.illustrations.size() == 1,"image restored")
	write("table.md","| Header |\n| --- |\n| **before ![shot](docs/gitpal.png) after** |")
	w.open("table.md","File")
	await loaded()
	var parsed = panel.preview.get_parsed_text()
	check(panel.illustrations.size() == 1 and parsed.contains("before") and parsed.contains("after") and not parsed.contains("[/"),"inline image surrounded by formatting")
	w.open("docs/gitpal.png","File")
	await loaded()
	check(panel.picture.visible and panel.picture.texture.get_size() == Vector2(48,32),"standalone image")
	w.activate(1,panel.kind_area("Image").get_center(),false)
	await loaded()
	check(panel.picture.visible and w.data.mode == "File","Image keeps the open picture")
	w.activate(1,panel.kind_area("Diff").get_center(),false)
	await loaded()
	check(panel.editor.visible and not panel.picture.visible and w.data.mode == "Diff","image diff")
	check("Image" in panel.kinds() and "Text" not in panel.kinds(),"image diff offers Image")
	var side = w.data.content.side
	w.data.content.side = "staged"
	check("Text" in panel.kinds() and "Image" not in panel.kinds(),"staged image diff offers Text")
	w.data.content.side = side
	w.activate(1,panel.kind_area("Image").get_center(),false)
	await loaded()
	check(panel.picture.visible and w.data.mode == "File","Image from an image diff")
	write("invalid.png","not an image")
	w.open("invalid.png","File")
	await loaded()
	check(panel.editor.visible and panel.editor.text.contains("Image could not be read"),"damaged image fallback")
	var body = "# Welcome\n\n**Hello** `[img]x[/img]`"
	write("example.MD",body)
	w.open("example.MD","File")
	await loaded()
	check(panel.preview.visible and panel.preview.get_parsed_text().contains("Hello [img]x[/img]"),"formatted Markdown and literal tags")
	w.activate(1,panel.kind_area("Text").get_center(),false)
	check(panel.editor.visible and panel.editor.text == body,"original source")
	w.activate(1,panel.kind_area("Preview").get_center(),false)
	write("example.MD","# Changed")
	await until(func(): return panel.preview.get_parsed_text() == "Changed","live Markdown")
	write("page.html","<h2>Page</h2><script>alert(1)</script>")
	w.open("page.html","File")
	await loaded()
	check(panel.editor.visible and panel.editor.text.contains("<script>") and "Open in browser" in panel.kinds(),"HTML source with browser action")
	w.activate(1,panel.kind_area("Open in browser").get_center(),false)
	await until(func(): return not urls.is_empty(),"browser URL")
	check(urls[0].begins_with("http://127.0.0.1:") and urls[0].ends_with("/page.html"),"temporary localhost URL")
	urls.clear()
	var pid = w.browser.pid
	w.stop_browser()
	await until(func(): return not OS.is_process_running(pid),"page server stops")
	w.open("page.html","Diff")
	await loaded()
	check(panel.editor.visible and "Preview" not in panel.kinds() and "Open in browser" in panel.kinds(),"HTML diff with browser action")
	w.open(config.path,"File")
	await loaded()
	check(panel.editor.visible and not panel.preview.visible,"ordinary file")
	write("example.MD","# Changed\n\n![shot](docs/gitpal.png)")
	git(["add","example.MD","docs/gitpal.png"])
	check(DirAccess.remove_absolute(path) == OK,"remove working copy before reading index")
	write("example.MD","# Newer")
	w.open("example.MD","Diff",true,"staged")
	await until(func(): return not w.source.reader.is_started(),"staged diff")
	check("Preview" in panel.kinds(),"staged preview")
	await browser_markdown(urls,"Changed")
	w.activate(1,panel.kind_area("Preview").get_center(),false)
	await until(func(): return not w.source.reader.is_started(),"staged preview")
	check(panel.preview.visible and panel.preview.get_parsed_text() == "Changed\n\nshot","preview uses index")
	git(["commit","-qm","Add Markdown"])
	await until(func(): return w.data.subject(0) == "Add Markdown","Markdown commit")
	w.select_revision(0)
	await loaded()
	w.open("example.MD","Diff",true)
	await loaded()
	await browser_markdown(urls,"Changed")
	w.activate(1,panel.kind_area("Preview").get_center(),false)
	await loaded()
	check(panel.preview.visible and panel.preview.get_parsed_text() == "Changed\n\nshot","historical preview uses commit")

func menu_item(title):
	for item in w.options.get_children():
		if item is Button and item.text == title:
			return item
	check(false,"Missing menu item: "+title)

func shortcuts():
	w.menu()
	check(menu_item("Codex toolbar (current project)").disabled,"chooser needs a project")
	check(not menu_item("Start menu" if OS.get_name() == "Windows" else "Applications").disabled,"shortcut available without a project")
	var home := OS.get_environment("CLAUDE_CONFIG_DIR").replace("\\","/")
	check(home == config.base.replace("\\","/").path_join("claude"),"temporary Claude config")
	menu_item("Claude Code").pressed.emit()
	await loaded()
	check(w.options.get_child(-2).text.contains("Installed /gitpal"),"Claude success")
	w.read_repo("inspect",config.a)
	await loaded()
	w.read_repo("inspect",config.b)
	await loaded()
	for expected in ["Added Run","already configured"]:
		w.menu()
		var codex = menu_item("Codex toolbar (current project)")
		check(not codex.disabled,"Codex enabled")
		codex.pressed.emit()
		await loaded()
		check(w.options.get_child(-2).text.contains(expected),"Codex result: "+expected)
	var file := ".codex/environments/environment.toml"
	check(FileAccess.file_exists(config.b.path_join(file)) and not FileAccess.file_exists(config.a.path_join(file)),"Codex uses current repository")
	var custom = FileAccess.open(config.b.path_join(file),FileAccess.WRITE)
	custom.store_string("[[actions]]\nname = 'GitPal'\ncommand = 'custom'\n")
	custom.close()
	w.menu()
	menu_item("Codex toolbar (current project)").pressed.emit()
	await loaded()
	check(w.options.get_child(-2).text.contains("different command"),"show install conflict")

# Changes lists every worktree. Files of another one open without switching to it.
func worktrees():
	w.read_repo("inspect",config.a)
	await loaded()
	var changes = w.panels[2]
	check(changes.rows == [config.path],"one worktree has no headings")
	var linked: String = config.base.path_join("linked tree")
	git(["worktree","add","-b","linked",linked])
	git(["worktree","add","-b","idle",config.base.path_join("idle tree")])
	await until(func(): return w.data.others.size() == 2 and w.sides.size() == 2,"worktrees appear")
	check(changes.rows == [["",""],config.path,["clean","idle, linked"]] or changes.rows == [["",""],config.path,["clean","linked, idle"]],"clean worktrees share a row "+str(changes.rows))
	var put = func(body):
		var stream = FileAccess.open(linked.path_join(config.path),FileAccess.WRITE)
		stream.store_string(body)
		stream.close()
	put.call("from linked\n")
	await until(func(): return changes.rows.has([linked,config.path]),"an edit elsewhere")
	check(changes.rows == [["",""],config.path,[linked,""],[linked,config.path],["clean","idle"]],"grouped "+str(changes.rows))
	var at = func(row, x = 60.0): return Vector2(x,changes.TOP+changes.rows.find(row)*changes.ROW-changes.offset+5)
	# The same path in two worktrees is two files.
	w.activate(2,at.call([linked,config.path]),false)
	await loaded()
	check(w.snapshot.root == config.a and w.data.lines.contains("+from linked") and w.data.content.label == "linked","diff without switching "+w.data.lines)
	check(changes.marked() == 3 and w.data.listing() == [config.path],"marked in its worktree")
	w.toggle_kind()
	await loaded()
	check(w.data.mode == "File" and w.data.lines == "from linked\n","full text")
	w.toggle_kind()
	await loaded()
	put.call("again\n")
	await until(func(): return w.data.lines.contains("+again"),"the open diff follows")
	w.activate(2,at.call(config.path),false)
	await loaded()
	check(w.data.lines.contains("+modified") and changes.marked() == 1,"same path in the open worktree")
	w.activate(2,at.call([linked,""]),false)
	check(not changes.rows.has([linked,config.path]) and w.snapshot.root == config.a,"fold")
	w.activate(2,at.call([linked,""]),false)
	check(changes.rows.has([linked,config.path]),"unfold")
	w.activate(2,at.call(["clean","idle"]),false)
	check(not w.worker.is_started(),"the last row does nothing")
	# A commit lists only its own files.
	w.select_revision(0)
	await loaded()
	check(not w.data.grouped() and changes.rows == [config.path],"a commit")
	w.working_tree()
	check(w.data.grouped() and w.source.visible,"Commit stays as it is")
	w.source.switch(false)
	w.activate(2,at.call([linked,""],changes.switch_tree_x()+4),false)
	await loaded()
	check(w.snapshot.root == linked and changes.rows[0] == ["",""] and changes.rows.has([config.a,config.path]),"switch "+str(changes.rows))
	w.stop_watch()
	check(w.sides.is_empty(),"watchers stop")

func run():
	root.size = Vector2i(1000,650)
	config = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	w.snapshot = config.snapshot
	root.add_child(w)
	await process_frame
	if OS.get_cmdline_user_args()[1] == "shortcuts":
		await shortcuts()
		print("PASS live repositories")
		quit()
		return
	if OS.get_cmdline_user_args()[1] == "worktrees":
		await worktrees()
		print("PASS live repositories")
		quit()
		return
	if OS.get_cmdline_user_args()[1] == "remote":
		await remote_actions()
		print("PASS live repositories")
		quit()
		return
	if OS.get_cmdline_user_args()[1] == "fetch":
		await fetch_counts()
		print("PASS live repositories")
		quit()
		return
	if OS.get_cmdline_user_args()[1] == "previews":
		await previews()
		print("PASS live repositories")
		quit()
		return
	if OS.get_cmdline_user_args()[1] == "steps":
		await steps()
		print("PASS live repositories")
		quit()
		return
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
	w.previous()
	check(w.data.mode == "Graph","Back to History")
	w.show_center(true)
	check(w.data.mode == "File" and w.panels[1].editor.scroll_vertical == 40,"restore file position")
	w.open(config.path,"Diff")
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
	check(w.query.text.is_empty() and w.data.mode == "Graph" and w.data.file.is_empty(),"reset")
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
	await graph_rows()
	print("PASS live repositories")
	quit()
