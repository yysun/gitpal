# Coordinate the fixed HUD, sample content and pointer ownership in window pixels.
extends Control

var orbit := preload("res://orbit.gd").new()
var data := preload("res://sample.gd").new()
var snapshot := {"history":"", "status":""}
var panels := []
var restore := {}
var back := []
var gesture := {}
var dialog := PanelContainer.new()
var options := VBoxContainer.new()
var query := LineEdit.new()
var results := ItemList.new()

var top := HBoxContainer.new()
var bottom := HBoxContainer.new()
var tree_button: Button
var search_button: Button
var jump: Button
var previous_hover := -1

func _ready():
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	var bg := TextureRect.new()
	bg.texture = preload("res://alpine.png")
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
	var logo := button(top,"GitPal   /   Demo",menu)
	logo.add_theme_font_size_override("font_size",18)
	logo.add_theme_color_override("font_color",Color("ffffff"))
	tree_button = button(top,"main  ▾",switch_tree)
	search_button = button(top,"Search commits or files     Ctrl K",search)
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
	jump = button(top,"Jump to HEAD",head)
	button(top,"•••",menu)
	bar(bottom)
	button(bottom,"−",zoom.bind(0.82))
	button(bottom,"Overview",focus.bind(-1))
	for i in 3:
		button(bottom,["1  Files","2  Viewer","3  Changes"][i],focus.bind(i))
	button(bottom,"Fill  F",fill)
	button(bottom,"+",zoom.bind(1.22))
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
	b.add_theme_font_size_override("font_size",15)
	b.add_theme_color_override("font_color",Color("aff4ff"))
	b.pressed.connect(action)
	parent.add_child(b)
	return b

func _process(_delta):
	var current: int = orbit.target.panel+1
	for i in 4:
		var control = bottom.get_child(i+1)
		if control.flat == (i == current):
			control.flat = i != current

func refit():
	cancel()
	top.get_parent().position = Vector2(16,10)
	top.get_parent().size = Vector2(size.x-32,44)
	bottom.get_parent().reset_size()
	bottom.get_parent().position = Vector2((size.x-bottom.get_parent().size.x)/2,size.y-56)
	if dialog.visible:
		center_dialog()

func center_dialog():
	dialog.size = Vector2(minf(510,size.x-32),0)
	dialog.position = (size-dialog.size)/2

func prompt():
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
	button(options,"Switch sample worktree   /   "+tree_button.text,switch_tree)
	button(options,"Simulate new commit",arrival)
	if data.mode == "File":
		button(options,"Simulate missing file",remove_file)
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
	for id in range(data.head,96):
		var title = data.hash_for(id)+"   "+data.subject(id)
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
	dialog.hide()
	data.switch_tree()
	tree_button.text = "preview  ▾" if data.tree else "main  ▾"
	jump.text = "Jump to HEAD"
	back.clear()
	query.clear()
	for panel in panels:
		panel.offset = 0
	panels[1].editor.deselect()
	refresh()
	focus(-1)

func arrival():
	dialog.hide()
	data.head -= 1
	jump.text = "New • HEAD"
	panels[1].offset += panels[1].ROW
	panels[1].refresh()

func remove_file():
	dialog.hide()
	data.remove_local()
	refresh()

func head():
	jump.text = "Jump to HEAD"
	locate(data.head)

func locate(id):
	back.clear()
	data.select(id)
	panels[1].offset = (id-data.head)*panels[1].ROW
	refresh()
	focus(1)

func open(path, mode):
	var editor = panels[1].editor
	if data.mode != mode or path != data.file:
		back.append([data.mode,data.file,editor.scroll_vertical,editor.scroll_horizontal])
		# Changing the diff keeps Back one action away from the graph.
		if mode == "Diff" and data.mode == "Diff":
			back.pop_back()
		load_content(path,mode)
	if orbit.target.panel != 1:
		focus(1)

func load_content(path, mode):
	var ticket = data.request(path,mode)
	data.receive(ticket,data.sample())
	refresh()

func previous():
	if back.is_empty():
		return
	var entry = back.pop_back()
	if entry[0] == "Graph":
		data.select(data.revision)
		refresh()
	else:
		load_content(entry[1],entry[0])
		panels[1].editor.scroll_vertical = entry[2]
		panels[1].editor.scroll_horizontal = entry[3]
	if orbit.target.panel != 1:
		focus(1)

func focus(i):
	cancel_pointer()
	orbit.go(orbit.view(i))

func fill():
	cancel_pointer()
	if orbit.target.fill:
		orbit.go(restore)
	else:
		restore = orbit.target
		var i = orbit.target.panel
		orbit.go(orbit.view(1 if i < 0 else i,1,Vector2(0.5,0.5),true))

func zoom(factor: float, point := Vector2(-1,-1)):
	var state = orbit.target
	var i: int = state.panel
	var hit := orbit.hit(point) if point.x >= 0 else -1
	var anchor: Vector2 = state.anchor
	var amount: float = state.zoom
	if factor > 1 and hit >= 0:
		if hit != i:
			i = hit
			amount = 1.0
		anchor = orbit.pixel(i,point)/orbit.SIZES[i]
	elif factor > 1 and i < 0:
		i = 1
		amount = 1
	amount = clampf(amount*factor,0.72,2.4)
	orbit.go(orbit.view(i,amount,anchor,state.fill))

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
	gesture.clear()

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
	if (p.y < 52 and p.x >= panel.size.x-58) or (double and p.y < panel.TOP and not (i == 1 and data.mode != "Graph" and p.y >= 52 and p.x < 100)):
		focus(i)
	elif i == 1 and data.mode != "Graph" and p.y >= 52 and p.y < panel.TOP and p.x < 100:
		previous()
	else:
		var r = panel.row_at(p)
		if r < 0:
			return
		var value = panel.rows[r]
		match i:
			0:
				if data.files().has(value):
					open(value,"File")
				else:
					if panel.expanded.has(value):
						panel.expanded.erase(value)
					else:
						panel.expanded.append(value)
					panel.refresh()
			1:
				data.select(value)
				refresh()
			2: open(value,"Diff")

func key(event):
	if event.keycode == KEY_ESCAPE:
		escape()
	elif event.ctrl_pressed and event.keycode == KEY_K:
		search()
	elif event.alt_pressed and event.keycode == KEY_LEFT:
		previous()
	elif event.ctrl_pressed and event.keycode == KEY_C and data.mode != "Graph":
		panels[1].editor.copy()
	elif not event.alt_pressed and not event.ctrl_pressed:
		match event.keycode:
			KEY_0, KEY_1, KEY_2, KEY_3: focus(event.keycode-KEY_1)
			KEY_LEFT, KEY_RIGHT:
				var i: int = orbit.target.panel
				focus(clampi((1 if i < 0 else i)+(1 if event.keycode == KEY_RIGHT else -1),0,2))
			KEY_F: fill()

func _input(event):
	if dialog.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			escape()
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and not dialog.get_rect().has_point(event.position):
			dialog.hide()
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
	if top.get_parent().get_rect().has_point(pos) or bottom.get_parent().get_rect().has_point(pos):
		return
	var i := orbit.hit(pos)
	var p := orbit.pixel(i,pos) if i >= 0 else Vector2.ZERO
	var editing: bool = i == 1 and data.mode != "Graph" and p.y >= panels[1].TOP
	if event is InputEventMouseMotion:
		if previous_hover >= 0 and previous_hover != i:
			panels[previous_hover].hover = -1
			panels[previous_hover].redraw()
		previous_hover = i
		if i >= 0:
			panels[i].hover = panels[i].row_at(p)
			panels[i].redraw()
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
			panels[i].scroll(direction*76*event.factor)
		return
	if button_id not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT]:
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
		"pose":orbit.pose,"double":event.double_click,"moved":false,"interrupted":orbit.moving}
	if orbit.moving:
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
		if g.kind == "turn" and g.moved:
			var step := clampf(g.pose.x-delta.x/(size.x*0.32),-1,1)
			orbit.apply(Vector4(step,g.pose.y,0,0),clampf(delta.y/size.y,-0.09,0.09))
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
		if g.interrupted and not event.canceled:
			# Hold projection during capture. A row action can supersede this focus.
			orbit.go(orbit.view(i))
		if event.canceled:
			gesture = g
			cancel()
		elif g.kind == "editor":
			forward(event,orbit.pixel(i,event.position))
		elif g.kind == "turn":
			if g.moved:
				focus(roundi(orbit.pose.x)+1)
			else:
				if g.button == MOUSE_BUTTON_RIGHT:
					menu()
		elif g.kind == "click" and not g.moved:
			activate(i,g.local,g.double)
