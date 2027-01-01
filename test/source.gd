# Source Control through real pointer and key events against disposable Git repositories.
# Run by test/source.test.mjs, which passes a config file and the name of one scenario.
extends SceneTree

var w = preload("res://workspace.gd").new()
var s = w.source
var config

func _initialize():
	call_deferred("run")

func check(condition, reason):
	if not condition:
		push_error(reason)
		quit(1)
		assert(false,reason)

func until(condition, reason):
	var deadline = Time.get_ticks_msec() + 15000
	while not condition.call():
		check(Time.get_ticks_msec() < deadline,reason)
		await process_frame
	await process_frame

func idle():
	await until(func(): return not s.busy() and not s.reader.is_started() and not w.worker.is_started(),"idle")

func git(args, dir = config.a, expected = 0):
	var output = []
	var code = OS.execute(config.snapshot.git,["-C",dir]+args,output,true)
	check(expected < 0 or code == expected,str(args)+str(output))
	return output[0].strip_edges()

func put(path, body, dir = config.a):
	DirAccess.make_dir_recursive_absolute(dir.path_join(path).get_base_dir())
	var file = FileAccess.open(dir.path_join(path),FileAccess.WRITE)
	file.store_string(body)
	file.close()

func hook(name, body):
	var path = config.a.path_join(".git/hooks").path_join(name)
	put(".git/hooks/"+name,"#!/bin/sh\n"+body+"\n")
	FileAccess.set_unix_permissions(path,0x1ed)

func key(code, command := false, letter := 0):
	for down in [true,false]:
		var e = InputEventKey.new()
		e.keycode = code
		e.pressed = down
		e.unicode = letter if down else 0
		if OS.get_name() == "macOS":
			e.meta_pressed = command
		else:
			e.ctrl_pressed = command
		# Lists read arrow keys from the input state, which push_input skips.
		Input.parse_input_event(e)
		Input.flush_buffered_events()

func type(text):
	for c in text:
		if c == "\n":
			key(KEY_ENTER)
		else:
			key(c.to_upper().unicode_at(0),false,c.unicode_at(0))

func mouse(pos, down, double := false):
	var e = InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = MOUSE_BUTTON_LEFT
	e.button_mask = 1 if down else 0
	e.pressed = down
	e.double_click = double
	root.push_input(e,true)

func click(pos, double := false):
	mouse(pos,true,double)
	mouse(pos,false)

func press(control):
	click(control.global_position+control.size/2)

func item(group, path := ""):
	var heading = s.list.get_root().get_first_child()
	while heading:
		if heading.get_metadata(0)[0] == group:
			if path == "":
				return heading
			for child in heading.get_children():
				if child.get_metadata(0)[1] == path:
					return child
		heading = heading.get_next()
	return null

func cell(group, path, column):
	var row = item(group,path)
	check(row != null,"no row "+group+" "+path)
	var area = s.list.get_item_area_rect(row,column)
	return s.list.global_position+area.get_center()

func sign_of(group, path := "", double := false):
	click(cell(group,path,2),double)

func groups():
	return [s.found.conflicts,s.found.staged,s.found.unstaged]

# The list has no rows to press before it is drawn once.
func show_view():
	key(KEY_5,false,53)
	for i in 3:
		await process_frame

func listed(conflicts, staged, unstaged, reason):
	await until(func(): return groups() == [conflicts,staged,unstaged],reason+" "+str([conflicts,staged,unstaged]))

func option(text):
	for control in w.options.get_children():
		if control is Button and control.text == text:
			return control
	return null

# A dialog has no layout before its first frame.
func choose(text):
	for i in 2:
		await process_frame
	press(option(text))

func said():
	var text = ""
	for control in w.options.get_children():
		if control is Label or control is TextEdit:
			text += control.text+"\n"
	return text if w.dialog.visible else ""

func subject():
	return git(["log","-1","--format=%s"])

func view():
	git(["add","b.txt"])
	put("b.txt","staged\n")
	git(["add","b.txt"])
	put("b.txt","unstaged\n")
	put("dir/new é [1].txt","fresh")
	DirAccess.remove_absolute(config.a.path_join("gone.txt"))
	await until(func(): return w.data.working == 3,"status")
	w.focus(2)
	w.orbit.finish()
	w.open("b.txt","File")
	await idle()
	var before = [w.orbit.target.duplicate(),w.orbit.place.duplicate(),w.data.mode,w.data.codes.duplicate(),w.panels[2].rows.duplicate()]
	await show_view()
	check(s.visible and w.source_button.text == "5  Source Control" and not w.source_button.flat and w.views.get_child(2).flat,"5 opens the view")
	check(groups() == [[],["b.txt"],["b.txt","dir/new é [1].txt","gone.txt"]],"groups "+str(groups()))
	check(item("conflicts") == null and item("staged").get_text(0) == "Staged Changes   1" and item("unstaged").get_text(0) == "Changes   3","headings")
	check(["M","U","D"] == ["b.txt","dir/new é [1].txt","gone.txt"].map(func(p): return item("unstaged",p).get_text(3)),"letters")
	check(item("unstaged","dir/new é [1].txt").get_text(1) == "dir" and s.target.text == "to main","folder and branch")
	check("main" in s.message.placeholder_text,"placeholder")
	click(cell("staged","b.txt",0))
	await until(func(): return s.patch.text.contains("+staged"),"staged diff")
	click(cell("unstaged","b.txt",0))
	await until(func(): return s.patch.text.contains("-staged") and s.patch.text.contains("+unstaged"),"unstaged diff")
	key(KEY_DOWN)
	await until(func(): return s.patch.text == "fresh","arrow key shows the new file")
	key(KEY_UP)
	await until(func(): return s.patch.text.contains("+unstaged"),"arrow key back")
	# A diff follows edits in place, while the Viewer follows its own file.
	put("b.txt","line\n".repeat(300)+"end")
	await until(func(): return s.patch.text.contains("+end") and w.data.lines.ends_with("end"),"both follow")
	s.patch.scroll_vertical = 120
	await process_frame
	put("b.txt","line\n".repeat(300)+"later")
	await until(func(): return s.patch.text.contains("+later"),"edit")
	check(s.patch.scroll_vertical == 120,"reading position")
	check(w.data.lines.ends_with("later") and not w.data.lines.contains("@@"),"Viewer keeps its file")
	# Folding survives a refresh and hides nothing else.
	click(cell("unstaged","",0))
	check(item("unstaged").collapsed,"fold")
	put("z","x")
	await until(func(): return "z" in s.found.unstaged,"refresh")
	check(item("unstaged").collapsed and not item("staged").collapsed,"still folded")
	click(cell("unstaged","",0))
	# Every way out leaves the panels alone.
	key(KEY_ESCAPE)
	check(not s.visible,"Escape leaves")
	check([w.orbit.target,w.orbit.place,w.data.mode] == before.slice(0,3),"panels where they were")
	check(w.panels[2].rows == w.data.changes() and w.data.codes["b.txt"] == "MM" and w.panels[2].rows is Array and "b.txt" in w.panels[2].rows,"Changes as before")
	for i in 5:
		key(KEY_5,false,53)
		key(KEY_0+i,false,48+i)
		w.orbit.finish()
		check(not s.visible and (w.data.mode == ("Graph" if i == 2 else "File") if i in [2,4] else w.orbit.target.panel == i-1),"digit leaves "+str(i))
	for control in w.views.get_children():
		key(KEY_5,false,53)
		press(control)
		check(not s.visible,"header button leaves "+control.text)
	# Opening the view lets go of a key that was moving a panel.
	key(KEY_1)
	for i in 4:
		w.zoom(1.22)
	w.orbit.finish()
	w.walking.append(KEY_W)
	w.walk(40)
	var panned = w.orbit.target.anchor
	check(w.orbit.held,"panning")
	press(w.source_button)
	check(s.visible and w.walking.is_empty() and not w.orbit.held,"header button opens")
	await until(func(): return not w.orbit.moving,"at rest")
	w.cancel()
	check(w.orbit.target.anchor == panned,"the pan stays")
	key(KEY_K,true)
	check(w.dialog.visible,"search")
	w.find_matches("gone")
	w.find_matches("new é")
	w.choose(0)
	await idle()
	check(not s.visible and w.data.lines == "fresh","search result is in view")

func stage():
	put("a 1.txt","x")
	put("a [1].txt","x")
	put("b.txt","2\n")
	DirAccess.remove_absolute(config.a.path_join("gone.txt"))
	git(["worktree","add","-q","--detach",config.a.path_join("wt")])
	await until(func(): return w.data.working == 5,"status")
	await show_view()
	check(not "wt/" in s.found.unstaged and s.found.unstaged.size() == 4,"nested worktree is not listed")
	press(s.message)
	type("Keep f0")
	sign_of("unstaged","a [1].txt")
	check(s.message.has_focus(),"+ leaves the focus")
	sign_of("unstaged","a [1].txt",true)
	await idle()
	check(groups() == [[],["a [1].txt"],["a 1.txt","b.txt","gone.txt"]],"double click stages one "+str(groups()))
	check(git(["diff","--cached","--name-only"]) == "a [1].txt","Git agrees")
	sign_of("staged","a [1].txt")
	await idle()
	check(git(["diff","--cached","--name-only"]) == "","unstage")
	sign_of("unstaged")
	await idle()
	check(groups() == [[],["a 1.txt","a [1].txt","b.txt","gone.txt"],[]],"stage all "+str(groups()))
	check(item("staged","gone.txt").get_text(3) == "D" and item("staged","a 1.txt").get_text(3) == "A","staged letters")
	click(cell("staged","b.txt",0))
	await until(func(): return s.patch.text.contains("+2"),"staged diff")
	sign_of("staged")
	await idle()
	check(s.found.staged.is_empty() and s.patch.text == "No staged changes","unstage all "+s.patch.text)
	# Two quick presses both count.
	sign_of("unstaged","b.txt")
	sign_of("unstaged","gone.txt")
	await idle()
	check(groups() == [[],["b.txt","gone.txt"],["a 1.txt","a [1].txt"]],"queued presses")
	check(s.message.text == "Keep f0" and w.orbit.target.panel == -1,"typed letters are no shortcuts")
	# A new file shows its text, and once staged no stale text.
	click(cell("unstaged","a 1.txt",0))
	await until(func(): return s.patch.text == "x","text")
	sign_of("unstaged","a 1.txt")
	await until(func(): return not s.busy(),"staged")
	check(s.reader.is_started() or s.patch.text != "x","the diff is read again at once")
	await until(func(): return s.patch.text == "No unstaged changes","stale text")
	# A slow read of one file must not appear under the next one.
	await idle()
	s.asked = {"path":"gone.txt","side":"staged"}
	s.reader.start(func():
		OS.delay_msec(300)
		return {"text":"slow"})
	s.follow(s.wanted(),"new")
	while s.reader.is_started():
		check(s.patch.text != "slow","late text")
		await process_frame
	check(s.patch.text != "slow","late text")
	await idle()
	check(s.patch.text == "No unstaged changes","right text "+s.patch.text)
	# Staged as deleted, then created again: both halves are listed and the commit goes through.
	put("gone.txt","again")
	await until(func(): return "gone.txt" in s.found.unstaged,"created again")
	check(item("staged","gone.txt").get_text(3) == "D" and item("unstaged","gone.txt").get_text(3) == "U","two entries")
	click(cell("staged","gone.txt",0))
	await until(func(): return s.patch.text.contains("deleted file"),"staged half")
	click(cell("unstaged","gone.txt",0))
	await until(func(): return s.patch.text == "again","new half")
	key(KEY_ENTER,true)
	await idle()
	check(subject() == "Keep f0" and git(["show","--name-status","--format=","--","gone.txt"]) == "D\tgone.txt","commit "+said())
	# Opening the view in the middle of a drag must not stop refreshes.
	key(KEY_ESCAPE)
	key(KEY_0)
	w.orbit.finish()
	mouse(Vector2(600,780),true)
	check(not w.gesture.is_empty(),"dragging")
	await show_view()
	mouse(Vector2(600,780),false)
	put("later","x")
	await until(func(): return "later" in s.found.unstaged,"refresh after a drag")

func commit():
	put("b.txt","2\n")
	put("c","x")
	put("d","x")
	await until(func(): return w.data.working == 3,"status")
	await show_view()
	press(s.submit)
	check(s.message.has_focus() and not w.dialog.visible,"empty message puts the cursor in the box")
	# Typing survives a refresh, with the cursor in the middle.
	type("Title 012 f\n\n# kept")
	s.message.set_caret_line(0)
	s.message.set_caret_column(5)
	type("s")
	put("e","x")
	await until(func(): return "e" in s.found.unstaged,"refresh while typing")
	type("!")
	check(s.message.text == "Titles! 012 f\n\n# kept" and s.message.get_caret_column() == 7 and s.message.has_focus(),"text, cursor and focus "+s.message.text)
	key(KEY_A,true)
	check(s.message.get_selected_text() == s.message.text,"select all")
	s.message.deselect()
	var head = w.snapshot.head
	# The center can show a diff against HEAD, which a commit empties.
	w.open("b.txt","Diff")
	await until(func(): return w.data.lines.contains("+2") and not w.worker.is_started(),"diff in the center")
	await show_view()
	press(s.message)
	# Commit right after +, from the list, with no wait in between.
	key(KEY_ESCAPE)
	check(s.visible and not s.message.has_focus(),"Escape leaves the box first")
	s.list.grab_focus()
	sign_of("unstaged","b.txt")
	key(KEY_ENTER,true)
	check(s.blocked and w.dialog.visible,"input is held")
	await idle()
	check(said() == "" and not s.blocked,"done "+said())
	check(git(["log","-1","--format=%B"]) == "Titles! 012 f\n\n# kept" and git(["show","--name-only","--format="]) == "b.txt","commit")
	check(s.message.text == "" and s.message.has_focus() and groups() == [[],[],["c","d","e"]],"cleared "+str(groups()))
	await until(func(): return w.data.lines == "No changes","the center follows the commit "+w.data.lines)
	check(w.snapshot.head != head and w.data.commits[w.data.head].subject == "Titles! 012 f","HEAD in the graph")
	# A failing hook keeps the message.
	hook("pre-commit","echo no luck today; exit 1")
	type("Second")
	sign_of("unstaged","c")
	press(s.submit)
	await idle()
	check("no luck today" in said() and subject() == "Titles! 012 f" and s.message.text == "Second","hook "+said())
	await choose("Close")
	hook("pre-commit","exit 0")
	press(s.submit)
	await idle()
	check(subject() == "Second","after the hook")
	# A hook that adds a file: the commit counts, and the file is named.
	put("f","x")
	put("g","x")
	await until(func(): return "g" in s.found.unstaged,"two more files")
	hook("pre-commit","git add f")
	press(s.message)
	type("Third")
	sign_of("unstaged","g")
	press(s.submit)
	await idle()
	check("Committed, with a difference" in said() and "not in the list:\nf" in said() and subject() == "Third" and s.message.text == "","difference "+said())
	await choose("Close")
	hook("pre-commit","exit 0")
	# Git or the helper dies after the commit is recorded. Nobody calls that a failure.
	for file in ["killed git","killed helper"]:
		put(file,"x")
		await until(func(): return file in s.found.unstaged,"another file")
		hook("post-commit","kill -9 "+("$PPID" if file == "killed git" else "$(ps -o ppid= -p $PPID)"))
		press(s.message)
		key(KEY_A,true)
		type(file)
		sign_of("unstaged",file)
		press(s.submit)
		await idle()
		check(said().begins_with("Check the repository before you retry") and s.message.text == file and subject() == file and not s.blocked,"uncertain "+said())
		await choose("Close")
		await until(func(): return not file in s.found.staged,"the list catches up")
	DirAccess.remove_absolute(config.a.path_join(".git/hooks/post-commit"))
	s.message.text = ""
	# Nothing staged: decline, then accept, then accept too late.
	press(s.message)
	type("All")
	press(s.submit)
	check("no staged changes" in said() and not s.blocked,"offer")
	await choose("Cancel")
	check(subject() == "killed helper" and git(["diff","--cached","--name-only"]) == "","declined")
	press(s.submit)
	git(["switch","-qc","other"])
	await choose("Yes")
	await idle()
	check("now at other" in said() and subject() == "killed helper" and git(["diff","--cached","--name-only"]) == "","too late "+said())
	await choose("Close")
	await until(func(): return s.target.text == "to other","branch beside Commit")
	check(s.message.text == "All","message kept")
	press(s.submit)
	await choose("Yes")
	await idle()
	check(subject() == "All" and git(["show","--name-only","--format="]) == "d\ne" and w.data.working == 0,"all")
	type("Nothing")
	press(s.submit)
	await until(func(): return "There are no changes to commit." in said(),"clean")
	await choose("Close")
	# Each repository keeps its message.
	w.read_repo("inspect",config.b)
	await idle()
	check(not s.visible and w.snapshot.root == config.b,"other repository")
	await show_view()
	check(s.message.text == "" and groups() == [[],[],["new.txt"]],"its own message")
	press(s.message)
	type("B")
	sign_of("unstaged","new.txt")
	key(KEY_ENTER,true)
	await idle()
	check(git(["log","-1","--format=%s"],config.b) == "B","first commit "+said())
	w.read_repo("inspect",config.a)
	await idle()
	await show_view()
	check(s.message.text == "Nothing","message returns")

func merge():
	git(["switch","-qc","side"])
	put("b.txt","side\n")
	git(["commit","-qam","Side"])
	git(["switch","-q","main"])
	put("b.txt","main\n")
	git(["commit","-qam","Main"])
	put("unrelated","x")
	git(["merge","side"],config.a,1)
	await until(func(): return w.snapshot.operation == "merge" and not s.found.conflicts.is_empty(),"merging")
	await show_view()
	check(groups() == [["b.txt"],[],["unrelated"]] and item("conflicts","b.txt").get_text(3) == "!","conflict")
	check(s.message.text == "Merge branch 'side'","prepared message "+s.message.text)
	click(cell("conflicts","b.txt",0))
	await until(func(): return s.patch.text.contains("<<<<<<<"),"conflict diff")
	press(s.submit)
	check("merge conflicts" in said(),"conflicts explained")
	await choose("Close")
	git(["merge","--abort"])
	await until(func(): return s.message.text == "","message goes with the merge")
	git(["merge","side"],config.a,1)
	await until(func(): return s.message.text == "Merge branch 'side'" and not s.found.conflicts.is_empty(),"and returns")
	# + on markers and Commit at once: the question ends the commit and can be answered.
	for answer in ["Cancel","Yes"]:
		sign_of("conflicts","b.txt")
		key(KEY_ENTER,true)
		await until(func(): return "with merge conflicts?" in said(),"question")
		check(not s.blocked and not s.busy() and s.message.text == "Merge branch 'side'","question frees input")
		await choose(answer)
		await idle()
		check(s.found.conflicts.size() == (1 if answer == "Cancel" else 0) and subject() == "Main","answer "+answer)
	git(["reset","-q","--merge"])
	git(["merge","side"],config.a,1)
	git(["checkout","-q","--ours","b.txt"])
	await until(func(): return s.found.conflicts.size() == 1,"again")
	sign_of("conflicts")
	press(s.submit)
	await idle()
	check(git(["log","-1","--format=%P"]).split(" ").size() == 2 and groups() == [[],[],["unrelated"]],"our side "+said())
	check(s.message.text == "","cleared")
	# Cherry-pick resolved to our side, then a rebase.
	git(["reset","-q","--hard","HEAD^"])
	git(["cherry-pick","side"],config.a,1)
	git(["checkout","-q","--ours","b.txt"])
	await until(func(): return w.snapshot.operation == "pick" and s.message.text == "Side" and not s.found.conflicts.is_empty(),"cherry-pick")
	sign_of("conflicts","b.txt")
	press(s.submit)
	await idle()
	check("cherry-pick or revert" in said() and subject() == "Main","empty cherry-pick "+said())
	await choose("Close")
	git(["cherry-pick","--abort"],config.a,-1)
	git(["rebase","side"],config.a,1)
	await until(func(): return w.snapshot.operation == "rebase" and not s.found.conflicts.is_empty(),"rebase")
	check(s.message.text == "","no message for a rebase")
	press(s.message)
	type("No")
	press(s.submit)
	check("rebase is in progress" in said() and not s.blocked,"rebase explained")

func slow():
	put(".gitattributes","*.slow filter=slow\n")
	git(["config","filter.slow.clean","sh -c 'sleep 2; cat'"])
	for name in ["a.slow","b.slow","c.slow","d.slow"]:
		put(name,"x")
	put("b.txt","2")
	await until(func(): return w.data.working == 6,"status")
	await show_view()
	press(s.message)
	type("One ")
	# Keys typed while Git works all arrive, and an outside change stops the queued commit.
	git(["add","b.txt"])
	sign_of("unstaged","a.slow")
	for i in 20:
		type("x")
		await process_frame
	check(s.busy(),"still staging")
	key(KEY_ENTER,true)
	await create_timer(0.5).timeout
	type("lost")
	await idle()
	check(s.message.text == "One "+"x".repeat(20),"typed text "+s.message.text)
	check("M b.txt" in said() and not "a.slow" in said() and subject() == "Initial","outside stage is named "+said())
	await choose("Close")
	# Switching branches does not need the lock.
	s.message.text = "Two"
	var tip = subject()
	sign_of("unstaged","b.slow")
	press(s.submit)
	git(["symbolic-ref","HEAD","refs/heads/elsewhere"])
	git(["branch","elsewhere","main"])
	await idle()
	check("now at elsewhere" in said() and subject() == tip and s.message.text == "Two","outside branch "+said())
	await choose("Close")
	# Another repository opens after the write, and presses then act on it.
	sign_of("unstaged","c.slow")
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	key(KEY_1)
	w.zoom(1.22)
	w.orbit.finish()
	var framing = w.orbit.target.duplicate()
	# As a worktree tab does, which keeps the framing.
	w.read_tree(config.b)
	check(w.snapshot.root == config.a and not w.dialog.visible,"waits")
	await show_view()
	await until(func(): return w.snapshot.root == config.b,"then opens")
	check(not s.visible,"another worktree starts at its panels")
	check(w.orbit.target == framing,"same framing")
	check("c.slow" in git(["diff","--cached","--name-only"]),"stage finished")
	await show_view()
	sign_of("unstaged","new.txt")
	await idle()
	check(git(["diff","--cached","--name-only"],config.b) == "new.txt","acts on the open repository")
	sign_of("staged","new.txt")
	w.read_repo("inspect",config.a)
	check(w.snapshot.root == config.b,"an ordinary switch waits too")
	await until(func(): return w.snapshot.root == config.a,"and then opens")
	check(git(["diff","--cached","--name-only"],config.b) == "","after the unstage")
	# A failed stage shows its reason instead of the other repository.
	w.read_repo("inspect",config.a)
	await idle()
	await show_view()
	git(["config","filter.slow.required","true"])
	git(["config","filter.slow.clean","sh -c 'sleep 1; exit 1'"])
	sign_of("unstaged","d.slow")
	w.read_repo("inspect",config.b)
	await idle()
	check("Git could not stage" in said() and w.snapshot.root == config.a,"failure cancels the switch "+said())
	await choose("Close")
	# A failure that arrives while the Viewer reads is still explained.
	sign_of("unstaged","d.slow")
	key(KEY_ESCAPE)
	key(KEY_1)
	w.pending = {"action":"file", "ticket":w.data.request(w.data.entry("b.txt","File"))}
	w.worker.start(func():
		OS.delay_msec(2500)
		return {"text":"read"})
	await idle()
	check("Git could not stage" in said(),"explanation survives the read")

func many():
	for i in 20000:
		FileAccess.open(config.a.path_join("file%05d" % i),FileAccess.WRITE).close()
	w.read_repo("inspect",config.a)
	await idle()
	check(w.data.working == 20000,"listed")
	var start = Time.get_ticks_usec()
	key(KEY_5)
	var opening = (Time.get_ticks_usec()-start)/1000
	press(s.message)
	s.list.scroll_to_item(item("unstaged","file10000"))
	await process_frame
	put("another","x")
	var longest = 0
	var typed = ""
	var deadline = Time.get_ticks_msec()+20000
	while not "another" in s.found.unstaged:
		check(Time.get_ticks_msec() < deadline,"refresh")
		start = Time.get_ticks_usec()
		type("x")
		typed += "x"
		await process_frame
		longest = maxi(longest,(Time.get_ticks_usec()-start)/1000)
	check(s.message.text == typed,"no key lost")
	print("20,000 files: open %d ms, longest frame %d ms" % [opening,longest])

# A diff that was read before a file was staged must not replace the newer one.
func overtaken():
	put("b.txt","2\n")
	await until(func(): return "b.txt" in s.found.unstaged,"status")
	await show_view()
	click(cell("unstaged","b.txt",0))
	await until(func(): return s.patch.text.contains("+2"),"diff")
	await idle()
	var hold = [true]
	s.asked = s.wanted()
	s.reader.start(func():
		while hold[0]:
			OS.delay_msec(10)
		return {"text":"old"})
	sign_of("unstaged","b.txt")
	await until(func(): return not s.busy(),"staged")
	check(s.patch.text == "No unstaged changes" and s.reader.is_started(),"newer diff "+s.patch.text)
	hold[0] = false
	while s.reader.is_started():
		await process_frame
		check(s.patch.text == "No unstaged changes","overtaken diff "+s.patch.text)
	# The list of a search stays open while a slow stage brings in another program's commit.
	put(".gitattributes","*.slow filter=slow\n")
	git(["config","filter.slow.clean","sh -c 'sleep 2; cat'"])
	put("a.slow","x")
	await until(func(): return "a.slow" in s.found.unstaged,"another file")
	sign_of("unstaged","a.slow")
	key(KEY_K,true)
	w.query.text = "Initial"
	w.find_matches("Initial")
	var commit_tree = ["-c","user.name=A","-c","user.email=a@example.org","commit-tree","HEAD^{tree}"]
	git(["update-ref","HEAD",git(commit_tree+["-p","HEAD","-m","Agent"])])
	await until(func(): return not s.busy(),"staged slowly")
	check(w.data.commits.size() == 2 and w.dialog.visible and w.results.item_count == 1,"the list is still open")
	w.choose(0)
	await idle()
	check(w.data.subject(w.data.revision) == "Initial","search picked "+w.data.subject(w.data.revision))
	# A commit that has left the history brings back a current list.
	w.search()
	git(["update-ref","HEAD",git(commit_tree+["-m","Rewritten"])])
	w.merge_repo({"commits":w.data.commits.filter(func(c): return c.subject != "Initial")})
	w.choose(0)
	check(w.dialog.visible and w.results.item_count == 0 and not w.worker.is_started(),"no such commit")

class NoThread:
	func is_started():
		return false
	func start(_work):
		return ERR_CANT_CREATE

func failing():
	await show_view()
	check(not w.warning.visible,"no warning")
	var settings = FileAccess.get_file_as_string(config.a.path_join(".git/config"))
	put(".git/config","[broken")
	put("b.txt","2\n")
	await until(func(): return w.warning.visible,"warning")
	check(s.found.unstaged.is_empty(),"what shows is old")
	for window in [Vector2i(560,360),Vector2i(1000,700)]:
		root.size = window
		await process_frame
		check(w.top.get_parent().get_combined_minimum_size().x <= window.x-32,"the warning fits "+str(window)+str(w.top.get_parent().get_combined_minimum_size()))
	root.size = Vector2i(1200,800)
	await process_frame
	await process_frame
	press(w.warning)
	check("last read at "+w.read_at in said() and "config" in said(),"reason "+said())
	await choose("Close")
	put(".git/config",settings)
	await until(func(): return not w.warning.visible and s.found.unstaged == ["b.txt"],"catches up")
	# Staging works, but reading the repository afterwards does not.
	put(".gitattributes","*.slow filter=slow\n")
	git(["config","filter.slow.clean","sh -c 'cat; cp .git/config .git/saved; echo [broken > .git/config'"])
	put("a.slow","x")
	await until(func(): return "a.slow" in s.found.unstaged,"another file")
	s.message.text = "Mine"
	sign_of("unstaged","a.slow")
	key(KEY_ENTER,true)
	await until(func(): return not s.busy(),"staged")
	check("could not read the repository after the last change" in said() and not s.blocked and s.message.text == "Mine","unread "+said())
	DirAccess.rename_absolute(config.a.path_join(".git/saved"),config.a.path_join(".git/config"))
	git(["config","--unset","filter.slow.clean"])
	check(subject() == "Initial" and git(["diff","--cached","--name-only"]) == "a.slow","only staged")
	await choose("Close")
	await until(func(): return s.found.staged == ["a.slow"],"the list catches up")
	# Git cannot even start.
	var thread = s.writer
	s.writer = NoThread.new()
	press(s.submit)
	check("Git could not commit" in said() and not s.blocked and not s.busy() and s.message.text == "Mine","no start "+said())
	s.writer = thread
	await choose("Close")
	press(s.submit)
	await idle()
	check(subject() == "Mine" and s.message.text == "","commit after all "+said())

# As the window's own close button does.
func close_window():
	root.propagate_notification(Node.NOTIFICATION_WM_CLOSE_REQUEST)
	root.close_requested.emit()

func close():
	put(".gitattributes","*.slow filter=slow\n")
	git(["config","filter.slow.clean","sh -c 'sleep 1; cat'"])
	put("a.slow","x")
	hook("pre-commit","echo not today; exit 1")
	await until(func(): return "a.slow" in s.found.unstaged,"status")
	await show_view()
	s.message.text = "Mine"
	sign_of("unstaged","a.slow")
	key(KEY_ENTER,true)
	close_window()
	check("then closing" in w.options.get_child(-1).text,"says so")
	await idle()
	check("not today" in said() and not s.leaving and not s.blocked and s.message.text == "Mine","a failure keeps the window "+said())
	await choose("Close")
	hook("pre-commit","exit 0")
	sign_of("staged","a.slow")
	await idle()
	sign_of("unstaged","a.slow")
	key(KEY_ENTER,true)
	w.tree_exited.connect(func():
		check(subject() == "Mine" and git(["show","--name-only","--format="]) == "a.slow","committed before closing "+subject())
		print("PASS close"))
	close_window()
	await create_timer(20).timeout
	check(false,"still open")

func run():
	root.size = Vector2i(1200,800)
	config = JSON.parse_string(FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0]))
	w.snapshot = config.snapshot
	root.add_child(w)
	await process_frame
	key(KEY_5)
	check(not s.visible and w.source_button.disabled,"no repository yet")
	w.read_repo("inspect",config.a)
	await idle()
	check(w.snapshot.root == config.a and not w.source_button.disabled,"open")
	var scenario = OS.get_cmdline_user_args()[1]
	await call(scenario)
	print("PASS "+scenario)
	quit()
