# Coordinate the fixed HUD, repository reads and pointer ownership in window pixels.
extends Control

var orbit := preload("res://orbit.gd").new()
var data := preload("res://sample.gd").new()
var snapshot := {"history":"", "status":""}
var panels := []
var restore := {}
var led := false # content picked at full width led to the Viewer
var back := []
const NONE := -2
const HERE := -3
var titled := NONE # what the second press of a double-click fills, -1 to leave fill or HERE for nothing
var gesture := {}
var dialog := PanelContainer.new()
var options := VBoxContainer.new()
var query := LineEdit.new()
var results := ItemList.new()

var top := HBoxContainer.new()
var views := HBoxContainer.new()
var tree_button: Button
var search_button: Button
var jump: Button
var source := preload("res://commit.gd").new(self)
var source_button: Button
var previous_hover := -1
var active_until := 0

func _ready():
	if snapshot.has("root"):
		data.attach(snapshot)
	theme = Theme.new()
	theme.default_font_size = 13
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var bg := TextureRect.new()
	bg.texture = preload("res://earth.png")
	bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	bg.mouse_filter = MOUSE_FILTER_IGNORE
	layer.add_child(bg)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CANVAS
	env.environment.background_canvas_max_layer = -1
	add_child(env)
	add_child(orbit)
	for i in 3:
		var panel = preload("res://panel.gd").new()
		panel.data = data
		panel.index = i
		panels.append(panel)
		orbit.mount(i,panel)
	bar(top)
	var logo := button(top,"GitPal" if data.live else "GitPal   /   Demo",menu)
	logo.add_theme_font_size_override("font_size",16)
	logo.add_theme_color_override("font_color",Color("ffffff"))
	tree_button = button(top,"main  ▾",switch_tree)
	tree_button.clip_text = true
	tree_button.custom_minimum_size.x = 150
	var shortcut = "Cmd K" if OS.get_name() == "macOS" else "Ctrl K"
	search_button = button(top,"Search commits or files     "+shortcut,search)
	search_button.size_flags_horizontal = SIZE_EXPAND_FILL
	search_button.clip_text = true
	search_button.flat = false
	var field := skin()
	field.bg_color = Color("041327")
	field.border_color = Color("335674")
	field.set_corner_radius_all(8)
	field.set_content_margin_all(4)
	search_button.add_theme_stylebox_override("normal",field)
	search_button.add_theme_color_override("font_color",Color("adc5da"))
	top.add_child(views)
	button(views,"−",zoom.bind(0.82))
	button(views,"",focus.bind(-1))
	for i in 3:
		button(views,"",focus.bind(i))
	button(views,"",fill)
	button(views,"+",zoom.bind(1.22))
	# Only the current view is not flat, so only it shows this.
	var current := skin()
	current.bg_color = Color("1b5c7d")
	current.set_corner_radius_all(6)
	current.set_content_margin_all(4)
	for view in views.get_children():
		view.add_theme_stylebox_override("normal",current)
	source_button = button(top,"",source.open)
	source_button.add_theme_stylebox_override("normal",current)
	source_button.disabled = true
	jump = button(top,"Jump to HEAD",head)
	button(top,"•••",menu)
	add_child(source)
	add_child(dialog)
	dialog.add_theme_stylebox_override("panel",skin())
	dialog.add_child(options)
	query.placeholder_text = "Search commits or files"
	query.text_changed.connect(find_matches)
	results.custom_minimum_size.y = 150
	results.item_clicked.connect(func(i,_at,_button): choose(i))
	options.add_child(query)
	options.add_child(results)
	dialog.hide()
	resized.connect(refit)
	get_window().focus_exited.connect(cancel)
	get_window().dpi_changed.connect(refit)
	if data.live:
		apply_repo({})
	refit()

func skin() -> StyleBoxFlat:
	var style := StyleBoxFlat.new()
	style.bg_color = Color("061b31fa")
	style.set_border_width_all(1)
	style.border_color = Color("58cbe1")
	style.set_corner_radius_all(14)
	style.set_content_margin_all(7)
	return style

func bar(row):
	var container := PanelContainer.new()
	container.add_theme_stylebox_override("panel",skin())
	add_child(container)
	container.add_child(row)

func button(parent, title, action) -> Button:
	var b := Button.new()
	b.text = title
	b.flat = true
	b.focus_mode = FOCUS_NONE
	b.add_theme_font_size_override("font_size",13)
	b.add_theme_color_override("font_color",Color("aff4ff"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _process(delta):
	if active_until and not orbit.moving and not orbit.settling and orbit.lean == orbit.lean_goal and Time.get_ticks_msec() >= active_until:
		OS.low_processor_usage_mode = true
		active_until = 0
	if worker.is_started() and not worker.is_alive():
		complete(worker.wait_to_finish())
	source.poll()
	if data.live and not snapshot.get("chooser",false):
		watch_repo(delta,has_display and get_window().mode == Window.MODE_MINIMIZED)
	var current: int = NONE if source.visible else orbit.target.panel+1
	if source_button.flat == source.visible:
		source_button.flat = not source.visible
	for i in 4:
		var control = views.get_child(i+1)
		if control.flat == (i == current):
			control.flat = i != current
	views.get_child(5).flat = not orbit.target.fill or source.visible
	if panels[2].returns != filled(2):
		panels[2].returns = filled(2)
		panels[2].redraw()

func refit():
	cancel()
	orbit.sharpen()
	# A narrow header keeps only the shortcut keys.
	var brief := size.x < 900
	for i in 5:
		views.get_child(i+1).text = ["0","1","2","3","F"][i] if brief else ["Overview","1  Files","2  Viewer","3  Changes","Fill  F"][i]
		views.get_child(i+1).tooltip_text = ["Overview","Files","Viewer","Changes","Fill"][i] if brief else ""
	views.add_theme_constant_override("separation",0 if brief else 4)
	source_button.text = "4" if brief else "4  Source Control"
	source_button.tooltip_text = "Source Control" if brief else ""
	source.fit(size)
	tree_button.custom_minimum_size.x = 90 if brief else 150
	top.get_parent().position = Vector2(16,10)
	top.get_parent().size = Vector2(size.x-32,44)
	if dialog.visible:
		center_dialog()

func center_dialog():
	dialog.size = Vector2(minf(510,size.x-32),0)
	dialog.position = (size-dialog.size)/2

func prompt():
	titled = NONE
	# Keys must not reach a control behind the dialog.
	get_viewport().gui_release_focus()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if not gesture.is_empty():
		cancel()
	for item in options.get_children():
		if item != query and item != results:
			options.remove_child(item)
			item.queue_free()
	query.hide()
	results.hide()
	dialog.show()

func menu():
	prompt()
	if data.mode != "Graph" and panels[1].editor.has_selection():
		button(options,"Copy selection",copy_selection)
	button(options,"Switch repository…",switch_tree)
	if data.live and not snapshot.get("chooser",false):
		button(options,"Refresh repository",read_repo.bind("inspect",snapshot.root))
		button(options,"Show working tree changes",working_tree)
	button(options,"Reduced motion   /   "+("On" if orbit.reduced else "Off"),toggle_motion)
	button(options,"View Git snapshot",show_snapshot)
	button(options,"Close",dialog.hide)
	center_dialog()

func copy_selection():
	panels[1].editor.copy()
	dialog.hide()

func toggle_motion():
	orbit.reduced = not orbit.reduced
	if orbit.reduced:
		orbit.lean = Vector2.ZERO
		orbit.lean_goal = Vector2.ZERO
		orbit.finish()
	dialog.hide()

func show_snapshot():
	prompt()
	var text := TextEdit.new()
	text.editable = false
	text.custom_minimum_size.y = minf(360,size.y-120)
	text.text = "Recent commits\n"+snapshot.history+"\n\nChanges\n"+snapshot.status
	options.add_child(text)
	button(options,"Close",dialog.hide)
	center_dialog()

func search():
	prompt()
	query.show()
	results.show()
	find_matches(query.text)
	center_dialog()
	query.grab_focus()

func find_matches(term):
	results.clear()
	for path in data.files():
		if term.to_lower() in path.to_lower():
			results.set_item_metadata(results.add_item(path),path)
	for id in range(data.first(),data.end_id()):
		var title = data.search_text(id)
		if term.to_lower() in title.to_lower():
			results.set_item_metadata(results.add_item(title),id)

func choose(index):
	var value = results.get_item_metadata(index)
	dialog.hide()
	if value is int:
		locate(value)
	else:
		open(value,"File")

func refresh():
	for panel in panels:
		panel.refresh()

func switch_tree():
	if data.live:
		chooser()
		return
	dialog.hide()
	data.switch_tree()
	tree_button.text = "preview  ▾" if data.tree else "main  ▾"
	reset_view()

func reset_view():
	jump.text = "Jump to HEAD"
	jump.disabled = data.live and data.head < 0
	back.clear()
	query.clear()
	results.clear()
	for panel in panels:
		panel.offset = 0
		panel.hover = -1
	panels[0].expanded = ["src"]
	panels[1].editor.text = ""
	data.lines = ""
	if data.live and data.head >= 0:
		reveal(data.head)
	refresh()
	focus(-1)

var recent := []

func apply_repo(info):
	snapshot.merge(info,true)
	data.attach(snapshot)
	get_window().title = "GitPal %s  |  %s  |  %s" % [snapshot.version,snapshot.label,snapshot.root]
	tree_button.text = "Open repository…" if snapshot.get("chooser",false) else snapshot.root.replace("\\","/").get_file()+"  ▾"
	tree_button.tooltip_text = snapshot.root
	reset_view()
	source_button.disabled = snapshot.get("chooser",false)
	if not source_button.disabled:
		source.update()
	if snapshot.get("chooser",false):
		chooser()
	else:
		recent.erase(snapshot.root)
		recent.push_front(snapshot.root)
		if not suspended:
			start_watch()

# The pipe carries invalidations only. Foreground reads supersede any in-flight
# background result, including a switch away and back to the same worktree.
var watcher := {}
var background := Thread.new()
var obsolete := false
var dirty := false
var cooldown := 0.0
const BACKUP_INTERVAL := 300.0
var backup := BACKUP_INTERVAL
var pipe_check := 0.0
var health_check := 30.0
var suspended := false
var has_display := DisplayServer.get_name() != "headless"
var retry_delay := 2.0
var followed := {} # the diff that the background read brings back for Source Control

func stop_watch():
	if not watcher.is_empty():
		watcher.stdio.close()
		watcher.stderr.close()
		watcher.clear()

func start_watch():
	stop_watch()
	watcher = OS.execute_with_pipe(snapshot.watcher,PackedStringArray(snapshot.watchDirs),false)
	backup = BACKUP_INTERVAL
	health_check = 30.0
	retry_delay = 2.0
	cooldown = 0.0

func watch_repo(delta,minimized):
	if minimized:
		if not suspended:
			stop_watch()
			obsolete = true
			suspended = true
		return
	if suspended:
		suspended = false
		start_watch()
		dirty = watcher.is_empty()
	cooldown -= delta
	backup -= delta
	pipe_check -= delta
	health_check -= delta
	if pipe_check <= 0:
		pipe_check = 0.25
		if not watcher.is_empty() and not watcher.stdio.get_buffer(256).is_empty():
			dirty = true
	if health_check <= 0:
		health_check = 30.0
		if watcher.is_empty() or not OS.is_process_running(watcher.pid):
			start_watch()
			dirty = true
	if backup <= 0:
		dirty = true
	if worker.is_started() or source.busy() or dialog.visible or not gesture.is_empty():
		return
	if background.is_started():
		if background.is_alive():
			return
		var result = background.wait_to_finish()
		if obsolete:
			dirty = true
		elif result.get("root") != snapshot.root:
			dirty = true
			cooldown = retry_delay
			retry_delay = minf(retry_delay*2,60.0)
		else:
			retry_delay = 2.0
			backup = BACKUP_INTERVAL
			merge_repo(result,followed)
	if dirty and cooldown <= 0:
		var path = data.file if data.mode == "File" else ""
		var request = {"action":"refresh","git":snapshot.git,"root":snapshot.root,"path":path}
		followed = source.wanted() if source.visible else {}
		if not followed.is_empty():
			request.patch = followed
		obsolete = false
		dirty = background.start(execute.bind(snapshot.node,snapshot.helper,request)) != OK
		cooldown = 2.0

func merge_repo(info, asked = {}):
	if info.has("patch"):
		source.follow(asked,info.patch)
		info.erase("patch")
	var lines = info.get("preview",data.lines) if data.mode == "File" else data.lines
	info.erase("preview")
	if lines == data.lines and info.keys().all(func(k): return info[k] == snapshot[k]):
		return
	var anchors := []
	for panel in panels:
		# Commit positions shift on refresh, so remember ids from the top row down.
		var row = floori(panel.offset/panel.ROW)
		var keys = panel.rows.slice(row) if panel.offset > 0 else []
		if panel.index == 1:
			keys = keys.map(data.oid)
		anchors.append([keys,panel.offset - row*panel.ROW])
	var editor = panels[1].editor
	var changed = lines != data.lines
	var scroll = Vector2(editor.scroll_horizontal,editor.scroll_vertical)
	var selection = []
	if changed and editor.has_selection():
		selection = [editor.get_selection_from_line(),editor.get_selection_from_column(),
			editor.get_selection_to_line(),editor.get_selection_to_column()]
	snapshot.merge(info,true)
	data.update_repo(snapshot)
	data.lines = lines
	get_window().title = "GitPal %s  |  %s  |  %s" % [snapshot.version,snapshot.label,snapshot.root]
	jump.disabled = data.head < 0
	refresh()
	for panel in panels:
		var anchor = anchors[panel.index]
		var listed = panel.rows.map(data.oid) if panel.index == 1 else panel.rows
		var places := {}
		if not anchor[0].is_empty():
			for row in listed.size():
				places[listed[row]] = row
		for key in anchor[0]:
			if places.has(key):
				panel.scroll(places[key]*panel.ROW + anchor[1] - panel.offset)
				break
	if changed:
		if not selection.is_empty() and selection[2] < editor.get_line_count():
			editor.select.callv(selection)
		editor.scroll_vertical = scroll.y
		editor.scroll_horizontal = scroll.x
	source.update()

func chooser(found = null):
	prompt()
	button(options,"Open repository…",pick.bind(false))
	button(options,"Find local repositories…",pick.bind(true))
	var paths = recent if found == null else found.roots
	var heading := Label.new()
	heading.text = "Recent repositories" if found == null else "Found %d repositories" % paths.size()
	if found != null and found.partial:
		heading.text += "  ·  Partial scan"
	if paths.is_empty() and found == null:
		heading.text = "Choose a repository or scan its parent folder."
	options.add_child(heading)
	if not paths.is_empty():
		var list := ItemList.new()
		list.custom_minimum_size.y = minf(180,size.y-205)
		list.allow_reselect = true
		for path in paths:
			list.add_item(path)
		list.item_selected.connect(func(i): read_repo("inspect",paths[i]))
		options.add_child(list)
	button(options,"Close",dialog.hide)
	center_dialog()

func pick(scan):
	dialog.hide()
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_DIR
	picker.use_native_dialog = true
	picker.title = "Choose folder to scan" if scan else "Open repository"
	add_child(picker)
	picker.current_dir = snapshot.root.replace("\\","/")
	picker.dir_selected.connect(func(path):
		picker.queue_free()
		read_repo("scan" if scan else "inspect",path))
	picker.canceled.connect(func():
		picker.queue_free()
		chooser())
	picker.popup_centered_ratio(0.75)

# A single modal request keeps the active repository stable until the result arrives.
var worker := Thread.new()
var pending := {}

static func execute(node,helper,request):
	var output := []
	var args := [helper,Marshalls.utf8_to_base64(JSON.stringify(request))]
	var carrier := ""
	if request.action in ["stage","unstage","commit"]:
		# A long list of paths does not fit on a command line.
		var file := FileAccess.create_temp(FileAccess.WRITE,"gitpal",".json",true)
		if file == null:
			return {"error":"Could not write to the temporary folder. Nothing was changed."}
		carrier = file.get_path_absolute()
		file.store_string(JSON.stringify(request))
		file.close()
		args = [helper,"--file",carrier]
	var code := OS.execute(node,args,output)
	if carrier != "":
		DirAccess.remove_absolute(carrier)
	if code == 0 and not output.is_empty():
		var result = JSON.parse_string(Marshalls.base64_to_utf8(output[0].strip_edges()))
		if result is Dictionary:
			return result
	if carrier != "" and code not in [-1,127]: # neither means that Node could not start
		# It started and died, perhaps after Git finished.
		return {"error":"Check the repository before you retry. GitPal lost contact with Git, so the change may have been made."}
	return {"error":"Could not start the GitPal reader. Close and relaunch GitPal."}

func read_repo(action,root_path,revision = -1,path = ""):
	if worker.is_started():
		return
	# A write answers for the repository that is open, so changing it has to wait.
	if action in ["inspect","scan"] and source.busy():
		source.waiting = read_repo.bind(action,root_path)
		dialog.hide()
		return
	obsolete = true
	prompt()
	button(options,"Reading…",func(): pass)
	center_dialog()
	pending = {"action":action,"git":snapshot.git,"root":root_path,"path":path,"id":revision}
	if revision >= 0:
		pending.oid = data.pinned_oid if action == "diff" else data.commits[revision].oid
	if worker.start(execute.bind(snapshot.node,snapshot.helper,pending.duplicate())) != OK:
		complete({"error":"Could not start reader"})

func _exit_tree():
	stop_watch()
	source.finish()
	if background.is_started():
		background.wait_to_finish()
	if worker.is_started():
		worker.wait_to_finish()

func complete(result):
	dialog.hide()
	if result.has("error") and pending.action not in ["file","diff"]:
		prompt()
		var message := Label.new()
		message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		message.text = result.error
		options.add_child(message)
		button(options,"Open another repository…",chooser)
		button(options,"Close",dialog.hide)
		center_dialog()
		return
	match pending.action:
		"scan":
			chooser(result)
		"inspect":
			result.chooser = false
			apply_repo(result)
		"changes":
			back.clear()
			data.select(pending.id)
			data.set_changes(result.changes)
			panels[2].offset = 0
			refresh()
			if pending.show:
				arrive(2)
		"file","diff":
			data.lines = result.get("text",result.get("error",""))
			refresh()
			if pending.has("back_entry"):
				restore_scroll(pending.back_entry)

func restore_scroll(entry):
	panels[1].editor.scroll_vertical = entry[2]
	panels[1].editor.scroll_horizontal = entry[3]

func working_tree():
	source.hide()
	dialog.hide()
	data.select(-1)
	data.set_changes(snapshot.working)
	back.clear()
	panels[2].offset = 0
	refresh()

# At full width Changes is out of view, so picking a commit there moves on to it.
func select_revision(id, show := false):
	if data.live and id >= 0:
		read_repo("changes",snapshot.root,id)
		pending.show = show
		return
	if data.live:
		working_tree()
	else:
		data.select(id)
		refresh()
	if show:
		arrive(2)

func arrival():
	dialog.hide()
	data.head -= 1
	data.relayout()
	jump.text = "New • HEAD"
	panels[1].offset += panels[1].ROW
	panels[1].refresh()

func remove_file():
	dialog.hide()
	data.remove_local()
	refresh()

func head():
	if data.live and data.head < 0:
		return
	jump.text = "Jump to HEAD"
	locate(data.head)

func locate(id):
	select_revision(id)
	reveal(id)
	refresh()
	face_viewer()
	face(1)

# Stay at the top while the row fits there, so the working tree remains in view.
func reveal(id):
	var panel = panels[1]
	var row = id-data.first()
	# Focus is shorter than the overview, and the row has to fit in both.
	var fits = floori((orbit.extent(1,orbit.view(1)).y-panel.TOP-12)/panel.ROW)
	panel.offset = 0 if row < fits else (row-2)*panel.ROW

func open(path, mode):
	source.hide()
	var editor = panels[1].editor
	if data.mode != mode or path != data.file:
		back.append([data.mode,data.file,editor.scroll_vertical,editor.scroll_horizontal,-1])
		# Changing the diff keeps Back one action away from the graph.
		if mode == "Diff" and data.mode == "Diff":
			back.pop_back()
		load_content(path,mode)
	# At full width Back returns to the list that this was picked from.
	if not back.is_empty() and not filled(1):
		back[-1][4] = orbit.target.panel if orbit.target.fill else -1
	face_viewer()

func load_content(path, mode):
	var ticket = data.request(path,mode)
	if data.live:
		read_repo(mode.to_lower(),snapshot.root,data.revision if mode == "Diff" else -1,path)
	else:
		data.receive(ticket,data.sample())
	refresh()

func previous():
	if filled(2):
		back.clear()
		data.select(data.revision)
		refresh()
		arrive(1)
		return
	if back.is_empty():
		return
	var entry = back.pop_back()
	if entry[0] == "Graph":
		data.select(data.revision)
		refresh()
	else:
		load_content(entry[1],entry[0])
		if data.live:
			pending.back_entry = entry
		else:
			restore_scroll(entry)
	if orbit.target.fill and entry[4] >= 0:
		arrive(entry[4])
	else:
		face_viewer()

# Content needs the wide middle position to be readable.
func face_viewer():
	titled = HERE
	cancel_pointer()
	if orbit.target.fill:
		led = true
	elif orbit.place[1] != 1:
		orbit.bring(1)
		orbit.go(orbit.target)
	if orbit.target.panel != 1:
		face(1)

func filled(i) -> bool:
	return orbit.target.fill and orbit.target.panel == i

# A click led here, so the second press of a double-click is not meant for this panel.
func arrive(i):
	titled = HERE
	led = false
	face(i)

# Full width is a mode: moving on to another panel's content keeps it.
func face(i):
	source.hide()
	cancel_pointer()
	orbit.go(orbit.view(i,1,Vector2(0.5,0.5),orbit.target.fill))

# Full width needs no change of order. Only leaving it on content does.
func leave():
	cancel_pointer()
	if led and filled(1):
		orbit.bring(1)
	led = false

func focus(i):
	source.hide()
	leave()
	orbit.go(orbit.view(i))

func fill():
	source.hide()
	if orbit.target.fill:
		shrink()
	else:
		expand(1 if orbit.target.panel < 0 else orbit.target.panel)

# Give a panel the whole window below the header. Turning the view shows its neighbors.
func expand(i):
	cancel_pointer()
	if not orbit.target.fill:
		restore = orbit.target
		led = false
	orbit.go(orbit.view(i,1,Vector2(0.5,0.5),true))

func shrink():
	leave()
	var i: int = orbit.target.panel
	orbit.go(restore if restore.panel in [-1,i] else orbit.view(i))

func zoom(factor: float, point := Vector2(-1,-1)):
	source.hide()
	var state = orbit.target
	var i: int = state.panel
	var hit := orbit.hit(point) if point.x >= 0 else -1
	var anchor: Vector2 = state.anchor
	var amount: float = state.zoom
	if factor > 1 and hit >= 0:
		if hit != i:
			i = hit
			amount = 1.0
		anchor = orbit.pixel(i,point)/orbit.shown(i)
	elif factor > 1 and i < 0:
		i = 1
		amount = 1
	amount = clampf(amount*factor,0.72,2.4)
	var next = orbit.view(i,amount,anchor,state.fill)
	if hit < 0 or i == state.panel:
		next.turn = state.turn
	orbit.go(next)

func escape():
	if dialog.visible:
		dialog.hide()
	elif not gesture.is_empty() or orbit.moving:
		cancel()
	elif orbit.stable.fill:
		fill()
	elif orbit.stable != orbit.view(-1):
		focus(-1)

func cancel_pointer():
	if gesture.get("kind") == "editor":
		var release := InputEventMouseButton.new()
		release.button_index = MOUSE_BUTTON_LEFT
		forward(release,gesture.last)
	elif gesture.get("kind") == "swap":
		orbit.drop(gesture.order)
	gesture.clear()
	orbit.held = false

func cancel():
	cancel_pointer()
	orbit.cancel()

func forward(event, local):
	var copy = event.duplicate()
	copy.position = local
	copy.global_position = local
	panels[1].get_viewport().push_input(copy,true)

func activate(i,p,double):
	var panel = panels[i]
	var leaving: bool = (filled(2) if i == 2 else i == 1 and data.mode != "Graph") and p.y >= 52 and p.y < panel.TOP and p.x < 100
	if double and p.y < panel.TOP and not leaving:
		if filled(i):
			shrink()
		else:
			expand(i)
	elif p.y < 52 and p.x >= panel.size.x-58:
		focus(i)
	elif leaving:
		previous()
	elif p.y < 52:
		titled = -1 if filled(i) else i
		if filled(i):
			return
		if orbit.target.fill:
			face(i)
			return
		var before: Array = orbit.place
		orbit.bring(i)
		orbit.go(orbit.target if orbit.target.panel < 0 or orbit.place == before else orbit.view(i))
	else:
		var r = panel.row_at(p)
		if r < 0:
			return
		var value = panel.rows[r]
		match i:
			0:
				if not panel.folders.has(value):
					open(value,"File")
				else:
					if panel.expanded.has(value):
						panel.expanded.erase(value)
					else:
						panel.expanded.append(value)
					panel.refresh()
			1:
				select_revision(value,orbit.target.fill)
			2: open(value,"File" if data.live and data.revision < 0 else "Diff")

func key(event):
	if event.keycode == KEY_ESCAPE:
		escape()
	elif event.is_command_or_control_pressed() and event.keycode == KEY_K:
		search()
	elif event.alt_pressed and event.keycode == KEY_LEFT:
		previous()
	elif event.is_command_or_control_pressed() and event.keycode == KEY_C and data.mode != "Graph":
		panels[1].editor.copy()
	elif not event.alt_pressed and not event.is_command_or_control_pressed():
		match event.keycode:
			KEY_0, KEY_1, KEY_2, KEY_3: focus(event.keycode-KEY_1)
			KEY_LEFT, KEY_RIGHT:
				var i: int = orbit.target.panel
				focus(orbit.at_place(clampi((1 if i < 0 else orbit.place[i])+(1 if event.keycode == KEY_RIGHT else -1),0,2)))
			KEY_4: source.open()
			KEY_F: fill()

func _input(event):
	# Keep the engine's idle sleep out of pointer handling and animated turns.
	OS.low_processor_usage_mode = false
	active_until = Time.get_ticks_msec() + 250
	if worker.is_started() or source.blocked:
		get_viewport().set_input_as_handled()
		return
	if dialog.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			escape()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and not dialog.get_rect().has_point(event.position):
			dialog.hide()
			get_viewport().set_input_as_handled()
		return
	if source.visible:
		if source.take(event):
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if event.pressed and not event.echo:
			key(event)
		return
	if event is InputEventMagnifyGesture:
		if gesture.is_empty():
			zoom(event.factor,event.position)
		return
	if not (event is InputEventMouse or event is InputEventPanGesture):
		return
	var pos: Vector2 = event.position
	if not gesture.is_empty():
		drag(event)
		get_viewport().set_input_as_handled()
		return
	if top.get_parent().get_rect().has_point(pos):
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		return
	var i := orbit.hit(pos)
	var p := orbit.pixel(i,pos) if i >= 0 else Vector2.ZERO
	var editing: bool = i == 1 and data.mode != "Graph" and p.y >= panels[1].TOP
	if event is InputEventMouseMotion:
		orbit.point(pos)
		if previous_hover >= 0 and previous_hover != i:
			panels[previous_hover].hover = -1
			panels[previous_hover].redraw()
		previous_hover = i
		if i >= 0:
			panels[i].hover = panels[i].row_at(p)
			panels[i].redraw()
		# Show what a drag would do: turn the view or pick up a panel.
		Input.set_default_cursor_shape(Input.CURSOR_MOVE if i < 0 else Input.CURSOR_DRAG if p.y < panels[i].TOP else Input.CURSOR_ARROW)
		if editing:
			forward(event,p)
		return
	if event is InputEventPanGesture:
		if i == 1 and data.mode != "Graph":
			p.y = maxf(p.y,panels[1].TOP+10)
			var copy = event.duplicate()
			copy.position = p
			panels[1].get_viewport().push_input(copy,true)
		elif i >= 0:
			panels[i].scroll(event.delta.y*30)
		return
	if not event.pressed:
		return
	var button_id = event.button_index
	if button_id in [MOUSE_BUTTON_WHEEL_UP,MOUSE_BUTTON_WHEEL_DOWN]:
		var direction := -1 if button_id == MOUSE_BUTTON_WHEEL_UP else 1
		if i < 0 or event.alt_pressed:
			zoom(pow(1.15,-direction*event.factor),pos)
		elif i == 1 and data.mode != "Graph":
			p.y = maxf(p.y,panels[1].TOP+10)
			forward(event,p)
		else:
			var step = direction*76*event.factor
			if orbit.reduced:
				panels[i].scroll(step)
			else:
				panels[i].glide(step)
		return
	if button_id not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
		return
	# The first click may have moved the panel away. The second is still meant for it.
	var facing := titled
	titled = NONE
	if event.double_click and button_id == MOUSE_BUTTON_LEFT and facing != NONE:
		if facing == -1:
			shrink()
		elif facing != HERE:
			expand(facing)
		return
	var kind := "turn"
	if button_id == MOUSE_BUTTON_LEFT and i >= 0:
		if editing:
			kind = "editor"
			forward(event,p)
		elif p.x > panels[i].size.x-15 and p.y >= panels[i].TOP and panels[i].limit() > 0:
			kind = "scroll"
		else:
			kind = "click"
	gesture = {"kind":kind,"origin":pos,"panel":i,"local":p,"last":p,"button":button_id,
		"turn":orbit.target.turn,"double":event.double_click,"moved":false,"interrupted":kind != "turn" and orbit.travelling()}
	if gesture.interrupted:
		orbit.moving = false

func drag(event):
	var g := gesture
	var i: int = g.panel
	var delta: Vector2 = event.position-g.origin
	if event is InputEventMouseMotion:
		if not event.button_mask & (1 << (g.button-1)):
			cancel()
			return
		if delta.length() > 5:
			g.moved = true
			if g.kind == "click":
				# A header picks up its panel, unless it fills the window. The list turns the view.
				g.kind = "swap" if g.local.y < panels[i].TOP and not orbit.target.fill else "turn"
				g.order = orbit.place
				if g.kind == "turn":
					Input.set_default_cursor_shape(Input.CURSOR_MOVE)
		if g.kind == "turn" and g.moved:
			var turned = orbit.target.duplicate()
			turned.turn = (g.turn-delta*0.004).clamp(-orbit.TURN,orbit.TURN)
			orbit.held = true
			orbit.steer(turned)
		elif g.kind == "swap":
			orbit.lift(i,g.origin,event.position,g.order)
		elif g.kind == "scroll":
			var panel = panels[i]
			var height = panel.size.y-panel.TOP-12
			var thumb = maxf(32,height*height/(panel.rows.size()*panel.ROW))
			panel.scroll((orbit.pixel(i,event.position).y-panel.TOP-thumb/2)/(height-thumb)*panel.limit()-panel.offset)
		elif g.kind == "editor":
			g.last = orbit.pixel(i,event.position)
			forward(event,g.last)
	elif event is InputEventMouseButton and event.button_index == g.button and not event.pressed:
		gesture = {}
		if g.interrupted and not event.canceled and g.kind in ["click","editor","scroll"]:
			# Hold projection during capture. A row action can supersede this focus.
			face(i)
		if event.canceled:
			gesture = g
			cancel()
		elif g.kind == "editor":
			forward(event,orbit.pixel(i,event.position))
		elif g.kind == "turn":
			orbit.held = false
			if g.moved:
				orbit.go(orbit.target)
			elif g.double and i < 0:
				focus(-1)
			else:
				orbit.go(orbit.target)
				if g.button == MOUSE_BUTTON_RIGHT:
					menu()
		elif g.kind == "swap":
			orbit.settle()
			orbit.go(orbit.target)
		elif g.kind == "click" and not g.moved:
			activate(i,g.local,g.double)
