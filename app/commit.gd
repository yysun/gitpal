# Source Control: review, stage and commit working tree changes the way VS Code does.
# Ordinary controls in window space, so typing, selection and input methods need no help.
# Writes run one at a time on their own thread. Each answer brings a fresh snapshot, and
# only then does the next press act, so nothing is decided on an outdated list.
extends PanelContainer

const INK = Color("eefaff")
const MUTED = Color("a6bfd5")
const CYAN = Color("61edff")
const GREEN = Color("69edb4")
const GOLD = Color("ffd26d")
const RED = Color("ff938e")
const CODE = preload("res://code.tres")
const TITLES = {"conflicts":"Merge Changes", "staged":"Staged Changes", "unstaged":"Changes"}
const SIGN = 2 # the column with + or −

var w # the workspace
var message := TextEdit.new()
var submit := Button.new()
var target := Label.new()
var list := Tree.new()
var caption := Label.new()
var patch := TextEdit.new()
var side := VBoxContainer.new()

var root_path := ""
var drafts := {} # unsent messages by repository
var given := {} # the last message Git prepared, by repository
var found := {"conflicts":[], "staged":[], "unstaged":[]}
var letters := {"conflicts":{}, "staged":{}, "unstaged":{}} # status by group and path
var folded := {}
var selected := [] # [group, path]
var filling := false

func _init(workspace):
	w = workspace
	hide()

func _ready():
	var style: StyleBoxFlat = w.skin()
	style.set_content_margin_all(12)
	add_theme_stylebox_override("panel",style)
	var halves := HBoxContainer.new()
	halves.add_theme_constant_override("separation",12)
	add_child(halves)
	halves.add_child(side)
	side.add_theme_constant_override("separation",8)
	var title := Label.new()
	title.text = "Source Control"
	title.add_theme_font_size_override("font_size",18)
	side.add_child(title)
	message.custom_minimum_size.y = 76
	message.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	paint(message)
	side.add_child(message)
	var row := HBoxContainer.new()
	side.add_child(row)
	submit.text = "✓  Commit"
	submit.focus_mode = FOCUS_NONE
	submit.pressed.connect(commit)
	var fills := {"normal":"1b5c7d", "hover":"24759e", "pressed":"164665"}
	for state in fills:
		var face := field()
		face.bg_color = Color(fills[state])
		face.set_content_margin(SIDE_LEFT,14)
		face.set_content_margin(SIDE_RIGHT,14)
		submit.add_theme_stylebox_override(state,face)
	row.add_child(submit)
	target.size_flags_horizontal = SIZE_EXPAND_FILL
	target.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	target.add_theme_color_override("font_color",MUTED)
	row.add_child(target)
	list.size_flags_vertical = SIZE_EXPAND_FILL
	list.columns = 4
	list.hide_root = true
	list.select_mode = Tree.SELECT_ROW
	for i in 4:
		list.set_column_expand(i,i < 2)
		list.set_column_clip_content(i,i < 2)
	list.set_column_expand_ratio(0,3)
	list.set_column_expand_ratio(1,2)
	list.set_column_custom_minimum_width(2,28)
	list.set_column_custom_minimum_width(3,26)
	list.add_theme_stylebox_override("panel",field())
	list.add_theme_stylebox_override("focus",StyleBoxEmpty.new())
	list.item_selected.connect(pick)
	list.item_collapsed.connect(func(item): if not filling: folded[item.get_metadata(0)[0]] = item.collapsed)
	side.add_child(list)
	var reading_side := VBoxContainer.new()
	reading_side.size_flags_horizontal = SIZE_EXPAND_FILL
	halves.add_child(reading_side)
	caption.add_theme_color_override("font_color",CYAN)
	caption.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	reading_side.add_child(caption)
	patch.size_flags_vertical = SIZE_EXPAND_FILL
	patch.editable = false
	patch.add_theme_font_override("font",CODE)
	patch.add_theme_constant_override("line_spacing",3)
	paint(patch)
	reading_side.add_child(patch)

func field() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("061629")
	style.set_border_width_all(1)
	style.border_color = Color("335674")
	style.set_corner_radius_all(6)
	style.set_content_margin_all(6)
	return style

func paint(editor: TextEdit):
	for part in ["normal","read_only"]:
		editor.add_theme_stylebox_override(part,field())
	editor.add_theme_color_override("font_color",INK)
	editor.add_theme_color_override("font_readonly_color",INK)

func fit(window: Vector2):
	position = Vector2(16,62)
	size = window-Vector2(32,72)
	side.custom_minimum_size.x = clampf(size.x*0.34,210,460)
	# A narrow list needs its width for names. The tooltip has the folder.
	list.set_column_expand(1,side.custom_minimum_size.x > 300)

func open():
	if not w.data.live or w.data.chooser:
		return
	# A pan or turn that is still going on ends where it is.
	var held: bool = w.orbit.held
	w.cancel_pointer()
	if held:
		w.orbit.go(w.orbit.target)
	show()
	update()
	read()

# --- What is listed

# Sort status codes (index, then worktree) into groups. Partly staged files are in two.
func sort():
	letters = {"conflicts":{}, "staged":{}, "unstaged":{}}
	for pair in w.snapshot.working:
		var code: String = pair[1]
		# Git lists a nested repository as a folder and would stage it as a bare link.
		if pair[0].ends_with("/"):
			continue
		if "U" in code or code in ["AA","DD"]:
			letters.conflicts[pair[0]] = "!"
			continue
		# A file staged as deleted and then created again has two entries, D. and ??.
		if code[0] not in ".?":
			letters.staged[pair[0]] = code[0]
		if code[1] != ".":
			letters.unstaged[pair[0]] = "U" if code == "??" else code[1]
	# Git lists untracked files last. VS Code sorts all of them by path.
	found = {}
	for group in letters:
		found[group] = letters[group].keys()
		found[group].sort()

# Follow the snapshot. Nothing here may disturb what is being typed.
func update():
	if w.snapshot.root != root_path:
		drafts[root_path] = message.text
		root_path = w.snapshot.root
		message.text = drafts.get(root_path,"")
		folded.clear()
		selected = []
		show_patch("")
	var prepared: String = w.snapshot.get("message","")
	var before: String = given.get(root_path,"")
	if prepared != before:
		given[root_path] = prepared
		if message.text.strip_edges().is_empty() or message.text == before:
			message.text = prepared
	var old := letters
	sort()
	if old != letters or list.get_root() == null:
		fill()
	var branch := branch_name()
	target.text = "to "+branch
	target.tooltip_text = branch
	var enter := "⌘Enter" if OS.get_name() == "macOS" else "Ctrl+Enter"
	message.placeholder_text = 'Message (%s to commit on "%s")' % [enter,branch]
	describe()
	# Staging a new file turns its text into a diff.
	if visible and wanted() != asked:
		read()

func branch_name() -> String:
	return w.snapshot.label.left(w.snapshot.label.rfind(" · ")) if " · " in w.snapshot.label else w.snapshot.label

func fill():
	filling = true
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
		heading.set_custom_color(0,GOLD if group == "conflicts" else CYAN)
		for i in 4:
			heading.set_selectable(i,false)
		sign_cell(heading,group,"All ")
		for path in found[group]:
			var item := list.create_item(heading)
			var code: String = letters[group][path]
			item.set_metadata(0,[group,path])
			item.set_text(0,path.get_file())
			item.set_tooltip_text(0,path)
			item.set_custom_color(0,INK)
			item.set_text(1,path.get_base_dir())
			item.set_tooltip_text(1,path)
			item.set_custom_color(1,MUTED)
			item.set_custom_font_size(1,12)
			sign_cell(item,group,"")
			item.set_text(3,code)
			item.set_custom_color(3,GREEN if code in ["A","U"] else RED if code in ["D","!"] else GOLD)
			if selected == [group,path]:
				item.select(0)
		heading.collapsed = folded.get(group,false)
	filling = false
	if place > 0:
		await get_tree().process_frame
		bar.value = place

func sign_cell(item: TreeItem, group: String, all: String):
	item.set_text(SIGN,"−" if group == "staged" else "+")
	item.set_text_alignment(SIGN,HORIZONTAL_ALIGNMENT_CENTER)
	item.set_custom_color(SIGN,CYAN)
	item.set_custom_font_size(SIGN,17)
	item.set_tooltip_text(SIGN,("Unstage " if group == "staged" else "Stage ")+all+"Changes")

# --- The diff of the selected row

var reader := Thread.new()
var asked := {}
var overtaken := false # newer text arrived while the reader was still at work

func pick():
	if filling:
		return
	var value = list.get_selected().get_metadata(0)
	if value == selected:
		return
	selected = value
	show_patch("Loading…")
	describe()
	read()

func describe():
	if selected.is_empty():
		caption.text = "Select a file to see its changes"
		return
	var kind: String = {"staged":"Staged diff","unstaged":"Unstaged diff","file":"New file"}[wanted().side]
	caption.text = kind+"    /    "+selected[1]

# What a refresh has to read again. An untracked file has nothing to compare with.
func wanted() -> Dictionary:
	if selected.is_empty():
		return {}
	var half: String = "staged" if selected[0] == "staged" else "file" if letters.unstaged.get(selected[1]) == "U" else "unstaged"
	return {"path":selected[1], "side":half, "root":w.snapshot.root}

func read():
	if selected.is_empty() or reader.is_started():
		return
	asked = wanted()
	overtaken = false
	var request := asked.merged({"action":"file" if asked.side == "file" else "diff", "git":w.snapshot.git})
	reader.start(w.execute.bind(w.snapshot.node,w.snapshot.helper,request))

func follow(request: Dictionary, text: String):
	if request == wanted():
		# A read still running belongs to what was asked before.
		if reader.is_started():
			overtaken = true
		else:
			asked = request
		show_patch(text)

func show_patch(text: String):
	text = w.data.clean(text)
	if patch.text == text:
		return
	var place := Vector2(patch.scroll_horizontal,patch.scroll_vertical)
	patch.text = text
	var plain: bool = selected.is_empty() or wanted().side == "file"
	if plain:
		patch.syntax_highlighter = null
	else:
		if patch.syntax_highlighter == null:
			patch.syntax_highlighter = w.panels[1].colors.duplicate()
		for i in patch.get_line_count():
			var prefix := patch.get_line(i).left(1)
			var tint := {"+":"123838", "-":"392331", "@":"0c304c"}
			if tint.has(prefix):
				patch.set_line_background_color(i,Color(tint[prefix]))
	patch.scroll_horizontal = place.x
	patch.scroll_vertical = place.y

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
		if asked == wanted() and not overtaken:
			show_patch(result.get("text",result.get("error","")))
		else:
			read()
	# The Viewer may be reading behind its own dialog. Let it finish first.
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

func hold(text := "Committing… Hooks can take a while."):
	blocked = true
	w.prompt()
	w.button(w.options,text,func(): pass)
	w.center_dialog()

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
	running.patch = wanted()
	var request := running.merged({"root":w.snapshot.root, "git":w.snapshot.git})
	if running.patch.is_empty():
		request.erase("patch")
	if writer.start(w.execute.bind(w.snapshot.node,w.snapshot.helper,request)) != OK:
		var action: String = running.action
		running = {}
		halt()
		explain("Could not start Git. Nothing was changed.","Git could not "+action)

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
			next())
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
	var fresh = result.get("fresh",{})
	if fresh.get("root") == w.snapshot.root:
		w.merge_repo(fresh,step.patch)
	else:
		behind = true
		w.dirty = true
		w.cooldown = 0.0
	if result.has("question"):
		halt()
		ask(result.question,func():
			queue.append({"action":step.action, "paths":step.paths, "anyway":true})
			next())
		return
	if result.has("error"):
		halt()
		# The commit may exist all the same. Then the text says what is known.
		explain(result.error,"" if result.error.begins_with("Check the repository") else "Git could not "+step.action)
		return
	if step.action == "commit":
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
		var heading := Label.new()
		heading.text = title
		w.options.add_child(heading)
	var body := TextEdit.new()
	body.editable = false
	body.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	body.text = text
	body.custom_minimum_size.y = clampf(30+20*(1+text.count("\n")+text.length()/60),60,minf(260,w.size.y-160))
	w.options.add_child(body)
	w.button(w.options,"Close",w.dialog.hide)
	w.center_dialog()

func ask(text: String, yes: Callable):
	w.prompt()
	var body := Label.new()
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Without a width, wrapped text first asks for one word per line and stretches the dialog.
	body.custom_minimum_size.x = minf(510,w.size.x-32)-14
	body.text = text
	w.options.add_child(body)
	w.button(w.options,"Yes",func():
		w.dialog.hide()
		yes.call())
	w.button(w.options,"Cancel",w.dialog.hide)
	w.center_dialog()

# --- Input that the controls should not get. Everything else reaches them as usual.

func take(event) -> bool:
	if event is InputEventKey and event.pressed:
		var command: bool = event.is_command_or_control_pressed()
		if command and event.keycode in [KEY_ENTER,KEY_KP_ENTER]:
			if not event.echo:
				commit()
			return true
		if command and event.keycode == KEY_K:
			w.search()
			return true
		if event.keycode == KEY_ESCAPE:
			if message.has_focus():
				message.release_focus()
			else:
				hide()
			return true
		if not command and not event.alt_pressed and not message.has_focus() and event.keycode >= KEY_0 and event.keycode <= KEY_5:
			if event.keycode != KEY_5:
				hide()
				w.key(event)
			return true
	elif event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		# Before the list sees it, so pressing + does not take focus from the message.
		var at: Vector2 = event.position-list.global_position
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
		if value[1] == "":
			item.collapsed = not item.collapsed
			return true
	return false
