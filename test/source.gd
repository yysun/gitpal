# Commit, in the last panel, through real pointer and key events against disposable Git repositories.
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

func move(pos):
	var e = InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	root.push_input(e,true)

func click(pos, double := false):
	mouse(pos,true,double)
	mouse(pos,false)

# Commit is in a panel, so its controls are where the projection puts them.
func at(p):
	w.orbit.finish()
	w.orbit.land(1)
	return w.orbit.screen(2,p)

func press(control):
	var middle = control.global_position+control.size/2
	click(at(middle) if s.is_ancestor_of(control) else middle)

func lines():
	return w.panels[1].editor.text

func has(text):
	return lines().contains(text)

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
	return at(s.list.global_position+area.get_center())

func sign_of(group, path := "", double := false):
	click(cell(group,path,s.SIGN),double)

func groups():
	return [s.found.conflicts,s.found.staged,s.found.unstaged]

# In the overview. The list has no rows to press before it is drawn once.
func show_view():
	s.release()
	for i in 2:
		if not s.visible:
			key(KEY_3,false,51)
	key(KEY_0,false,48)
	check(s.visible and w.orbit.target.panel == -1,"Commit in the overview")
	# Controls take their places a frame after the panel has its size.
	w.orbit.finish()
	w.orbit.land(1)
	for i in 3:
		await process_frame

func listed(conflicts, staged, unstaged, reason):
	await until(func(): return groups() == [conflicts,staged,unstaged],reason+" "+str([conflicts,staged,unstaged]))

func option(text):
	for control in w.options.find_children("*","Button",true,false):
		if control.text == text:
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
	# 3 faces the panel, and then switches it. Nothing has a 4 or a 5.
	for code in [KEY_4,KEY_5]:
		key(code)
		check(w.orbit.target.panel == -1 and not s.visible,"no such view")
	for shows in [false,true,false,true]:
		key(KEY_3)
		w.orbit.finish()
		w._process(0)
		check(w.orbit.target.panel == 2 and s.visible == shows and w.panels[2].title() == ("Commit" if shows else "Changes"),"3 switches "+str(shows))
	await show_view()
	check(groups() == [[],["b.txt"],["b.txt","dir/new é [1].txt","gone.txt"]],"groups "+str(groups()))
	check(item("conflicts") == null and item("staged").get_text(0) == "Staged Changes   1" and item("unstaged").get_text(0) == "Changes   3","headings")
	check(["M","U","D"] == ["b.txt","dir/new é [1].txt","gone.txt"].map(func(p): return item("unstaged",p).get_text(4)),"letters")
	check(item("unstaged","dir/new é [1].txt").get_text(1) == "dir" and s.target.text == "to main","folder and branch")
	check("main" in s.message.placeholder_text,"placeholder")
	# Each half opens in the center, and the overview stays.
	click(cell("staged","b.txt",0))
	await until(func(): return has("+staged"),"staged diff")
	check(w.data.content.label == "Staged" and w.orbit.target.panel == -1 and s.visible,"beside the list")
	key(KEY_SPACE)
	await until(func(): return lines() == "staged","text of the staged half")
	key(KEY_SPACE)
	await until(func(): return has("+staged"),"and its diff")
	click(cell("unstaged","b.txt",0))
	await until(func(): return has("-staged") and has("+unstaged"),"unstaged diff")
	key(KEY_SPACE)
	await until(func(): return lines() == "unstaged\n","text of the file")
	key(KEY_SPACE)
	await until(func(): return has("+unstaged"),"and its diff")
	check(w.data.listing().size() == 3,"previous and next walk the group")
	# The arrow keys of the list, and previous and next, go the same way.
	for step in [[KEY_DOWN,KEY_UP],[KEY_BRACKETRIGHT,KEY_BRACKETLEFT]]:
		key(step[0])
		await until(func(): return has("+fresh"),"the next file")
		await idle()
		check(s.list.get_selected() == item("unstaged","dir/new é [1].txt"),"the list follows")
		key(step[1])
		await until(func(): return has("+unstaged"),"and back")
		await idle()
		check(s.list.get_selected() == item("unstaged","b.txt"),"the list follows back")
	# A diff follows edits in place.
	put("b.txt","line\n".repeat(300)+"end")
	await until(func(): return has("+end"),"follows")
	w.panels[1].editor.scroll_vertical = 120
	await process_frame
	put("b.txt","line\n".repeat(300)+"later")
	await until(func(): return has("+later"),"edit")
	check(w.panels[1].editor.scroll_vertical == 120,"reading position")
	# Folding survives a refresh and hides nothing else.
	click(cell("unstaged","",0))
	check(item("unstaged").collapsed,"fold")
	put("z","x")
	await until(func(): return "z" in s.found.unstaged,"refresh")
	check(item("unstaged").collapsed and not item("staged").collapsed,"still folded")
	click(cell("unstaged","",0))
	# Changes lists files as before, and Commit returns as it was.
	w.focus(2)
	key(KEY_3)
	check(not s.visible and w.panels[2].rows == w.data.changes() and w.data.codes["b.txt"] == "MM","Changes as before")
	check(lines().contains("+later") and w.data.mode == "Diff","the open file stays")
	# By the name in the header, in each of its places.
	for order in [[0,1,2],[2,1,0],[0,2,1]]:
		w.orbit.drop(order)
		w.focus(-1)
		w.orbit.finish()
		w.orbit.land(1)
		var shown = s.visible
		var name = at(w.panels[2].switch_area().get_center())
		click(name)
		click(name,true)
		check(s.visible != shown and w.orbit.target.panel == -1 and not w.orbit.target.fill,"the header switches once "+str(order))
	w.orbit.drop([0,1,2])
	await show_view()
	# Typing stays in the box, until a click or Escape.
	var before = [w.orbit.target.duplicate(),w.data.mode,w.data.file]
	press(s.message)
	type("0123 wasd fr [] 你好")
	key(KEY_LEFT)
	key(KEY_DOWN)
	check(s.message.text == "0123 wasd fr [] 你好" and s.visible and w.walking.is_empty(),"typed "+s.message.text)
	check([w.orbit.target,w.data.mode,w.data.file] == before,"no shortcut acts")
	for leave in 2:
		press(s.message)
		check(s.message.has_focus(),"focus")
		if leave == 0:
			key(KEY_ESCAPE)
		else:
			click(w.orbit.screen(0,Vector2(100,20)))
		check(not s.message.has_focus(),"the box lets go "+str(leave))
		w.focus(-1)
	w.orbit.drop([0,1,2])
	w.focus(0)
	type("2")
	check(w.orbit.target.panel == 1 and not s.message.text.ends_with("2"),"then keys are shortcuts")
	# At full width a file leads to the center and Back to the list. What is out of sight is not committed.
	s.message.text = ""
	w.expand(2)
	click(cell("staged","b.txt",0))
	await until(func(): return has("+staged"),"opened at full width")
	check(w.filled(1),"in the center")
	key(KEY_ENTER,true)
	check(not s.blocked and not s.message.has_focus(),"no commit from there")
	key(KEY_LEFT,false)
	w.expand(2)
	click(cell("unstaged","z",0))
	await until(func(): return has("+x"),"another")
	w.previous()
	check(w.filled(2) and s.visible,"Back returns to Commit")
	# Another commit is a matter of Changes. The message and the open file stay.
	s.message.text = "Mine"
	w.focus(-1)
	w.show_center(false)
	w.select_revision(0)
	await idle()
	check(not s.visible and w.data.revision == 0 and w.panels[2].rows == w.data.changes() and w.data.file == "z","a commit shows its changes")
	await show_view()
	check(s.message.text == "Mine" and w.data.revision == 0 and groups()[1] == ["b.txt"],"Commit still lists the working tree")
	click(cell("staged","b.txt",0))
	await until(func(): return has("+staged"),"its diff, whatever is selected")
	check(w.data.revision == 0 and w.data.content.source == "","and the commit stays selected")
	# Clicks in History: a commit shows Changes, uncommitted work shows Commit.
	w.show_center(false)
	w.focus(-1)
	var graph = w.panels[1]
	graph.scroll(-graph.offset)
	for n in [1,0,0,1,0]:
		click(w.orbit.screen(1,Vector2(200,graph.TOP+(n+0.5)*graph.ROW)))
		await idle()
		check(w.data.revision == n-1 and s.visible == (n == 0),"row %d of History" % n)
	key(KEY_3)
	key(KEY_3)
	check(not s.visible and w.data.revision == -1,"3 still shows its Changes")
	click(w.orbit.screen(1,Vector2(200,graph.TOP+0.5*graph.ROW)))
	check(s.visible and s.message.text == "Mine","and a click Commit again, with its message")
	w.focus(-1)
	# Going to History at once wins over a diff that is still being read.
	w.open("z","Diff",true,"unstaged")
	w.show_center(false)
	await idle()
	check(w.data.mode == "Graph","History stays")
	key(KEY_K,true)
	check(w.dialog.visible,"search")
	w.find_matches("new é")
	w.choose(0)
	await idle()
	check(w.data.lines == "fresh" and w.orbit.target.panel == 1 and s.list.get_selected() == null,"search result is in view")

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
	check(item("staged","gone.txt").get_text(4) == "D" and item("staged","a 1.txt").get_text(4) == "A","staged letters")
	click(cell("staged","b.txt",0))
	await until(func(): return has("+2"),"staged diff")
	sign_of("staged")
	await idle()
	check(s.found.staged.is_empty() and lines() == "No staged changes","unstage all "+lines())
	# Two quick presses both count.
	sign_of("unstaged","b.txt")
	sign_of("unstaged","gone.txt")
	await idle()
	check(groups() == [[],["b.txt","gone.txt"],["a 1.txt","a [1].txt"]],"queued presses")
	check(s.message.text == "Keep f0" and w.orbit.target.panel == -1,"typed letters are no shortcuts")
	# A new file is all additions, and once staged no stale text.
	click(cell("unstaged","a 1.txt",0))
	await until(func(): return has("+x"),"text")
	sign_of("unstaged","a 1.txt")
	await until(func(): return not s.busy(),"staged")
	check(lines() == "No unstaged changes","stale text "+lines())
	# A slow read of one file must not appear under the next one.
	await idle()
	s.ticket = w.data.request(w.data.entry("gone.txt","Diff",true,"staged"))
	s.overtaken = false
	s.reader.start(func():
		OS.delay_msec(300)
		return {"text":"slow"})
	click(cell("staged","b.txt",0))
	await process_frame
	while not has("+2"):
		check(lines() != "slow","late text")
		await process_frame
	await idle()
	check(has("+2") and w.data.file == "b.txt","right text "+lines())
	# Staged as deleted, then created again: both halves are listed and the commit goes through.
	put("gone.txt","again")
	await until(func(): return "gone.txt" in s.found.unstaged,"created again")
	check(item("staged","gone.txt").get_text(4) == "D" and item("unstaged","gone.txt").get_text(4) == "U","two entries")
	click(cell("staged","gone.txt",0))
	await until(func(): return has("deleted file"),"staged half")
	click(cell("unstaged","gone.txt",0))
	await until(func(): return has("+again"),"new half")
	key(KEY_ENTER,true)
	await idle()
	check(subject() == "Keep f0" and git(["show","--name-status","--format=","--","gone.txt"]) == "D\tgone.txt","commit "+said())
	# A key in the middle of a drag must not stop refreshes.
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
		hook("post-commit",config.stopGit if file == "killed git" else config.stopHelper)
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
	await choose("Stage and commit")
	await idle()
	check("now at other" in said() and subject() == "killed helper" and git(["diff","--cached","--name-only"]) == "","too late "+said())
	await choose("Close")
	await until(func(): return s.target.text == "to other","branch beside Commit")
	check(s.message.text == "All","message kept")
	press(s.submit)
	await choose("Stage and commit")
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
	check(groups() == [["b.txt"],[],["unrelated"]] and item("conflicts","b.txt").get_text(4) == "!","conflict")
	check(s.message.text == "Merge branch 'side'","prepared message "+s.message.text)
	click(cell("conflicts","b.txt",0))
	await until(func(): return has("<<<<<<<"),"conflict diff")
	press(s.submit)
	check("merge conflicts" in said(),"conflicts explained")
	await choose("Close")
	git(["merge","--abort"])
	await until(func(): return s.message.text == "","message goes with the merge")
	git(["merge","side"],config.a,1)
	await until(func(): return s.message.text == "Merge branch 'side'" and not s.found.conflicts.is_empty(),"and returns")
	# + on markers and Commit at once: the question ends the commit and can be answered.
	for answer in ["Cancel","Stage anyway"]:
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
	await until(func(): return w.snapshot.root == config.b,"then opens")
	check(s.visible and groups() == [[],[],["new.txt"]],"another worktree keeps the view")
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
	# A failure that arrives while another file is read is still explained.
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
	key(KEY_3)
	key(KEY_3)
	check(s.visible,"Commit")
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
	await until(func(): return has("+2"),"diff")
	await idle()
	var hold = [true]
	s.overtaken = false
	s.reader.start(func():
		while hold[0]:
			OS.delay_msec(10)
		return {"text":"old"})
	sign_of("unstaged","b.txt")
	await until(func(): return not s.busy(),"staged")
	check(lines() == "No unstaged changes" and s.reader.is_started(),"newer diff "+lines())
	hold[0] = false
	while s.reader.is_started():
		await process_frame
		check(lines() == "No unstaged changes","overtaken diff "+lines())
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

# What an independent review found: keys and presses that came too early or too far away.
func quick():
	for i in 4:
		put("f%d" % i,"text %d" % i)
	await until(func(): return w.data.working == 4,"status")
	await show_view()
	# A list out of sight is brought up, not committed.
	sign_of("unstaged","f3")
	await idle()
	s.message.text = "Seen"
	for hide in [func(): key(KEY_1),func(): w.expand(1)]:
		hide.call()
		w.orbit.finish()
		w.orbit.land(1)
		check(not s.in_sight(),"out of sight")
		key(KEY_ENTER,true)
		check(not s.blocked and not s.busy() and w.orbit.target.panel == 2,"faces Commit first")
		w.orbit.finish()
		w.orbit.land(1)
		await process_frame
		check(s.in_sight() and subject() == "Initial","nothing committed")
		if w.orbit.target.fill:
			w.fill()
	key(KEY_ENTER,true)
	await idle()
	check(subject() == "Seen","then it commits "+said())
	# In History the arrow keys move through commits, also after a file was picked in Commit.
	for leave in [func(): key(KEY_2),func(): w.show_center(false),func(): w.previous()]:
		w.show_center(false)
		w.select_revision(-1)
		await show_view()
		click(cell("unstaged","f0",0))
		await until(func(): return has("+text 0"),"a file")
		await idle()
		check(s.list.has_focus(),"its list has the arrow keys")
		leave.call()
		if w.data.mode != "Graph":
			key(KEY_2)
		key(KEY_DOWN)
		await idle()
		check(w.data.mode == "Graph" and w.data.revision == 0,"Down selects a commit")
	w.select_revision(-1)
	await show_view()
	click(cell("unstaged","f0",0))
	await until(func(): return w.data.mode == "Diff" and w.data.file == "f0","again")
	await idle()
	key(KEY_ESCAPE)
	check(not s.list.has_focus(),"Escape releases the list")
	# Presses that follow each other faster than the reads.
	var ends = func(file, mode, reason):
		await idle()
		check(w.data.file == file and w.data.mode == mode and has("text "+file.right(1)) and s.list.get_selected() == item("unstaged",file),reason+" "+str([w.data.file,w.data.mode,lines()]))
	key(KEY_BRACKETRIGHT)
	key(KEY_BRACKETRIGHT)
	await ends.call("f2","Diff","next twice")
	key(KEY_BRACKETLEFT)
	key(KEY_BRACKETLEFT)
	key(KEY_SPACE)
	await ends.call("f0","File","previous twice, then its text")
	key(KEY_BRACKETRIGHT)
	await ends.call("f1","File","the next text")
	w.panels[1].editor.select(0,0,0,2)
	key(KEY_SPACE)
	key(KEY_SPACE)
	await ends.call("f1","File","there and back")
	check(w.panels[1].editor.get_selected_text() == "te","in the same place")
	click(cell("unstaged","f0",0))
	await process_frame
	key(KEY_SPACE)
	key(KEY_BRACKETRIGHT)
	await ends.call("f1","File","a click counts for what follows")
	# While another file is read, the message and the signs still work.
	s.message.text = ""
	w.pending = {"action":"file", "ticket":w.data.request(w.data.entry("b.txt","File"))}
	w.slow = Time.get_ticks_msec()+100
	w.worker.start(func():
		OS.delay_msec(600)
		return {"text":"read"})
	press(s.message)
	type("12f")
	sign_of("unstaged","f0")
	await create_timer(0.3).timeout
	type("3")
	check(s.message.text == "12f3" and s.message.has_focus() and not w.orbit.target.fill and w.worker.is_started(),"typed during a read "+s.message.text)
	await idle()
	check(w.data.lines == "read" and s.found.staged == ["f0"] and s.message.text == "12f3","both arrive")
	# A question stays when the read ends, and a row that is pressed meanwhile wins.
	sign_of("staged","f0")
	await idle()
	var slowly = func():
		w.pending = {"action":"file", "ticket":w.data.request(w.data.entry("gone.txt","File"))}
		w.slow = Time.get_ticks_msec()+100
		w.worker.start(func():
			OS.delay_msec(400)
			return {"text":"late"})
	slowly.call()
	press(s.submit)
	await until(func(): return w.data.lines == "late" and not w.worker.is_started(),"read behind the question")
	check("no staged changes" in said(),"the question stays "+said())
	await choose("Cancel")
	slowly.call()
	click(cell("unstaged","f2",0))
	await until(func(): return has("+text 2"),"the row opens")
	await idle()
	check(w.data.file == "f2" and has("+text 2") and not w.dialog.visible,"and stays open "+lines())
	# Without Commit in the way, a slow read says so until it ends.
	s.release()
	slowly.call()
	await until(func(): return "Reading…" in w.options.get_children().filter(func(c): return c is Label).map(func(c): return c.text),"notice")
	await idle()
	check(not w.dialog.visible and w.data.lines == "late","the notice goes")
	await show_view()
	sign_of("unstaged","f0")
	await idle()
	# A press on a panel that still changes places.
	s.message.text = "Moving"
	w.orbit.drop([2,1,0])
	var spot = func(): return w.orbit.screen(2,s.submit.get_global_rect().get_center())
	await until(func(): return w.orbit.hit(spot.call()) == 2,"the button is in front")
	check(w.orbit.settling,"still moving")
	var pressed = spot.call()
	mouse(pressed,true)
	for i in 5:
		await process_frame
	mouse(pressed,false)
	await idle()
	check(subject() == "Moving","the press counts "+said())
	w.orbit.drop([0,1,2])
	await show_view()
	# The wheel over the header scrolls the list, and nothing stays lit.
	for i in 60:
		put("t%02d" % i,"x")
	await until(func(): return s.found.unstaged.size() > 60,"a long list")
	for i in 2:
		await process_frame
	var wheel = InputEventMouseButton.new()
	wheel.button_index = MOUSE_BUTTON_WHEEL_DOWN
	wheel.factor = 1
	wheel.pressed = true
	wheel.position = at(Vector2(100,20))
	wheel.global_position = wheel.position
	root.push_input(wheel,true)
	await process_frame
	check(s.list.get_scroll().y > 0,"the header scrolls the list")
	s.list.scroll_to_item(item("unstaged"))
	# File shows in the center, so its text takes the pointer there.
	check(w.data.mode != "Graph","a file in the center")
	for away in [at(Vector2(100,20)),w.orbit.screen(1,Vector2(300,300)),w.orbit.screen(0,Vector2(100,300)),Vector2(600,30)]:
		move(at(s.submit.get_global_rect().get_center()))
		check(s.submit.is_hovered(),"lit under the pointer")
		move(away)
		check(not s.submit.is_hovered(),"and not after it "+str(away))
	# A diff read before a slow stage ends is read again at once.
	put(".gitattributes","*.slow filter=slow\n")
	git(["config","filter.slow.clean","sh -c 'sleep 1; cat'"])
	put("a.slow","x")
	await until(func(): return "a.slow" in s.found.unstaged,"a slow file")
	await idle()
	sign_of("unstaged","a.slow")
	click(cell("unstaged","a.slow",0))
	await until(func(): return has("+x") and w.data.file == "a.slow","old diff")
	check(s.busy(),"still staging")
	w.stop_watch()
	w.health_check = 1000.0
	await until(func(): return lines() == "No unstaged changes","read again without the watcher "+lines())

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
	for window in [Vector2i(560,360),Vector2i(900,700)]:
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
	# Break the refresh only after Git writes the index. A clean filter runs too early.
	hook("post-index-change","echo '[broken' > .git/config")
	s.message.text = "Mine"
	sign_of("unstaged","b.txt")
	key(KEY_ENTER,true)
	await until(func(): return not s.busy(),"staged")
	check("could not read the repository after the last change" in said() and not s.blocked and s.message.text == "Mine","unread "+said())
	hook("post-index-change","exit 0")
	put(".git/config",settings)
	check(subject() == "Initial" and git(["diff","--cached","--name-only"]) == "b.txt","only staged")
	await choose("Close")
	await until(func(): return s.found.staged == ["b.txt"],"the list catches up")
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

func discard():
	var bin = config.a.get_base_dir().path_join("bin")
	DirAccess.make_dir_absolute(bin)
	var state = {"calls":0, "after":func(): pass}
	var moving = func(path):
		state.calls += 1
		DirAccess.rename_absolute(path,bin.path_join(str(state.calls)))
		state.after.call()
		return OK
	s.trash = moving
	var body = func(path): return FileAccess.get_file_as_string(config.a.path_join(path))
	var binned = func(): return FileAccess.get_file_as_string(bin.path_join(str(state.calls)))
	var undo = func(path, double = false): click(cell("unstaged",path,s.DISCARD),double)
	var asked = func(title):
		await until(func(): return title in said() and not s.busy(),"asks "+title+" "+said())
		check(not s.blocked,"the question takes input")
	put("b.txt","staged\n")
	put("whole.txt","1")
	git(["add","b.txt","whole.txt"])
	put("b.txt","mine\n")
	put("dir/new é [1].txt","fresh")
	DirAccess.remove_absolute(config.a.path_join("gone.txt"))
	await until(func(): return w.data.working == 4,"status")
	await show_view()
	check(s.found.unstaged.all(func(path): return item("unstaged",path).get_text(s.DISCARD) == "↺"),"signs")
	check(item("unstaged").get_text(s.DISCARD) == "" and item("staged").get_text(s.DISCARD) == "" and item("staged","b.txt").get_text(s.DISCARD) == "","no other signs")
	# Cancel, then an edited file with a staged half.
	undo.call("b.txt")
	check(s.blocked,"input is held")
	undo.call("b.txt",true)
	await asked.call("Discard changes?")
	check("b.txt" in said() and "staged version" in said(),"names the file "+said())
	await choose("Cancel")
	await idle()
	check(body.call("b.txt") == "mine\n" and state.calls == 0,"cancel")
	undo.call("b.txt")
	await asked.call("Discard changes?")
	await choose("Discard")
	# Presses meanwhile are not lined up, and a background fetch has to wait for the restore.
	state.after = func(): (func(): state.order = [s.running.get("trashed",false),s.queue.map(func(step): return step.action)]).call_deferred()
	sign_of("unstaged","b.txt")
	s.message.text = "Too early"
	key(KEY_ENTER,true)
	s.fetch(true)
	await idle()
	check(body.call("b.txt") == "staged\n" and binned.call() == "mine\n" and "b.txt" in s.found.staged and not "b.txt" in s.found.unstaged,"discarded "+said())
	check(state.order == [true,["fetch"]],"restore comes first "+str(state.order))
	state.after = func(): pass
	check(subject() == "Initial" and not w.dialog.visible and not s.blocked,"nothing else happened "+said())
	# New and deleted files.
	undo.call("dir/new é [1].txt")
	await asked.call("Discard new file?")
	await choose("Move to "+s.bin())
	await idle()
	check(binned.call() == "fresh" and s.found.unstaged == ["gone.txt"],"new file")
	undo.call("gone.txt")
	await asked.call("Restore deleted file?")
	await choose("Restore")
	await idle()
	check(body.call("gone.txt") == "1\n" and s.found.unstaged.is_empty() and state.calls == 2,"restored")
	# What is open must be what is discarded.
	put("gone.txt","seen\n")
	await until(func(): return "gone.txt" in s.found.unstaged,"edited")
	for kind in ["Diff","File"]:
		if kind == "Diff":
			click(cell("unstaged","gone.txt",0))
		else:
			w.open("gone.txt","File")
		await until(func(): return has("seen") and w.data.content.kind == kind,"open "+kind)
		await idle()
		w.data.lines = w.data.lines.replace("seen","older")
		await show_view()
		undo.call("gone.txt")
		await until(func(): return "changed since GitPal showed it" in said(),"outdated "+kind+" "+said())
		await choose("Close")
		await until(func(): return has("seen"),"up to date")
	undo.call("gone.txt")
	await asked.call("Discard changes?")
	put("gone.txt","late\n")
	await choose("Discard")
	await until(func(): return "changed after you were asked" in said(),"late edit "+said())
	check(body.call("gone.txt") == "late\n" and state.calls == 2,"late edit stays")
	await choose("Close")
	await idle()
	# A Trash that refuses, and one that only claims to work.
	for answer in [FAILED,OK]:
		s.trash = func(_path): return answer
		undo.call("gone.txt")
		await asked.call("Discard changes?")
		await choose("Discard")
		await until(func(): return "Nothing was discarded" in said(),"refusal "+said())
		check(not "edits you discarded" in said() and body.call("gone.txt") == "late\n","file stays "+said())
		await choose("Close")
	check(not s.behind,"the list still counts")
	s.trash = moving
	# Trouble after the move always says where the edits are.
	state.after = func(): put("gone.txt","theirs\n")
	undo.call("gone.txt")
	await asked.call("Discard changes?")
	await choose("Discard")
	await until(func(): return "left that version alone" in said(),"written again "+said())
	check("with the edits you discarded" in said() and binned.call() == "late\n" and body.call("gone.txt") == "theirs\n","both versions")
	await choose("Close")
	await idle()
	state.after = func(): put(".git/index.lock","")
	undo.call("gone.txt")
	await asked.call("Discard changes?")
	await choose("Discard")
	await until(func(): return "index.lock" in said(),"locked "+said())
	check("with the edits you discarded" in said() and not "Nothing was" in said(),"no false claim "+said())
	DirAccess.remove_absolute(config.a.path_join(".git/index.lock"))
	state.after = func(): pass
	await choose("Close")
	await until(func(): return s.found.unstaged == ["gone.txt"] and item("unstaged","gone.txt").get_text(4) == "D","listed as deleted")
	await idle()
	undo.call("gone.txt")
	await asked.call("Restore deleted file?")
	await choose("Restore")
	await idle()
	check(body.call("gone.txt") == "1\n","second try")
	# + comes first, so there is nothing left to discard.
	put("gone.txt","kept\n")
	await until(func(): return "gone.txt" in s.found.unstaged,"edited again")
	sign_of("unstaged","gone.txt")
	undo.call("gone.txt")
	await until(func(): return "no unstaged changes" in said(),"staged first "+said())
	await choose("Close")
	await idle()
	check(body.call("gone.txt") == "kept\n" and "gone.txt" in s.found.staged,"staged")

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
	w.dialog.hide()
	key(KEY_3)
	key(KEY_3)
	check(w.orbit.target.panel == 2 and not s.visible,"no repository yet")
	w.focus(-1)
	w.read_repo("inspect",config.a)
	await idle()
	check(w.snapshot.root == config.a and w.panels[2].switchable(),"open")
	var scenario = OS.get_cmdline_user_args()[1]
	await call(scenario)
	print("PASS "+scenario)
	quit()
