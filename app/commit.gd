# Commit: review, stage and commit working tree changes the way VS Code does. It shares the
# last panel with Changes, and its diffs open in the center like any other file.
# Writes run one at a time on their own thread. Each answer brings a fresh snapshot, and
# only then does the next press act, so nothing is decided on an outdated list.
extends VBoxContainer

const Tokens = preload("res://design_tokens.gd")
const TITLES = {"conflicts":"Merge Changes", "staged":"Staged Changes", "unstaged":"Changes"}
const DISCARD = 2 # the column with ↺
const SIGN = 3 # the column with + or −

var palette: Dictionary
var w # the workspace
var message := TextEdit.new()
var submit := Button.new()
var target := Label.new()
var list := Tree.new()

var root_path := ""
var drafts := {} # unsent messages by repository
var given := {} # the last message Git prepared, by repository
var found: Dictionary:
	get: return w.data.found
var letters: Dictionary:
	get: return w.data.letters
var drawn := {} # the letters that the list shows
var items := {} # its rows by [group, path]
var folded := {}
var filling := false

func _init(workspace):
	w = workspace
	hide()

func _ready():
	# A panel has its own viewport, where the theme of the window does not reach.
	apply_palette()
	add_theme_constant_override("separation",8)
	message.custom_minimum_size.y = 76
	message.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	# Menus and dragged text would appear as if the panel were flat.
	message.context_menu_enabled = false
	message.drag_and_drop_selection_enabled = false
	# The engine places the window of an input method for a flat panel too. Correct it after that.
	message.draw.connect(place_input)
	add_child(message)
	var row := HBoxContainer.new()
	add_child(row)
	submit.text = "✓  Commit"
	submit.focus_mode = FOCUS_NONE
	row.add_child(submit)
	target.size_flags_horizontal = SIZE_EXPAND_FILL
	target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	row.add_child(target)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.columns = 5
	list.hide_root = true
	list.select_mode = Tree.SELECT_ROW
	for i in 5:
		list.set_column_expand(i,i < 2)
		list.set_column_clip_content(i,i < 2)
	list.set_column_expand_ratio(0,2)
	list.set_column_expand_ratio(1,1)
	list.set_column_custom_minimum_width(DISCARD,24)
	list.set_column_custom_minimum_width(SIGN,24)
	list.set_column_custom_minimum_width(4,22)
	list.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	list.allow_reselect = true
	list.auto_tooltip = false
	list.item_selected.connect(pick)
	list.item_collapsed.connect(func(item): if not filling: folded[item.get_metadata(0)[0]] = item.collapsed)
	add_child(list)

func apply_palette():
	palette = w.palette
	theme = w.preview_theme.control_theme() if w.preview_theme else w.theme
	message.add_theme_stylebox_override("normal",field())
	message.add_theme_color_override("font_color",palette.FOREGROUND)
	var fills := {"normal":palette.BUTTON_BACKGROUND, "hover":palette.BUTTON_HOVER_BACKGROUND, "pressed":palette.BUTTON_PRESSED_BACKGROUND}
	for state in fills:
		var face := field()
		face.bg_color = fills[state]
		face.set_content_margin(SIDE_LEFT,14)
		face.set_content_margin(SIDE_RIGHT,14)
		submit.add_theme_stylebox_override(state,face)
	target.add_theme_color_override("font_color",palette.DESCRIPTION_FOREGROUND)
	list.add_theme_stylebox_override("panel",field())
	if list.get_root():
		fill()

func field() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = palette.INPUT_BACKGROUND
	style.set_border_width_all(1)
	style.border_color = palette.INPUT_BORDER
	style.set_corner_radius_all(Tokens.CONTROL_RADIUS)
	style.set_content_margin_all(6)
	return style

func place_input():
	if message.has_focus() and DisplayServer.has_feature(DisplayServer.FEATURE_IME):
		var caret: Vector2 = w.orbit.screen(2,message.global_position+message.get_caret_draw_pos())
		DisplayServer.window_set_ime_position(Vector2i(get_window().get_screen_transform()*caret))

# Show this or Changes.
func switch(on: bool):
	if visible != on:
		visible = on
		w.panels[2].refresh()

func release():
	get_viewport().gui_release_focus()

# Whether the button and the list are in the window, with no other panel in front.
func in_sight() -> bool:
	return [submit,list].all(func(control):
		var middle: Vector2 = w.orbit.screen(2,control.global_position+control.size/2)
		return Rect2(Vector2.ZERO,w.size).has_point(middle) and w.orbit.hit(middle) == 2)

# --- What is listed

# Follow the snapshot. Nothing here may disturb what is being typed.
func update():
	if w.snapshot.root != root_path:
		drafts[root_path] = message.text
		root_path = w.snapshot.root
		message.text = drafts.get(root_path,"")
		folded.clear()
	var prepared: String = w.snapshot.get("message","")
	var before: String = given.get(root_path,"")
	if prepared != before:
		given[root_path] = prepared
		if message.text.strip_edges().is_empty() or message.text == before:
			message.text = prepared
	if drawn != letters or list.get_root() == null:
		fill()
	var branch := branch_name()
	target.text = "to "+branch
	var enter := "⌘Enter" if OS.get_name() == "macOS" else "Ctrl+Enter"
	message.placeholder_text = 'Message (%s to commit on "%s")' % [enter,branch]

func branch_name() -> String:
	return w.snapshot.label.left(w.snapshot.label.rfind(" · ")) if " · " in w.snapshot.label else w.snapshot.label

func fill():
	filling = true
	drawn = letters
	items.clear()
	var open := shown()
	var bar: VScrollBar
	for child in list.get_children(true):
		if child is VScrollBar:
			bar = child
	var place := bar.value
	list.clear()
	var top := list.create_item()
	for group in found:
		if found[group].is_empty():
			continue
		var heading := list.create_item(top)
		heading.set_metadata(0,[group,""])
		heading.set_text(0,TITLES[group]+"   %d" % found[group].size())
		heading.set_custom_color(0,palette.WARNING_FOREGROUND if group == "conflicts" else palette.TEXT_LINK_FOREGROUND)
		for i in 5:
			heading.set_selectable(i,false)
		sign_cell(heading,group)
		for path in found[group]:
			var item := list.create_item(heading)
			var code: String = letters[group][path]
			item.set_metadata(0,[group,path])
			item.set_text(0,path.get_file())
			item.set_custom_color(0,palette.FOREGROUND)
			item.set_text(1,path.get_base_dir())
			item.set_custom_color(1,palette.DESCRIPTION_FOREGROUND)
			item.set_custom_font_size(1,Tokens.FONT_CAPTION)
			sign_cell(item,group)
			if group == "unstaged":
				item.set_text(DISCARD,"↺")
				item.set_text_alignment(DISCARD,HORIZONTAL_ALIGNMENT_CENTER)
				item.set_custom_color(DISCARD,palette.TEXT_LINK_FOREGROUND)
				item.set_custom_font_size(DISCARD,Tokens.FONT_COMMIT_ACTION)
			item.set_text(4,code)
			var status_color: Color = palette.GIT_DECORATION_MODIFIED_RESOURCE_FOREGROUND
			if code in ["A","U"]:
				status_color = palette.GIT_DECORATION_ADDED_RESOURCE_FOREGROUND
			elif code in ["D","!"]:
				status_color = palette.GIT_DECORATION_DELETED_RESOURCE_FOREGROUND
			item.set_custom_color(4,status_color)
			items[[group,path]] = item
			if open == [group,path]:
				item.select(0)
		heading.collapsed = folded.get(group,false)
	filling = false
	if place > 0:
		await get_tree().process_frame
		bar.value = place

func sign_cell(item: TreeItem, group: String):
	item.set_text(SIGN,"−" if group == "staged" else "+")
	item.set_text_alignment(SIGN,HORIZONTAL_ALIGNMENT_CENTER)
	item.set_custom_color(SIGN,palette.TEXT_LINK_FOREGROUND)
	item.set_custom_font_size(SIGN,Tokens.FONT_COMMIT_ACTION)

# --- The diff of the selected row

var reader := Thread.new()
var overtaken := false # something newer arrived while the reader was still at work
var ticket := 0 # the last request

# The open file, or the one that is being read and about to replace it.
func latest() -> Dictionary:
	return w.data.wanted if reader.is_started() and ticket == w.data.generation else w.data.content

func shown() -> Array:
	var open := latest()
	return [open.side,open.file] if open.get("side","") != "" else []

# Files also change with previous and next, and in the other panels.
func mark():
	var item: TreeItem = items.get(shown())
	if item == list.get_selected():
		return
	filling = true
	list.deselect_all()
	if item:
		item.select(0)
		list.scroll_to_item(item)
	filling = false

# Opening can turn the view, so the list finishes with the press first.
func pick():
	if not filling:
		var value = list.get_selected().get_metadata(0)
		w.open.call_deferred(value[1],"Diff",true,value[0])

# These reads never hold up the keyboard or the presses on signs.
func read(asked: int):
	ticket = asked
	if reader.is_started():
		overtaken = true
		return
	overtaken = false
	var open: Dictionary = w.data.wanted
	reader.start(w.execute.bind(w.snapshot.node,w.snapshot.helper,{"action":open.kind.to_lower(), "git":w.snapshot.git,
		"root":w.snapshot.root, "path":open.file, "side":open.side}))

# --- Writing

var writer = Thread.new()
var queue := []
var running := {}
var blocked := false # from the Commit press until its answer
var waiting := Callable() # a repository to open once nothing is being written
var behind := false # the last write is done, but what it left could not be read yet
var leaving := false # the window closes once nothing is being written

func busy() -> bool:
	return writer.is_started() or not queue.is_empty()

func poll():
	if reader.is_started() and not reader.is_alive():
		var result = reader.wait_to_finish()
		# Nothing to do if something else is open by now.
		if ticket == w.data.generation:
			if overtaken:
				read(ticket)
			else:
				w.arrived(ticket,result.get("text",result.get("error","")),result.has("error"),result.get("markup"))
	# The window may be reading behind its own dialog. Let it finish first.
	if writer.is_started() and not writer.is_alive() and not w.worker.is_started():
		written(writer.wait_to_finish())

func finish():
	for thread in [reader,writer]:
		if thread.is_started():
			thread.wait_to_finish()

# Whether the window may close now. Otherwise it does after the presses so far, unless
# one fails or asks something. Closing again drops what has not started.
func leave() -> bool:
	if leaving or not busy():
		return true
	leaving = true
	waiting = Callable()
	hold("Finishing in Git, then closing… Close again to skip what has not started.")
	return false

func toggle(value: Array):
	var paths: Array = [value[1]] if value[1] != "" else found[value[0]].duplicate()
	queue.append({"action":"unstage" if value[0] == "staged" else "stage", "paths":paths})
	next()

# Ask, move the file to the Trash, then let Git bring back the staged version. Input is held
# throughout, apart from the question, so that no other press gets between the steps.
func discard(path: String):
	var step := {"action":"discard", "paths":[path]}
	# What is on screen may be older than the file.
	if w.data.reading and w.data.content.get("source","-") == "" and w.data.content.file == path:
		step.view = w.data.followed()
		step.lines = w.data.lines
	queue.append(step)
	hold("Checking the file…")
	next()

var trash := func(path: String) -> Error:
	return OS.move_to_trash(path.replace("/","\\") if OS.get_name() == "Windows" else path)

# The helper checked the file just now. Nothing is lost if it changed since: the Trash gets what is there.
func move_to_trash(step: Dictionary):
	if trash.call(w.snapshot.root.path_join(step.paths[0])) == OK:
		step.trashed = true
		queue.push_front(step)
		next()
		return
	halt()
	w.dirty = true
	w.cooldown = 0.0
	explain("Nothing was discarded. %s could not be moved to the %s." % [step.paths[0],bin()],"Could not discard")

func bin() -> String:
	return "Recycle Bin" if OS.get_name() == "Windows" else "Trash"

func explain_failure(step: Dictionary, error: String):
	if step.get("trashed",false):
		explain("%s is in the %s, with the edits you discarded.\n\n%s\n\nIf the file is listed as deleted, press ↺ on it to finish." % [step.paths[0],bin(),error],"Discarded, but not restored")
	else:
		# The commit may exist all the same. Then the text says what is known.
		explain(error,"" if error.begins_with("Check the repository") else "Git could not "+step.action)

func staged() -> Array:
	return found.staged.map(func(path): return [path,letters.staged[path]])

func commit():
	if blocked:
		return
	if message.text.strip_edges().is_empty():
		if not busy() and refusal() == "There are no changes to commit.":
			explain(refusal())
		else:
			message.grab_focus()
		return
	var touched := []
	for step in [running]+queue:
		touched.append_array(step.get("paths",[]))
	queue.append({"action":"commit", "message":message.text, "label":w.snapshot.label, "head":w.snapshot.head,
		"staged":staged(), "touched":touched})
	hold()
	next()

func fetch(automatic := false):
	w.next_fetch = Time.get_ticks_msec()+w.FETCH_INTERVAL_MS
	queue.append({"action":"fetch","automatic":automatic})
	if not automatic:
		hold("Fetching…")
	next()

func transfer(action: String, head: String, label: String, destination: Dictionary):
	queue.append({"action":action,"head":head,"label":label,"destination":destination})
	hold("Pulling…" if action == "pull" else "Pushing…")
	next()

func remove_worktree(item: Dictionary):
	queue.append({"action":"remove","cleanup":item})
	hold("Checking and removing worktree…")
	next()

# One that cannot be removed does not stop the others. What is left over is reported at the end.
func remove_worktrees(items: Array):
	var batch := {"ignored":[], "failed":[]}
	for item in items:
		queue.append({"action":"remove","cleanup":item,"batch":batch})
	hold("Checking and removing worktrees…")
	next()

# Say what is left after the last of them.
func settle(batch: Dictionary):
	halt()
	var failed := "\n\n".join(batch.failed)
	if batch.ignored.is_empty():
		explain(failed,"Some worktrees were not fully removed")
		return
	var listed := "\n\n".join(batch.ignored.map(func(item):
		var more: int = item.ignored.size()-5
		return item.path+"\n    "+"\n    ".join(item.ignored.slice(0,5))+("\n    … and %d more" % more if more > 0 else "")))
	if failed != "":
		listed += "\n\nNot fully removed for other reasons:\n\n"+failed
	var count: int = batch.ignored.size()
	ask("%d worktree%s left, because removing %s also permanently deletes these ignored files and folders, including their contents." % [
		count," is" if count == 1 else "s are","it" if count == 1 else "them"],
		remove_worktrees.bind(batch.ignored),"Remove and delete","Delete ignored files too?",passage(listed))

func switch_branch(branch: String):
	queue.append({"action":"switch", "branch":branch, "label":w.snapshot.label, "head":w.snapshot.head})
	hold("Switching branches…")
	next()

func hold(text := "Committing… Hooks can take a while."):
	blocked = true
	w.progress(text)

func refusal() -> String:
	var operation: String = w.snapshot.get("operation","")
	if operation == "rebase":
		return "A rebase is in progress. Finish it in a terminal, because a commit here would replace the author."
	if not found.conflicts.is_empty():
		return "There are merge conflicts. Resolve them and stage the files before committing."
	if found.staged.is_empty() and operation == "pick":
		return "Nothing is staged for this cherry-pick or revert. Stage its files, or finish it in a terminal."
	if found.staged.is_empty() and found.unstaged.is_empty() and operation != "merge":
		return "There are no changes to commit."
	return ""

func next():
	if writer.is_started() or queue.is_empty():
		return
	running = queue.pop_front()
	if running.action == "commit" and not running.has("paths") and not ready_to_commit():
		running = {}
		return
	# A refresh that started earlier describes the repository before this write.
	w.obsolete = true
	running.open = w.data.followed()
	# A watched folder can refuse to be deleted on Windows.
	if running.action == "remove":
		w.unwatch()
	var request := running.merged({"root":w.snapshot.root, "git":w.snapshot.git}).merged(running.open)
	for own in ["open","view","lines"]:
		request.erase(own)
	if writer.start(w.execute.bind(w.snapshot.node,w.snapshot.helper,request)) != OK:
		var step := running
		running = {}
		halt()
		explain_failure(step,"Could not start Git."+("" if step.get("trashed",false) else " Nothing was changed."))

# The presses before this one are done. Anything else that changed was never on screen.
func ready_to_commit() -> bool:
	if behind:
		halt()
		explain("Nothing was committed. GitPal could not read the repository after the last change, so the list may be out of date. Wait until it is up to date and try again.")
		return false
	var others := func(entries): return entries.filter(func(entry): return entry[0] not in running.touched)
	if running.label != w.snapshot.label or running.head != w.snapshot.head:
		halt()
		explain("Nothing was committed. You saw "+running.label+", but the repository is now at "+w.snapshot.label+".")
		return false
	var seen: Array = others.call(running.staged)
	var now: Array = others.call(staged())
	if seen != now:
		var differ := now.filter(func(entry): return entry not in seen)+seen.filter(func(entry): return entry not in now)
		halt()
		explain("Nothing was committed. What is staged changed meanwhile:\n"+"\n".join(differ.slice(0,20).map(func(entry): return entry[1]+" "+entry[0]))+"\n\nReview the list and try again.")
		return false
	var reason := refusal()
	if reason != "":
		halt()
		explain(reason)
		return false
	running.staged = staged()
	if running.staged.is_empty() and w.snapshot.get("operation","") != "merge":
		var step := running.merged({"paths":found.unstaged.duplicate()})
		halt()
		ask("There are no staged changes to commit.\n\nWould you like to stage all your changes and commit them directly?",func():
			queue.append(step)
			hold()
			next(),"Stage and commit","Nothing is staged")
		return false
	return true

# A failure or a question ends everything that was lined up.
func halt():
	queue.clear()
	waiting = Callable()
	blocked = false
	leaving = false
	w.dialog.hide()

func written(result: Dictionary):
	var step := running
	running = {}
	if result.get("trash",false):
		move_to_trash(step)
		return
	var fresh = result.get("fresh",{})
	var outdated: bool = step.has("view") and (step.open != step.view or not fresh.has("preview") or w.data.clean(fresh.preview) != step.lines)
	if fresh.get("root") == w.snapshot.root:
		w.merge_repo(fresh,step.open)
		# A file opened meanwhile may have been read before the write.
		if step.open != w.data.followed():
			w.dirty = true
			w.cooldown = 0.0
	else:
		behind = true
		w.dirty = true
		w.cooldown = 0.0
	if step.has("batch"):
		if result.has("question"):
			step.batch.ignored.append(step.cleanup.merged({"ignored":result.ignored},true))
		elif result.has("error"):
			step.batch.failed.append(step.cleanup.branch+": "+result.error)
		if queue.any(func(other): return other.has("batch")):
			next()
			return
		if not step.batch.ignored.is_empty() or not step.batch.failed.is_empty():
			settle(step.batch)
			return
	# Background failures belong in the menu. Leave dialogs and queued edits intact.
	if step.get("automatic",false):
		w.fetch_error = result.get("error","")
	elif result.has("question"):
		halt()
		if step.action == "remove":
			ask(result.question,remove_worktree.bind(step.cleanup.merged({"ignored":result.ignored},true)),"Remove and delete","Delete ignored files too?")
			return
		if step.action == "discard":
			if outdated:
				explain("Nothing was discarded. %s changed since GitPal showed it. Review it and try again." % step.paths[0],"Could not discard")
			else:
				ask(result.question,func():
					queue.append({"action":"discard", "paths":step.paths, "seen":result.seen})
					hold("Discarding…")
					next(),result.yes,result.title)
			return
		ask(result.question,func():
			queue.append({"action":step.action, "paths":step.paths, "anyway":true})
			next(),"Stage anyway","Unresolved conflicts")
		return
	elif result.has("error"):
		halt()
		if result.get("kept",false):
			explain(result.error,"Could not discard")
		else:
			explain_failure(step,result.error)
		return
	elif step.action in ["switch","fetch","pull","push","remove","discard"]:
		if step.action == "fetch":
			w.fetch_error = ""
		blocked = false
		w.dialog.hide()
		if step.action in ["switch","pull"] and not behind:
			w.head()
	elif step.action == "commit":
		blocked = false
		w.dialog.hide()
		message.text = ""
		if visible:
			message.grab_focus()
		if result.has("notice"):
			leaving = false
			explain(result.notice,"Committed, with a difference")
	next()
	if leaving and not busy():
		w.get_tree().quit()
	elif not busy() and waiting.is_valid():
		var open_now := waiting
		waiting = Callable()
		open_now.call()

func explain(text: String, title := ""):
	w.prompt()
	if title != "":
		w.caption(title,&"PopupTitle")
	w.options.add_child(passage(text))
	w.button(w.footer(),"Close",w.dialog.hide)
	w.center_dialog()

# Text that scrolls when it is long.
func passage(text: String) -> TextEdit:
	var body := TextEdit.new()
	body.theme_type_variation = &"PopupMessage"
	body.editable = false
	body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.text = text
	# Leave room for a scroll bar, and for the line spacing that the font does not count.
	var area: Vector2 = w.options.get_theme_font("font","TextEdit").get_multiline_string_size(text,HORIZONTAL_ALIGNMENT_LEFT,w.text_width()-16,Tokens.FONT_UI)
	body.custom_minimum_size.y = clampf(area.y*1.3+8,28,minf(260,w.size.y-170))
	return body

func ask(text: String, yes: Callable, action := "Yes", title := "", extra: Control = null):
	w.prompt()
	if title != "":
		w.caption(title,&"PopupTitle")
	w.paragraph(text)
	if extra:
		w.options.add_child(extra)
	var actions: HBoxContainer = w.footer()
	w.button(actions,"Cancel",w.dialog.hide)
	w.button(actions,action,func():
		w.dialog.hide()
		yes.call()).theme_type_variation = &"PrimaryButton"
	w.center_dialog()

# --- Input that the controls should not get, or get only while they have the focus.

func take(event: InputEventKey) -> bool:
	if not visible:
		return false
	var command: bool = event.is_command_or_control_pressed()
	if event.pressed and command and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
		# Never commit what is out of sight. Bring it up instead.
		if not event.echo:
			if in_sight():
				commit()
			else:
				w.face(2)
		return true
	if message.has_focus():
		if event.pressed and command and event.keycode == KEY_K:
			return false
		if event.pressed and event.keycode == KEY_ESCAPE:
			release()
			return true
	elif event.pressed and event.keycode == KEY_ESCAPE:
		release()
		return false
	elif not list.has_focus() or event.keycode not in [KEY_UP,KEY_DOWN,KEY_PAGEUP,KEY_PAGEDOWN,KEY_HOME,KEY_END]:
		return false
	get_viewport().push_input(event,true)
	return true

# A press in panel coordinates. Before the list sees it, so pressing + does not take focus from the message.
# It acts at once, because a panel that is still moving can slide away before the release.
func press(event: InputEventMouseButton, p: Vector2) -> bool:
	if submit.get_global_rect().has_point(p):
		if not event.double_click:
			commit()
		return true
	var at: Vector2 = p-list.global_position
	if not Rect2(Vector2.ZERO,list.size).has_point(at):
		return false
	var item := list.get_item_at_position(at)
	if item == null:
		return false
	var value = item.get_metadata(0)
	if list.get_column_at_position(at) == SIGN:
		# The second press of a double-click can meet another file under the pointer.
		if not event.double_click:
			toggle(value)
		return true
	if list.get_column_at_position(at) == DISCARD and item.get_text(DISCARD) != "":
		if not event.double_click:
			discard(value[1])
		return true
	if value[1] == "":
		item.collapsed = not item.collapsed
		return true
	return false
