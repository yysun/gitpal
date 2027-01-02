# Coordinate the fixed HUD, repository reads and pointer ownership in window pixels.
extends Control

const Tokens = preload("res://design_tokens.gd")
const ThemeEngine = preload("res://theme_engine.gd")
const ThemePicker = preload("res://theme_picker.gd")
var themes := ThemeEngine.new()
var appearance := preload("res://appearance.gd").new()
var backdrop := TextureRect.new()
var theme_picker: ThemePicker
var theme_scan := Thread.new()
var scan_target := 0
var preview_theme: ThemeEngine
var palette: Dictionary:
	get: return preview_theme.palette if preview_theme else themes.palette
const PanelView = preload("res://panel.gd")
var orbit := preload("res://orbit.gd").new()
var data := preload("res://sample.gd").new()
var snapshot := {"history":"", "status":""}
var panels := []
var restore := {}
var led := false # content picked at full width led to the center
var origin := -1 # the list that Back returns to at full width
var noticed := false # the dialog only says that a read takes long
var slow := 0 # when a read has taken long enough to say so
const NONE := -2
const TOP_LEFT := {"scroll":Vector2i.ZERO, "selection":[]}
const HERE := -3
const ZOOM_IN := 1.22
const ZOOM_OUT := 0.82
const MIN_ZOOM := 0.72
const MAX_ZOOM := 2.4
const ZOOM_KEYS := {
	KEY_EQUAL:ZOOM_IN, KEY_PLUS:ZOOM_IN, KEY_KP_ADD:ZOOM_IN,
	KEY_MINUS:ZOOM_OUT, KEY_UNDERSCORE:ZOOM_OUT, KEY_KP_SUBTRACT:ZOOM_OUT,
}
var zoom_keys_down := []
var titled := NONE # what the second press of a double-click fills, -1 to leave fill or HERE for nothing
var titled_from := {} # the view before that first press
var gesture := {}
const WALK := {KEY_W:Vector2.UP, KEY_A:Vector2.LEFT, KEY_S:Vector2.DOWN, KEY_D:Vector2.RIGHT}
const PACE := 900.0 # window pixels per second while a key is held
const STEP := 40.0 # and at once, so a tap also shows
var walking := [] # the keys held down to move the view
var walked := false
const HistoryMenu = preload("res://history_menu.gd")
var history_menu: HistoryMenu
const Settings = preload("res://settings_window.gd")
var settings: Settings
var plain_dialog := PanelContainer.new()
var plain_options := VBoxContainer.new()
var dialog := plain_dialog
var options := plain_options
var wide := Tokens.POPUP_WIDTH # of the plain dialog
var query := LineEdit.new()
var results := ItemList.new()
var results_hint := Label.new()

var top := HBoxContainer.new()
var tree_button: Button
var reminder_strip := Control.new()
var loop_actions := HBoxContainer.new()
var reminder_offset := 0.0
var reminder_styles := {} # the resting and hover style by palette accent
var glow_phase := 0.0
var quick_actions := HBoxContainer.new()
var dismissed := {}
var reminders := []
var jump: Button
var source := preload("res://commit.gd").new(self)
var warning: Button # shows while the repository cannot be read
var previous_hover := -1
var browser_hint := Label.new()
var active_until := 0

func _ready():
	get_tree().auto_accept_quit = false
	if snapshot.has("root"):
		data.attach(snapshot)
	theme = themes.control_theme()
	make_reminder_styles()
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mouse_filter = MOUSE_FILTER_IGNORE
	var layer := CanvasLayer.new()
	layer.layer = -1
	add_child(layer)
	orbit.reduced = appearance.reduced
	backdrop.texture = appearance.texture(palette)
	backdrop.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	backdrop.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	backdrop.mouse_filter = MOUSE_FILTER_IGNORE
	layer.add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	var env := WorldEnvironment.new()
	env.environment = Environment.new()
	env.environment.background_mode = Environment.BG_CANVAS
	env.environment.background_canvas_max_layer = -1
	add_child(env)
	add_child(orbit)
	for i in 3:
		var panel = PanelView.new()
		panel.palette = palette
		panel.data = data
		panel.index = i
		panel.form = source if i == 2 else null
		panels.append(panel)
		orbit.mount(i,panel)
	bar(top)
	browser_hint.text = "Open in browser"
	browser_hint.add_theme_stylebox_override("normal",theme.get_stylebox("panel","TooltipPanel"))
	browser_hint.add_theme_color_override("font_color",palette.MENU_FOREGROUND)
	browser_hint.mouse_filter = MOUSE_FILTER_IGNORE
	browser_hint.hide()
	add_child(browser_hint)
	var logo := button(top,"GitPal" if data.live else "GitPal   /   Demo",menu)
	logo.add_theme_font_size_override("font_size",Tokens.FONT_HEADING)
	logo.add_theme_color_override("font_color",palette.HUD_EMPHASIS)
	tree_button = button(top,"main  ▾",switch_tree)
	tree_button.clip_text = true
	tree_button.custom_minimum_size.x = 150
	reminder_strip.clip_contents = true
	reminder_strip.size_flags_horizontal = SIZE_EXPAND_FILL
	top.add_child(reminder_strip)
	for row in [quick_actions,loop_actions]:
		reminder_strip.add_child(row)
		row.add_theme_constant_override("separation",12)
	warning = button(top,"Not updating",show_trouble)
	warning.add_theme_color_override("font_color",palette.WARNING_FOREGROUND)
	warning.hide()
	jump = button(top,"Jump to HEAD",head)
	button(top,"•••",menu)
	add_child(dialog)
	dialog.hidden.connect(close_theme_picker)
	options.add_theme_constant_override("separation",Tokens.POPUP_GAP)
	dialog.add_child(options)
	query.placeholder_text = "Search commits or files"
	query.text_changed.connect(find_matches)
	results_hint.theme_type_variation = &"PopupDetail"
	results_hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	results_hint.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	results_hint.mouse_filter = MOUSE_FILTER_IGNORE
	results.add_child(results_hint)
	results_hint.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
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
	style.bg_color = palette.HUD_BACKGROUND
	style.set_border_width_all(1)
	style.border_color = palette.HUD_BORDER
	style.set_corner_radius_all(Tokens.HUD_RADIUS)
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
	b.pressed.connect(action)
	parent.add_child(b)
	if not dialog.is_ancestor_of(parent):
		b.flat = true
		b.focus_mode = FOCUS_NONE
		b.add_theme_font_size_override("font_size",Tokens.FONT_UI)
		b.add_theme_color_override("font_color",palette.HUD_FOREGROUND)
	elif parent == options:
		b.theme_type_variation = &"RowButton"
		b.alignment = HORIZONTAL_ALIGNMENT_LEFT
		b.clip_text = true
	return b

# The parts of a popup. Their look comes from ThemeEngine.popup_theme.
func caption(text: String, variation: StringName) -> Label:
	var line := Label.new()
	line.text = text
	line.theme_type_variation = variation
	options.add_child(line)
	return line

func paragraph(text: String) -> Label:
	var body := caption(text,&"")
	body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	# Without a width, wrapped text first asks for one word per line and stretches the dialog.
	body.custom_minimum_size.x = text_width()
	return body

func text_width() -> float:
	return dialog_width()-2*Tokens.POPUP_PADDING

func dialog_width() -> float:
	return minf(wide,size.x-32)

# The last row, with the main action at the right.
func footer() -> HBoxContainer:
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation",8)
	options.add_child(row)
	return row

func progress(text: String):
	prompt()
	wide = Tokens.POPUP_NOTICE_WIDTH
	paragraph(text).horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	center_dialog()

# Move the view while W, A, S or D is down.
func walk(distance: float, way := Vector2.ZERO):
	if dialog.visible:
		walking.clear()
	if walking.is_empty():
		if walked:
			walked = false
			# A drag that is still going on lets go of the view itself.
			if not gesture.get("moved",false):
				orbit.held = false
				orbit.go(orbit.target)
		return
	if gesture.get("kind") == "pan":
		return
	if way == Vector2.ZERO:
		for code in walking:
			way += WALK[code]
	var next := orbit.pan(orbit.target,way.normalized()*distance)
	if next != orbit.target:
		walked = true
		orbit.held = true
		orbit.steer(next)

# Face the panel again at its usual size. Full width stays.
func reset():
	if orbit.target.panel < 0:
		focus(-1)
	else:
		face(orbit.target.panel)

func _process(delta):
	layout_reminders(delta)
	walk(PACE*minf(delta,0.034))
	if not zoom_keys_down.is_empty():
		hold_zoom(minf(delta,0.034))
	if active_until and not orbit.moving and not orbit.settling and orbit.lean == orbit.lean_goal and Time.get_ticks_msec() >= active_until:
		OS.low_processor_usage_mode = true
		active_until = 0
	if worker.is_started() and not worker.is_alive():
		complete(worker.wait_to_finish())
	if theme_scan.is_started() and not theme_scan.is_alive():
		var result = theme_scan.wait_to_finish()
		if theme_picker:
			if theme_picker.get_instance_id() == scan_target:
				theme_picker.populate(result)
				center_dialog()
			else:
				scan_themes()
	source.poll()
	if not browser.is_empty() and not launched:
		poll_browser()
	# A notice would take the keys from someone who types a message, or replace a question.
	if slow and Time.get_ticks_msec() >= slow and not dialog.visible and not source.message.has_focus():
		notice()
	if data.live and not snapshot.get("chooser",false):
		watch_repo(delta,has_display and get_window().mode == Window.MODE_MINIMIZED)
	if panels[2].returns != filled(2):
		panels[2].returns = filled(2)
		panels[2].redraw()

func refit():
	close_history_menu()
	cancel()
	orbit.sharpen()
	tree_button.custom_minimum_size.x = clampf(size.x-540,60,150)
	top.get_parent().position = Vector2(16,10)
	top.get_parent().size = Vector2(size.x-32,44)
	if dialog.visible:
		center_dialog()

func center_dialog():
	if dialog != plain_dialog:
		settings.fit(size)
		if theme_picker:
			theme_picker.fit(settings.card.size.y)
		return
	dialog.size = Vector2(dialog_width(),0)
	dialog.position = ((size-dialog.size)/2).round()

func prompt(page := ""):
	close_theme_picker()
	if page != "" or dialog != plain_dialog:
		dialog.hide()
		if page != "" and not settings:
			settings = Settings.new()
			add_child(settings)
			settings.setup(orbit)
			settings.card.hidden.connect(close_theme_picker)
		dialog = plain_dialog if page == "" else settings.card
		options = plain_options if page == "" else settings.body
	close_history_menu()
	titled = NONE
	noticed = false
	wide = Tokens.POPUP_WIDTH
	# Keys must not reach a control behind the dialog.
	get_viewport().gui_release_focus()
	source.release()
	Input.set_default_cursor_shape(Input.CURSOR_ARROW)
	if not gesture.is_empty():
		cancel()
	for item in options.get_children():
		if item != query and item != results:
			options.remove_child(item)
			item.queue_free()
	query.hide()
	results.hide()
	if page == "":
		dialog.theme = ThemeEngine.popup_theme(palette)
		dialog.show()
	else:
		settings.open(self,page)

func update_reminders():
	var items: Array = snapshot.get("reminders",[])
	var hidden: Array = dismissed.get(snapshot.root,[]).filter(func(item): return item in items)
	dismissed[snapshot.root] = hidden
	var active := items.filter(func(item): return item not in hidden)
	if active == reminders:
		return
	reminders = active
	reminder_offset = 0.0
	for row in [quick_actions,loop_actions]:
		for child in row.get_children():
			row.remove_child(child)
			child.queue_free()
		var merged := merged_trees()
		for item in reminders:
			if merged.size() > 1 and item == merged[0]:
				var all := button(row,"Remove %d merged worktrees" % merged.size(),remove_merged)
				all.tooltip_text = "\n".join(merged.map(func(tree): return tree.branch))
				# Green sets it apart from the reminders for one worktree.
				dress_reminder(all,"BRANCH_ACCENT")
			add_reminder_button(row,item)
		row.reset_size()

func add_reminder_button(row,item):
	var text: String = item.action
	if text in ["Open","Remove"]:
		text += " "+item.path.replace("\\","/").get_file()
	elif text == "Push":
		text += " %d" % snapshot.tracking.ahead
	elif text == "Pull":
		text += " %d" % snapshot.tracking.behind
	else:
		text = item.title
	var shortcut := button(row,text,show_reminders if item.action == "" else act_on_reminder.bind(item))
	shortcut.tooltip_text = item.title+"\n"+item.detail
	dress_reminder(shortcut)

func dress_reminder(shortcut: Button, accent := "REMINDER_ACCENT"):
	shortcut.set_meta("accent",accent)
	shortcut.flat = false
	shortcut.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	style_reminder(shortcut)

func style_reminder(shortcut: Button):
	var accent: String = shortcut.get_meta("accent")
	var styles: Array = reminder_styles[accent]
	shortcut.add_theme_color_override("font_color",palette[accent])
	shortcut.add_theme_color_override("font_hover_color",palette.HUD_EMPHASIS)
	shortcut.add_theme_stylebox_override("normal",styles[0])
	shortcut.add_theme_stylebox_override("hover",styles[1])
	shortcut.add_theme_stylebox_override("pressed",styles[1])

func make_reminder_styles():
	for accent in ["REMINDER_ACCENT","BRANCH_ACCENT"]:
		reminder_styles[accent] = [reminder_style(palette[accent],false),reminder_style(palette[accent],true)]

func reminder_style(accent: Color, highlight: bool) -> StyleBoxFlat:
	var glow := StyleBoxFlat.new()
	glow.bg_color = palette.PANEL_BACKGROUND.lerp(accent,Tokens.REMINDER_HOVER_TINT if highlight else Tokens.REMINDER_TINT)
	glow.border_color = Color(accent,Tokens.REMINDER_BORDER_OPACITY)
	glow.set_border_width_all(1)
	glow.set_corner_radius_all(Tokens.REMINDER_RADIUS)
	glow.set_content_margin_all(3)
	glow.content_margin_left = 12
	glow.content_margin_right = 12
	glow.shadow_color = Color(accent,Tokens.REMINDER_HOVER_SHADOW_OPACITY if highlight else Tokens.REMINDER_SHADOW_OPACITY)
	glow.shadow_size = Tokens.REMINDER_SHADOW_SIZE
	return glow

# Two identical rows meet at the seam. Keep buttons still while aiming or clicking.
func layout_reminders(delta: float):
	if reminders.is_empty():
		return
	# Both rows share one halo. Keep the label and border steady for readability.
	glow_phase = 0.0 if orbit.reduced else fposmod(glow_phase+delta*TAU/3.2,TAU)
	var strength := snappedf(Tokens.REMINDER_SHADOW_OPACITY+Tokens.REMINDER_PULSE_OPACITY*sin(glow_phase),0.01)
	for styles in reminder_styles.values():
		if not is_equal_approx(styles[0].shadow_color.a,strength):
			styles[0].shadow_color.a = strength
	var width := reminder_strip.size.x
	var span := quick_actions.size.x+12.0
	var overflow := span > width
	loop_actions.visible = overflow and not orbit.reduced
	if not loop_actions.visible:
		reminder_offset = 0.0
	elif not dialog.visible and not reminder_strip.get_global_rect().has_point(get_global_mouse_position()) and not Input.is_mouse_button_pressed(MOUSE_BUTTON_LEFT):
		reminder_offset = fposmod(reminder_offset+minf(delta,0.05)*36.0,span)
	var x := 6.0-reminder_offset
	quick_actions.position = Vector2(x,(reminder_strip.size.y-quick_actions.size.y)*0.5).round()
	loop_actions.position = quick_actions.position+Vector2(span,0)

func show_reminders():
	prompt("Reminders")
	settings.detail.text = str(reminders.size())
	if reminders.is_empty():
		caption("No active reminders.",&"PopupDetail")
	else:
		for item in reminders:
			var row := HBoxContainer.new()
			row.add_theme_constant_override("separation",8)
			options.add_child(row)
			var copy := VBoxContainer.new()
			copy.size_flags_horizontal = SIZE_EXPAND_FILL
			row.add_child(copy)
			var title := Label.new()
			title.text = item.title
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			copy.add_child(title)
			var detail := Label.new()
			detail.text = item.detail
			detail.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			detail.theme_type_variation = &"PopupDetail"
			copy.add_child(detail)
			if item.action != "":
				button(row,item.action,act_on_reminder.bind(item)).size_flags_vertical = SIZE_SHRINK_CENTER
			var hide_item := button(row,"×",dismiss_reminder.bind(item))
			hide_item.tooltip_text = "Dismiss for this session"
			hide_item.theme_type_variation = &"QuietButton"
			hide_item.size_flags_vertical = SIZE_SHRINK_CENTER
			options.add_child(HSeparator.new())
	var actions := footer()
	if not dismissed[snapshot.root].is_empty():
		button(actions,"Restore dismissed",func():
			dismissed.erase(snapshot.root)
			update_reminders()
			show_reminders())
	if merged_trees().size() > 1:
		button(actions,"Remove %d merged worktrees…" % merged_trees().size(),remove_merged)
	button(actions,"Close",dialog.hide)
	center_dialog()

# Dismissed ones are left out, so dismissing a worktree keeps it.
func merged_trees() -> Array:
	return reminders.filter(func(item): return item.action == "Remove")

func remove_merged():
	var items := merged_trees()
	if items.is_empty() or source.busy() or worker.is_started():
		return
	dialog.hide()
	var choice := {"alsoRemote":false}
	var extra := VBoxContainer.new()
	extra.add_child(source.passage("\n".join(items.map(func(item): return item.branch+"\n    "+item.path))))
	var remote := items.filter(func(item): return item.get("remote") != null).size()
	if remote > 0:
		var also := CheckBox.new()
		also.text = "Also delete %d of these branches on the remote" % remote
		also.toggled.connect(func(on): choice.alsoRemote = on)
		extra.add_child(also)
	source.ask("This also deletes their local branches. GitPal will check that each worktree is clean and its branch is still merged into %s." % items[0].base,
		func(): source.remove_worktrees(items.map(func(item):
			return item.merged({"alsoRemote":choice.alsoRemote and item.get("remote") != null}))),
		"Remove all","Remove %d merged worktrees?" % items.size(),extra)

func dismiss_reminder(item):
	dismissed[snapshot.root].append(item)
	update_reminders()
	show_reminders()

func act_on_reminder(item):
	if item not in reminders or source.busy() or worker.is_started():
		return
	dialog.hide()
	match item.action:
		"Changes":
			working_tree()
			face(2)
		"History": head()
		"Open": read_tree(item.path)
		"Remove":
			var text := "%s\n\nThis also deletes local branch %s. GitPal will check that the worktree is clean and the branch is still merged into %s." % [item.path,item.branch,item.base]
			var choice := {"alsoRemote":false}
			var also: CheckBox = null
			if item.get("remote") == null:
				text += " Remote branches are unaffected."
			else:
				also = CheckBox.new()
				also.text = "Also delete %s on %s" % [item.branch,item.remote.name]
				also.toggled.connect(func(on): choice.alsoRemote = on)
			source.ask(text,func(): source.remove_worktree(item.merged(choice)),"Remove","Remove this worktree?",also)
		"Push","Pull","Sync…":
			if data.remote_action == item.action:
				remote_action()

func menu():
	prompt("Workspace")
	settings.group("REPOSITORY")
	if data.mode != "Graph" and selected_text() != "":
		button(options,"Copy selection",copy_selection)
	button(options,"Switch repository…",switch_tree)
	if data.live and not snapshot.get("chooser",false):
		button(options,"Refresh repository",read_repo.bind("inspect",snapshot.root))
		button(options,"Show working tree changes",working_tree)
	button(options,"View Git snapshot",show_snapshot)
	if data.live and not snapshot.get("chooser",false):
		settings.group("UPDATES")
		button(options,"Fetch",source.fetch)
		button(options,"Reminders…",show_reminders)
		settings.value(button(options,"Auto-fetch every 3 minutes",toggle_auto_fetch),"On" if auto_fetch else "Off")
		if fetch_error != "":
			button(options,"Last auto-fetch failed…",source.explain.bind(fetch_error,"Auto-fetch failed"))
	if data.live:
		settings.group("ADD GITPAL TO")
		button(options,"Start menu" if OS.get_name() == "Windows" else "Applications",read_repo.bind("add-apps",snapshot.root))
		var codex := button(options,"Codex toolbar (current project)",read_repo.bind("add-codex",snapshot.root))
		codex.disabled = snapshot.get("chooser",false)
		codex.tooltip_text = "Open a repository first" if codex.disabled else snapshot.root
		button(options,"Claude Code",read_repo.bind("add-claude",snapshot.root))
	center_dialog()

func theme_menu():
	prompt("Theme")
	var title := ThemeEngine.ORIGINAL
	var choice := "✓  "+title if themes.current == title else title+"   ·   Restore default"
	var default_row := button(options,choice,apply_theme.bind(title))
	if themes.current == title:
		default_row.theme_type_variation = &"ActiveButton"
	theme_picker = ThemePicker.new(themes)
	options.add_child(theme_picker)
	theme_picker.preview.connect(preview_colors)
	theme_picker.chosen.connect(func(item): apply_theme(item.name,item.colors))
	theme_picker.search.text_changed.connect(func(_text): center_dialog())
	var actions := footer()
	button(actions,"Import VS Code theme…",pick_theme)
	button(actions,"Cancel",dialog.hide)
	theme_picker.search.grab_focus()
	scan_themes()
	center_dialog()

func scan_themes():
	if theme_scan.is_started():
		return
	scan_target = theme_picker.get_instance_id()
	if not snapshot.has("node") or not snapshot.has("helper") or theme_scan.start(
			execute.bind(snapshot.node,snapshot.helper,{"action":"themes"})) != OK:
		theme_picker.populate({"error":true})

func close_theme_picker():
	if theme_picker:
		theme_picker.hover(-1)
		theme_picker = null

func preview_colors(item: Dictionary):
	if not theme_picker:
		return
	if item.is_empty():
		preview_theme = null
	else:
		preview_theme = ThemeEngine.new()
		preview_theme.choose(item.name,item.colors,false)
	refresh_colors()

func pick_theme():
	theme_picker.hover(-1)
	pick_file("Import VS Code theme","*.json,*.jsonc ; VS Code color themes",import_theme)

func pick_file(title: String, filter: String, selected: Callable):
	var picker := FileDialog.new()
	picker.access = FileDialog.ACCESS_FILESYSTEM
	picker.file_mode = FileDialog.FILE_MODE_OPEN_FILE
	picker.filters = PackedStringArray([filter])
	picker.use_native_dialog = true
	picker.title = title
	add_child(picker)
	picker.canceled.connect(picker.queue_free)
	picker.file_selected.connect(func(path):
		if picker.is_queued_for_deletion():
			return
		picker.queue_free()
		selected.call(path))
	picker.popup_centered_ratio(0.75)

func import_theme(path: String):
	read_preference("theme",path)

func read_preference(action: String, path: String):
	if worker.is_started():
		return
	notice("Reading image…" if action == "background" else "Reading…")
	pending = {"action":action,"path":path}
	if worker.start(execute.bind(snapshot.node,snapshot.helper,pending.duplicate())) != OK:
		complete({"error":"Could not start reader"})

func finish_theme(result: Dictionary):
	if not noticed:
		return
	if result.has("error"):
		source.explain(result.error,"Could not import theme")
	elif ThemeEngine.normalized(result.colors).is_empty():
		source.explain("Choose a theme with supported workbench colors such as editor.background.","Could not import theme")
	else:
		var title: String = result.name
		if title == ThemeEngine.ORIGINAL:
			title += " (VS Code)"
		apply_theme(title,result.colors)

func apply_theme(title: String, colors: Dictionary = {}) -> bool:
	var error := themes.choose(title,colors)
	if error != OK:
		source.explain(error_string(error),"Could not change theme")
		return false
	close_history_menu()
	dialog.hide()
	refresh_colors()
	return true

func refresh_colors():
	if appearance.name == "Solid":
		backdrop.texture = appearance.texture(palette)
	# Keep the menu's inherited theme stable during previews.
	if not preview_theme:
		theme = themes.control_theme()
	top.get_parent().add_theme_stylebox_override("panel",skin())
	browser_hint.add_theme_stylebox_override("normal",theme.get_stylebox("panel","TooltipPanel"))
	browser_hint.add_theme_color_override("font_color",palette.MENU_FOREGROUND)
	for child in top.get_children():
		if child is Button:
			child.add_theme_color_override("font_color",palette.HUD_FOREGROUND)
	top.get_child(0).add_theme_color_override("font_color",palette.HUD_EMPHASIS)
	warning.add_theme_color_override("font_color",palette.WARNING_FOREGROUND)
	make_reminder_styles()
	for row in [quick_actions,loop_actions]:
		for shortcut in row.get_children():
			style_reminder(shortcut)
	for panel in panels:
		panel.apply_palette(palette)
	source.apply_palette()

func background_menu():
	prompt("Background")
	settings.detail.text = appearance.name
	var preview := TextureRect.new()
	preview.texture = backdrop.texture
	preview.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	preview.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	preview.custom_minimum_size.y = clampf(size.y-410,64,190)
	options.add_child(preview)
	settings.group("WORKSPACE BACKGROUND")
	for title in appearance.BUILT_INS:
		var chosen: bool = title == appearance.name
		var row := button(options,("✓  " if chosen else "")+("Solid theme color" if title == "Solid" else title),choose_background.bind(title))
		if chosen:
			row.theme_type_variation = &"ActiveButton"
	button(options,"Choose image…",pick_background)
	center_dialog()

func pick_background():
	pick_file("Choose background","*.png,*.jpg,*.jpeg,*.webp ; Background images",
		func(path): read_preference("background",path))

func choose_background(title: String, picture: Texture2D = null):
	var error := appearance.choose(title,picture)
	if error != OK:
		source.explain(error_string(error),"Could not change background")
		return
	backdrop.texture = appearance.texture(palette)
	background_menu()

func viewer_font():
	prompt("File viewer font")
	var panel = panels[1]
	settings.group("FONT FAMILY")
	var families := OS.get_system_fonts()
	families.sort()
	var list := ItemList.new()
	list.custom_minimum_size.y = minf(208,maxf(80,size.y-350))
	list.add_item("Default monospace")
	for family in families:
		list.add_item(family)
	list.select(families.find(panel.viewer_family)+1)
	options.add_child(list)
	settings.group("SIZE")
	var pixels := SpinBox.new()
	pixels.min_value = 8
	pixels.max_value = 40
	pixels.value = roundi(panel.text_size)
	pixels.suffix = "px"
	options.add_child(pixels)
	var actions := footer()
	button(actions,"Cancel",dialog.hide)
	button(actions,"Apply",func():
		pixels.apply()
		var index := list.get_selected_items()[0] if list.is_anything_selected() else 0
		var spot = spotted()
		panel.set_viewer_font(list.get_item_text(index) if index else "",pixels.value)
		put_back(spot)
		dialog.hide()).theme_type_variation = &"PrimaryButton"
	center_dialog()
	list.grab_focus()
	list.ensure_current_is_visible.call_deferred()

func toggle_auto_fetch():
	auto_fetch = not auto_fetch
	next_fetch = 0
	menu()

func remote_action():
	match data.remote_action:
		"Fetch":
			source.fetch()
		"Pull":
			source.transfer("pull",snapshot.head,snapshot.label,snapshot.destination)
		"Push":
			var dest = snapshot.destination
			var target: String = dest.remote+"/"+dest.ref.trim_prefix("refs/heads/")
			var amount := "1 commit" if snapshot.tracking.ahead == 1 else "%d commits" % snapshot.tracking.ahead
			source.ask("From %s to %s." % [source.branch_name(),target],
				source.transfer.bind("push",snapshot.head,snapshot.label,dest),"Push","Push %s?" % amount)
		"Sync…":
			var counts = snapshot.tracking
			prompt()
			caption("Branches have diverged",&"PopupTitle")
			caption("%d↓ behind   ·   %d↑ ahead" % [counts.behind,counts.ahead],&"PopupDetail")
			paragraph("Fetch to update the counts. If both branches still have new commits, merge or rebase in a terminal before pushing.")
			var actions := footer()
			button(actions,"Close",dialog.hide)
			button(actions,"Fetch",source.fetch).theme_type_variation = &"PrimaryButton"
			center_dialog()

func selected_text() -> String:
	var panel = panels[1]
	return panel.preview.get_selected_text() if panel.preview.visible else panel.editor.get_selected_text()

func copy_selection():
	var text := selected_text()
	if text != "":
		DisplayServer.clipboard_set(text)
	dialog.hide()

func toggle_motion():
	var error := appearance.motion(not orbit.reduced)
	if error != OK:
		source.explain(error_string(error),"Could not save motion setting")
		return
	orbit.reduced = appearance.reduced
	if orbit.reduced:
		orbit.lean = Vector2.ZERO
		orbit.lean_goal = Vector2.ZERO
		orbit.finish()
	if settings and settings.card.visible:
		settings.motion_state.text = "On" if orbit.reduced else "Off"

func show_snapshot():
	prompt()
	caption("Git snapshot",&"PopupTitle")
	var text := TextEdit.new()
	text.editable = false
	text.add_theme_font_override("font",preload("res://code.tres"))
	text.custom_minimum_size.y = minf(360,size.y-170)
	text.text = "Recent commits\n"+snapshot.history+"\n\nChanges\n"+snapshot.status
	options.add_child(text)
	button(footer(),"Close",dialog.hide)
	center_dialog()

func search():
	prompt()
	query.show()
	results.show()
	results.custom_minimum_size.y = minf(240,size.y-130)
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
			# Rows can shift while the list is open, so remember the commit itself.
			results.set_item_metadata(results.add_item(title),{"commit":data.oid(id)} if data.live and id >= 0 else id)
	results_hint.visible = results.item_count == 0
	results_hint.text = "Type to search" if term == "" else "No matches"

func choose(index):
	var value = results.get_item_metadata(index)
	dialog.hide()
	if value is Dictionary:
		value = data.commits.find_custom(func(c): return c.oid == value.commit)
		if value < 0:
			# It is no longer listed. Show what is.
			search()
			return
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

func reset_view(keep := false):
	jump.text = "Jump to HEAD"
	jump.disabled = data.live and data.head < 0
	origin = -1
	query.clear()
	results.clear()
	for panel in panels:
		panel.offset = 0
		panel.hover = -1
		panel.over = -1
	panels[0].expanded = ["src"]
	if data.live and data.head >= 0:
		reveal(data.head)
	refresh()
	if not keep:
		focus(-1)

var recent := []

func apply_repo(info, keep := false):
	stop_browser()
	next_fetch = 0
	fetch_error = ""
	confirmed()
	snapshot.merge(info,true)
	data.attach(snapshot)
	update_reminders()
	get_window().title = "GitPal %s  |  %s  |  %s" % [snapshot.version,snapshot.label,snapshot.root]
	tree_button.text = "Open repository…" if snapshot.get("chooser",false) else snapshot.root.replace("\\","/").get_file()+"  ▾"
	tree_button.tooltip_text = snapshot.root
	reset_view(keep)
	# Another worktree keeps the view, as it keeps the framing.
	if not keep:
		source.switch(false)
	if not snapshot.get("chooser",false):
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
const FETCH_INTERVAL_MS := 180000
var next_fetch := 0
var auto_fetch := true
var fetch_error := ""
const BACKUP_INTERVAL := 300.0
var backup := BACKUP_INTERVAL
var pipe_check := 0.0
var health_check := 30.0
var suspended := false
var has_display := DisplayServer.get_name() != "headless"
var retry_delay := 2.0
var misses := 0 # refreshes that failed in a row
var trouble := "" # why the last one did
var read_at := "" # when the repository was last read
var followed := {} # the open file that the background read brings back

func confirmed():
	misses = 0
	read_at = Time.get_time_string_from_system().left(5)
	source.behind = false
	warning.hide()

# One failure can be a passing one, such as a file that is being replaced.
func missed(result):
	misses += 1
	trouble = result.get("error","Git now finds the repository at "+str(result.get("root"))+".")
	warning.visible = misses > 1

func show_trouble():
	source.explain("What you see was last read at "+read_at+" and may be out of date. GitPal keeps trying.\n\n"+trouble,"GitPal cannot read this repository")

func stop_watch():
	unwatch()
	if not watcher.is_empty():
		watcher.stdio.close()
		watcher.stderr.close()
		watcher.clear()

# The bundled watcher takes few folders, so each other worktree gets one of its own, unless a
# folder that is already watched contains it.
var sides := {}

func unwatch():
	for side in sides.values():
		side.stdio.close()
		side.stderr.close()
	sides.clear()

func watch_others():
	var wanted := {}
	var covered: Array = snapshot.get("watchDirs",[]).duplicate()
	var roots: Array = snapshot.get("others",[]).filter(func(tree): return not tree.failed).map(func(tree): return tree.root)
	roots.sort()
	for root_path in roots:
		if not covered.any(func(dir): return root_path.begins_with(dir+"/") or root_path.begins_with(dir+"\\")):
			covered.append(root_path)
			wanted[root_path] = true
	for root_path in sides.keys():
		if not wanted.has(root_path) or not OS.is_process_running(sides[root_path].pid):
			sides[root_path].stdio.close()
			sides[root_path].stderr.close()
			sides.erase(root_path)
	for root_path in wanted:
		if not sides.has(root_path):
			var side := OS.execute_with_pipe(snapshot.watcher,PackedStringArray([root_path]),false)
			if not side.is_empty():
				sides[root_path] = side

func start_watch():
	stop_watch()
	watcher = OS.execute_with_pipe(snapshot.watcher,PackedStringArray(snapshot.watchDirs),false)
	watch_others()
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
		for side in sides.values():
			if not side.stdio.get_buffer(256).is_empty():
				dirty = true
	if health_check <= 0:
		health_check = 30.0
		if watcher.is_empty() or not OS.is_process_running(watcher.pid):
			start_watch()
			dirty = true
		else:
			watch_others()
	if backup <= 0:
		dirty = true
	if worker.is_started() or source.busy() or dialog.visible or history_menu or not gesture.is_empty():
		return
	if background.is_started():
		if background.is_alive():
			return
		var result = background.wait_to_finish()
		if obsolete:
			dirty = true
		elif result.get("root") != snapshot.root:
			missed(result)
			dirty = true
			cooldown = retry_delay
			retry_delay = minf(retry_delay*2,60.0)
		else:
			retry_delay = 2.0
			backup = BACKUP_INTERVAL
			merge_repo(result,followed)
	if auto_fetch and snapshot.get("hasRemote",false) and Time.get_ticks_msec() >= next_fetch:
		source.fetch(true)
		return
	if dirty and cooldown <= 0:
		followed = data.followed()
		var request = {"action":"refresh","git":snapshot.git,"root":snapshot.root}.merged(followed)
		obsolete = false
		dirty = background.start(execute.bind(snapshot.node,snapshot.helper,request)) != OK
		cooldown = 2.0

# Takes the file that was asked for along with the rest. Another one can be open by now.
func merge_repo(info, asked = {}):
	confirmed()
	# A diff that is still being read may be older than this.
	source.overtaken = true
	var lines = data.clean(info.get("preview",data.lines)) if asked == data.followed() else data.lines
	var markup = data.markup
	if info.has("preview") and asked == data.followed():
		markup = info.get("markup")
	info.erase("markup")
	info.erase("preview")
	var changed = lines != data.lines or typeof(markup) != typeof(data.markup) or markup != data.markup
	if not changed and info.keys().all(func(k): return info[k] == snapshot[k]):
		return
	var anchors := []
	var seen: bool = panels[2].sees(panels[2].marked())
	for panel in panels:
		# Commit positions shift on refresh, so remember ids from the top row down.
		var row = floori(panel.offset/panel.ROW)
		var keys = panel.rows.slice(row) if panel.offset > 0 else []
		if panel.index == 1:
			keys = keys.map(data.oid)
		anchors.append([keys,panel.offset - row*panel.ROW])
	var spot = spotted()
	snapshot.merge(info,true)
	data.update_repo(snapshot)
	if not suspended and not watcher.is_empty():
		watch_others()
	update_reminders()
	data.lines = lines
	data.markup = markup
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
	if seen:
		follow()
	if changed:
		put_back(spot)
	source.update()

# Where the reader is in the open file. New text resets both. The place is the line at the
# top and how many of its wrapped rows are above, because rows depend on the width.
func spotted() -> Dictionary:
	var editor = panels[1].editor
	var line: int = editor.get_first_visible_line()
	# An image above the reader can change height without changing the Markdown.
	var preview: RichTextLabel = panels[1].preview
	var offset := preview.get_v_scroll_bar().value
	var paragraph := 0
	var end := preview.get_paragraph_count()
	while paragraph+1 < end:
		var mid := (paragraph+end)/2
		if preview.get_paragraph_offset(mid) <= offset:
			paragraph = mid
		else:
			end = mid
	return {"scroll":Vector2i(roundi(editor.scroll_vertical-editor.get_scroll_pos_for_line(line)),line),
		"horizontal":editor.scroll_horizontal,
		"selection":[editor.get_selection_from_line(),editor.get_selection_from_column(),
			editor.get_selection_to_line(),editor.get_selection_to_column()] if editor.has_selection() else [],
		"preview":Vector2(paragraph,offset-preview.get_paragraph_offset(paragraph))}

func put_back(spot):
	if data.markup is Array:
		var preview: RichTextLabel = panels[1].preview
		var position: Vector2 = spot.get("preview",Vector2.ZERO)
		var paragraph := mini(int(position.x),preview.get_paragraph_count()-1)
		preview.get_v_scroll_bar().value = preview.get_paragraph_offset(paragraph)+position.y
	var editor = panels[1].editor
	editor.deselect()
	if not spot.selection.is_empty() and spot.selection[2] < editor.get_line_count():
		editor.select.callv(spot.selection)
	var line := mini(spot.scroll.y,editor.get_line_count()-1)
	editor.set_line_as_first_visible(line,clampi(spot.scroll.x,0,editor.get_line_wrap_count(line)))
	editor.scroll_horizontal = spot.get("horizontal",0)

func chooser(found = null):
	prompt()
	caption("Open a repository",&"PopupTitle")
	button(options,"Open repository…",pick.bind(false))
	button(options,"Find local repositories…",pick.bind(true))
	var paths = recent if found == null else found.roots
	var heading := caption("",&"PopupSection")
	heading.text = "RECENT REPOSITORIES" if found == null else "Found %d repositories" % paths.size()
	if found != null and found.partial:
		heading.text += "  ·  Partial scan"
	if paths.is_empty() and found == null:
		heading.text = "Choose a repository or scan its parent folder."
	if not paths.is_empty():
		var list := ItemList.new()
		list.custom_minimum_size.y = minf(minf(200,paths.size()*27+12),size.y-270)
		list.allow_reselect = true
		for path in paths:
			list.add_item(path)
		list.item_selected.connect(func(i): read_repo("inspect",paths[i]))
		options.add_child(list)
	button(footer(),"Close",dialog.hide)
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
	if request.action in ["stage","unstage","commit","switch","fetch","pull","push","discard"]:
		# A long list of paths does not fit on a command line.
		var file := FileAccess.create_temp(FileAccess.WRITE,"gitpal",".json",true)
		if file == null:
			return {"error":"Could not write to the temporary folder."+("" if request.get("trashed",false) else " Nothing was changed.")}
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
	# On Windows even -1 can mean the reader was stopped after Git finished.
	if carrier != "" and (OS.get_name() == "Windows" or code not in [-1,127]):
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
	# These read quietly, so stepping through files or commits does not flash.
	if action in ["file","diff","changes"]:
		cancel_pointer()
		slow = Time.get_ticks_msec()+300
	else:
		notice("Installing…" if action.begins_with("add-") else "Reading…")
	pending = {"action":action,"git":snapshot.git,"root":root_path,"path":path,"id":revision,"ticket":data.generation}
	if action in ["file","diff"]:
		pending.oid = data.wanted.source
	elif revision >= 0:
		pending.oid = data.commits[revision].oid
	if worker.start(execute.bind(snapshot.node,snapshot.helper,pending.duplicate())) != OK:
		complete({"error":"Could not start reader"})

func notice(text := "Reading…"):
	slow = 0
	progress(text)
	noticed = true

var browser := {}
var launch_url := OS.shell_open
var launched := false
var address := ""
var deadline := 0

func stop_browser():
	if not browser.is_empty():
		browser.stdio.close()
		browser.stderr.close()
		browser.clear()

func open_browser():
	stop_browser()
	var request := Marshalls.utf8_to_base64(JSON.stringify({"root":data.content.root if data.content.root != "" else snapshot.root,"path":data.file,
		"git":snapshot.git,"oid":data.content.source,"side":data.content.side}))
	var helper: String = snapshot.helper.get_base_dir().path_join("browser.mjs")
	browser = OS.execute_with_pipe(snapshot.node,[helper,request],false)
	launched = false
	address = ""
	deadline = Time.get_ticks_msec()+10000
	if browser.is_empty():
		source.explain("Could not start the local server.")

func poll_browser():
	address += browser.stdio.get_buffer(8192).get_string_from_ascii()
	if address.contains("\n"):
		launched = true
		if address.begins_with("http://127.0.0.1:") and launch_url.call(address.strip_edges()) == OK:
			return
	elif OS.is_process_running(browser.pid) and Time.get_ticks_msec() < deadline:
		return
	stop_browser()
	source.explain("Could not open this page. Check that the Markdown or HTML file is available in the selected version.")

func _exit_tree():
	if theme_scan.is_started():
		theme_scan.wait_to_finish()
	stop_browser()
	stop_watch()
	source.finish()
	if background.is_started():
		background.wait_to_finish()
	if worker.is_started():
		worker.wait_to_finish()

func complete(result):
	slow = 0
	if pending.action == "background":
		if noticed:
			if result.has("error"):
				source.explain(result.error,"Could not load background")
			else:
				choose_background("Custom",panels[1].decode_picture(result))
		return
	if pending.action == "theme":
		finish_theme(result)
		return
	# Commit can have opened a dialog of its own meanwhile.
	if noticed:
		dialog.hide()
	if pending.action.begins_with("add-"):
		if result.has("error"):
			source.explain(result.error,"Could not add GitPal")
		else:
			source.explain(result.message,"GitPal shortcuts")
		return
	if result.has("error") and pending.action not in ["file","diff"]:
		prompt()
		caption("Could not read the repository",&"PopupTitle")
		paragraph(result.error)
		var actions := footer()
		button(actions,"Close",dialog.hide)
		button(actions,"Open another repository…",chooser).theme_type_variation = &"PrimaryButton"
		center_dialog()
		return
	match pending.action:
		"scan":
			chooser(result)
		"inspect":
			result.chooser = false
			apply_repo(result,pending.get("keep",false))
		"changes":
			data.select(pending.id)
			data.set_changes(result.changes)
			# What is selected in History decides: a commit has changes, uncommitted work a Commit.
			source.switch(false)
			panels[2].offset = 0
			refresh()
			follow()
			if pending.show:
				arrive(2)
		"file","diff":
			arrived(pending.ticket,result.get("text",result.get("error","")),result.has("error"),result.get("markup"))

# Reading the same file again keeps the place in it.
func arrived(ticket, text, failed := false, markup = null):
	# Something else was opened meanwhile.
	if ticket != data.generation:
		return
	var spot = spotted() if data.holds(data.wanted) else data.wanted.get("spot",TOP_LEFT)
	data.receive(ticket,text,failed,markup)
	refresh()
	put_back(spot)
	follow()

# Keep the open file in view in Changes.
func follow():
	if data.follows():
		panels[2].seek(panels[2].marked())

func working_tree():
	dialog.hide()
	data.select(-1)
	data.set_changes(snapshot.working)
	source.switch(true)
	panels[2].offset = 0
	refresh()
	follow()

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

# Select the commit above or below while the graph is in sight.
func move_commit(way):
	var panel = panels[1]
	if data.mode != "Graph" or worker.is_started() or orbit.target.fill and not filled(1):
		return
	var row: int = panel.rows.find(data.revision)
	var next := clampi(row+way,0,panel.rows.size()-1)
	if next != row and not panel.rows.is_empty():
		select_revision(panel.rows[next])
		panel.seek(next)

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

# Opening again what is already open keeps the place in it, but not where it came from.
func open(path, mode, listed := false, side := "", tree := ""):
	# What Commit opens is read on a thread of its own.
	if worker.is_started() and side == "":
		return
	remember()
	var entry = data.entry(path,mode,listed,side,tree)
	var held: bool = data.holds(entry)
	if held:
		entry.merge(data.content)
		data.content = entry
		data.reading = true
		refresh()
	elif data.file == path and data.content.source == entry.source and data.content.side == side and data.content.root == tree:
		flip(entry)
	# Writes can outrun the watcher, so read a local file again.
	if not held or entry.source == "":
		read(entry)
	# In the overview, Commit stays in reach beside its diff.
	face_viewer(side != "" and orbit.target.panel < 0)

func read(entry):
	var ticket = data.request(entry)
	if entry.side != "":
		source.read(ticket)
	elif data.live:
		read_repo(entry.kind.to_lower(),entry.root if entry.root != "" else snapshot.root,-1,entry.file)
	else:
		arrived(ticket,data.sample())

# At full width Back returns to the list that the file was picked from.
func remember():
	if not filled(1):
		origin = orbit.target.panel if orbit.target.fill else -1
	elif data.mode == "Graph":
		origin = -1

# Move to the previous or next file of the list that the open one came from.
func step(way):
	# Quick presses count from the file that is on its way.
	var now := source.latest()
	if data.mode == "Graph" and now == data.content or worker.is_started():
		return
	var path: String = data.beside(way,now)
	if path != "":
		var entry = now.duplicate()
		entry.file = path
		entry.files = data.listing(now)
		entry.erase("spot")
		entry.erase("other")
		read(entry)

# Show the open file as full text or as a diff. Each keeps its place while this file is open.
func toggle_kind():
	var now := source.latest()
	if data.mode == "Graph" and now == data.content or worker.is_started() or not data.has_other(now):
		return
	var entry = now.duplicate()
	entry.kind = "File" if now.kind == "Diff" else "Diff"
	if data.holds(entry):
		# Back before the other side arrived.
		entry = data.content.duplicate()
	elif entry.file == data.file and entry.side == data.content.side and entry.source == data.content.source and entry.root == data.content.root:
		flip(entry)
	read(entry)

# Remember the place on this side, and go to the one left on the other.
func flip(entry):
	if entry.kind != data.content.kind:
		entry.spot = data.content.get("other",TOP_LEFT)
		entry.other = spotted()

# A number faces its panel. Pressed again there, it switches what the panel shows.
func press(i):
	if orbit.target.panel == i and panels[i].switchable():
		switch_view(i)
	else:
		focus(i)

func switch_view(i):
	if i == 1:
		show_center(data.mode == "Graph")
	else:
		cancel_pointer()
		titled = HERE
		source.switch(not source.visible)

# History and File share the center. Put the hidden one there without changing the framing.
func show_center(content: bool):
	if content and data.content.is_empty():
		return
	if content:
		remember()
		data.reading = true
	else:
		data.rest()
		source.release()
	panels[1].hover = -1
	refresh()
	face_viewer(orbit.target.panel < 0)

func previous():
	# Back in Commit, the arrow keys go on in its list.
	if filled(2) or not orbit.target.fill or origin != 2:
		source.release()
	if filled(2):
		data.rest()
		refresh()
		arrive(1)
	elif data.mode != "Graph":
		data.rest()
		refresh()
		if orbit.target.fill and origin >= 0:
			arrive(origin)
		else:
			face_viewer()

# Content needs the wide middle position to be readable. An overview can stay one.
func face_viewer(overview := false):
	titled = HERE
	cancel_pointer()
	if orbit.target.fill:
		led = true
	elif orbit.place[1] != 1:
		orbit.bring(1)
		orbit.go(orbit.target)
	if orbit.target.panel != 1 and not overview:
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
	cancel_pointer()
	orbit.go(orbit.view(i,1,Vector2(0.5,0.5),orbit.target.fill))

# Full width needs no change of order. Only leaving it on content does.
func leave():
	cancel_pointer()
	if led and filled(1):
		orbit.bring(1)
	led = false

func focus(i):
	# Arrow keys belong to the panel that is faced.
	if i in [0,1]:
		source.release()
	leave()
	orbit.go(orbit.view(i))

# The default layout: the overview, with Files, History and Changes from the left.
func home():
	focus(-1)
	if orbit.place != [0,1,2]:
		orbit.drop([0,1,2])

func fill():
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

func hold_zoom(delta: float):
	if dialog.visible or source.message.has_focus() or source.blocked:
		zoom_keys_down.clear()
		return
	var factor: float = ZOOM_KEYS[zoom_keys_down.back()]
	if (factor > 1 and orbit.target.zoom < MAX_ZOOM) or (factor < 1 and orbit.target.zoom > MIN_ZOOM):
		zoom(pow(factor,4.0*delta))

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
		anchor = orbit.pixel(i,point)/orbit.shown(i)
	elif factor > 1 and i < 0:
		i = 1
		amount = 1
	amount = clampf(amount*factor,MIN_ZOOM,MAX_ZOOM)
	var next = orbit.view(i,amount,anchor,state.fill)
	if hit < 0 or i == state.panel:
		next.turn = state.turn
	orbit.go(next)

func escape():
	if history_menu:
		close_history_menu()
	elif dialog.visible:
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
		forward(gesture.panel,release,gesture.last)
	elif gesture.get("kind") == "swap":
		orbit.drop(gesture.order)
	# A press on a moving panel holds it. Nothing else would let it go on.
	if gesture.get("interrupted",false):
		orbit.moving = true
	gesture.clear()
	walking.clear()
	zoom_keys_down.clear()
	walked = false
	orbit.held = false

func cancel():
	cancel_pointer()
	orbit.cancel()

# Hand an event to the controls of a panel, in its own coordinates.
func forward(i, event, local):
	var copy = event.duplicate()
	copy.position = local
	copy.global_position = local
	panels[i].get_viewport().push_input(copy,true)

# The engine leaves closing to this, because presses in Commit may still be at work.
func _notification(what):
	if what == NOTIFICATION_WM_CLOSE_REQUEST and source.leave():
		get_tree().quit()

func close_history_menu():
	if history_menu:
		history_menu.plane.hide()
		history_menu.queue_free()
		history_menu = null
		panels[1].over = -1
		panels[1].redraw()
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)

func history_picker(which: int):
	close_history_menu()
	cancel_pointer()
	titled = NONE
	source.release()
	get_viewport().gui_release_focus()
	history_menu = HistoryMenu.new()
	add_child(history_menu)
	history_menu.setup(which,palette)
	var holders := {}
	var active := ""
	for i in data.trees.size():
		var tree = data.trees[i]
		var branch: String = tree.get("branch","")
		if tree.current:
			active = branch
		if branch != "":
			holders[branch] = i
		if which == 1:
			history_menu.add_row(tree.name,branch if branch != "" else "Detached HEAD","",i,tree.current,tree.path)
	if which == 0:
		var title := active if active != "" else "Detached HEAD"
		history_menu.add_row(title,"",data.branch_counts(active),null,true,title)
		for branch in snapshot.branches:
			if branch == active:
				continue
			var detail: String = data.trees[holders[branch]].name if holders.has(branch) else ""
			history_menu.add_row(branch,detail,data.branch_counts(branch),branch,false,branch)
	history_menu.chosen.connect(func(value):
		close_history_menu()
		if which == 1:
			open_tree(value)
		elif value != null:
			if holders.has(value):
				open_tree(holders[value])
			else:
				source.switch_branch(value))
	history_menu.show_on(orbit)
	panels[1].over = which
	panels[1].redraw()

func history_input(event):
	if event is InputEventKey:
		if event.pressed and event.keycode == KEY_ESCAPE:
			close_history_menu()
		elif event.pressed and event.keycode in [KEY_UP,KEY_DOWN]:
			history_menu.step(event.keycode == KEY_DOWN)
		else:
			history_menu.push_input(event.duplicate(),true)
	elif event is InputEventMouse or event is InputEventPanGesture:
		var plane = history_menu.plane
		var point := orbit.project_pixel(plane.global_transform,plane.mesh.size,event.position)
		var inside := history_menu.card.get_rect().has_point(point)
		history_menu.track_pointer(inside)
		if not inside and event is InputEventMouseButton and event.pressed:
			var which: int = panels[1].picker_at(orbit.pixel(1,event.position))
			var previous := history_menu.which
			close_history_menu()
			if event.button_index == MOUSE_BUTTON_LEFT and which in [0,1] and which != previous:
				history_picker(which)
			return
		var copy = event.duplicate()
		copy.position = point
		if copy is InputEventMouse:
			copy.global_position = point
		history_menu.push_input(copy,true)

# Opening a worktree keeps the framing, unlike opening another repository.
func open_tree(i):
	if not data.trees[i].current:
		read_tree(data.trees[i].path)

func read_tree(path):
	if source.busy():
		source.waiting = read_tree.bind(path)
		return
	read_repo("inspect",path)
	pending.keep = true

func activate(i,p,double):
	var panel = panels[i]
	var picker: int = panel.picker_at(p)
	if picker >= 0:
		if double:
			return
		if picker == panel.REMOTE:
			remote_action()
		else:
			history_picker(picker)
		return
	var way: int = panel.step_at(p)
	if way:
		step(way)
		return
	var kind: String = panel.kind_at(p)
	if kind != "":
		if kind == "Open in browser":
			if not double:
				open_browser()
		elif kind in ["Preview","Text"] and panel.markdown():
			panel.raw = kind == "Text"
			if source.latest().kind == "Diff":
				toggle_kind()
			else:
				panel.refresh()
		elif ("File" if kind in ["Text","Image"] else kind) != source.latest().kind:
			toggle_kind()
		return
	if panel.switch_at(p):
		switch_view(i)
		return
	var leaving: bool = (filled(2) if i == 2 else i == 1 and data.mode != "Graph") and p.y >= 52 and p.y < panel.TOP and p.x < 100
	if double and p.y < panel.TOP and not leaving:
		if filled(i):
			shrink()
		else:
			expand(i)
	elif p.y < 52 and p.x >= panel.size.x-58:
		press(i)
		titled = HERE
	elif leaving:
		previous()
	elif p.y < 52:
		titled = -1 if filled(i) else i
		if filled(i):
			return
		# A click only faces the panel. Dragging the header is what swaps panels.
		titled_from = orbit.target
		if orbit.target.panel != i:
			face(i)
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
			2:
				if not value is Array:
					open(value,"Diff",true)
				elif value[0] == data.CLEAN:
					return
				elif value[1] != "":
					open(value[1],"Diff",true,"",value[0])
				elif panel.tree_at(p) != "":
					read_tree(value[0])
				else:
					if not panel.folded.erase(value[0]):
						panel.folded[value[0]] = true
					panel.refresh()

func key(event):
	if event.keycode == KEY_ESCAPE:
		escape()
	elif event.is_command_or_control_pressed() and event.keycode == KEY_K:
		search()
	elif event.alt_pressed and event.keycode == KEY_LEFT:
		previous()
	elif event.is_command_or_control_pressed() and event.keycode == KEY_C and data.mode != "Graph":
		copy_selection()
	elif not event.alt_pressed and not event.is_command_or_control_pressed():
		match event.keycode:
			KEY_0: home()
			KEY_1, KEY_2, KEY_3: press(event.keycode-KEY_1)
			KEY_SPACE: toggle_kind()
			KEY_R: reset()
			var code when code in ZOOM_KEYS:
				zoom_keys_down.erase(code)
				zoom_keys_down.append(code)
				zoom(ZOOM_KEYS[code])
			KEY_W, KEY_A, KEY_S, KEY_D:
				if event.keycode not in walking:
					walking.append(event.keycode)
				walk(STEP,WALK[event.keycode])
			KEY_UP: move_commit(-1)
			KEY_DOWN: move_commit(1)
			KEY_BRACKETLEFT: step(-1)
			KEY_BRACKETRIGHT: step(1)
			KEY_LEFT, KEY_RIGHT:
				var i: int = orbit.target.panel
				focus(orbit.at_place(clampi((1 if i < 0 else orbit.place[i])+(1 if event.keycode == KEY_RIGHT else -1),0,2)))
			KEY_F: fill()

# Commit goes on working while a file is read.
func passes(event) -> bool:
	if not source.visible or dialog.visible or pending.action not in ["file","diff"]:
		return false
	if event is InputEventKey:
		return source.message.has_focus() and not (event.is_command_or_control_pressed() and event.keycode == KEY_K)
	if not event is InputEventMouse:
		return false
	if not gesture.is_empty():
		return gesture.panel == 2
	return orbit.hit(event.position) == 2 and panels[2].native(orbit.pixel(2,event.position)) and not top.get_parent().get_rect().has_point(event.position)

func _input(event):
	browser_hint.hide()
	# Keep the engine's idle sleep out of pointer handling and animated turns.
	OS.low_processor_usage_mode = false
	active_until = Time.get_ticks_msec() + 250
	# A key can come up while a dialog or a read has the input.
	if event is InputEventKey and not event.pressed:
		walking.erase(event.keycode)
		zoom_keys_down.erase(event.keycode)
	if source.blocked or worker.is_started() and not passes(event):
		get_viewport().set_input_as_handled()
		return
	if history_menu:
		history_input(event)
		get_viewport().set_input_as_handled()
		return
	if dialog.visible:
		if event is InputEventKey and event.pressed and event.keycode == KEY_ESCAPE:
			escape()
			get_viewport().set_input_as_handled()
		elif dialog != plain_dialog:
			settings.route(event)
			get_viewport().set_input_as_handled()
		elif event is InputEventMouseButton and event.pressed and not dialog.get_rect().has_point(event.position):
			dialog.hide()
			get_viewport().set_input_as_handled()
		return
	if event is InputEventKey:
		if source.take(event):
			get_viewport().set_input_as_handled()
		elif event.pressed and (not event.echo or event.keycode in [KEY_UP,KEY_DOWN]):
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
	var on_top: bool = top.get_parent().get_rect().has_point(pos)
	var i := orbit.hit(pos)
	var p := orbit.pixel(i,pos) if i >= 0 else Vector2.ZERO
	var editing: bool = i >= 0 and panels[i].native(p)
	# Nothing in Commit stays lit once the pointer has left.
	if event is InputEventMouseMotion and source.visible and (on_top or i != 2 or not editing):
		forward(2,event,Vector2(-1,-1))
	# Keys go to the message or the list of Commit until a click elsewhere.
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT and (on_top or i != 2 or not editing):
		source.release()
	if on_top:
		Input.set_default_cursor_shape(Input.CURSOR_ARROW)
		return
	if event is InputEventMouseMotion:
		orbit.point(pos)
		if i == 1 and panels[i].kind_at(p) == "Open in browser":
			browser_hint.position = Vector2(minf(pos.x+8,size.x-browser_hint.size.x-8),pos.y+18)
			browser_hint.show()
		if previous_hover >= 0 and previous_hover != i:
			panels[previous_hover].hover = -1
			panels[previous_hover].over = -1
			panels[previous_hover].redraw()
		previous_hover = i
		if i >= 0:
			panels[i].hover = panels[i].row_at(p)
			panels[i].over = panels[i].picker_at(p)
			panels[i].redraw()
		# Show what a drag would do: turn the view or pick up a panel.
		Input.set_default_cursor_shape(Input.CURSOR_MOVE if i < 0 else Input.CURSOR_POINTING_HAND if panels[i].over >= 0 or panels[i].step_at(p) or panels[i].switch_at(p) or panels[i].tree_at(p) != "" or panels[i].kind_at(p) != "" else Input.CURSOR_DRAG if p.y < panels[i].TOP else Input.CURSOR_ARROW)
		if editing:
			forward(i,event,p)
		return
	# Over the header of a panel with controls, the wheel goes to them too.
	var below := p if editing or i < 0 else Vector2(p.x,panels[i].size.y/2)
	var scrolls: bool = i >= 0 and panels[i].native(below)
	if event is InputEventPanGesture:
		if scrolls:
			var copy = event.duplicate()
			copy.position = below
			panels[i].get_viewport().push_input(copy,true)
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
		elif i == 1 and (panels[i].editor.visible or panels[i].preview.visible) and event.is_command_or_control_pressed():
			var panel = panels[i]
			var previous := roundi(panel.text_size)
			# Accumulate fractional ticks from high-resolution wheels.
			panel.text_size = clampf(panel.text_size-direction*event.factor,8,40)
			if roundi(panel.text_size) != previous:
				var spot = spotted()
				panel.apply_text_size()
				put_back(spot)
			get_viewport().set_input_as_handled()
		elif scrolls:
			forward(i,event,below)
		else:
			var step = direction*76*event.factor
			if orbit.reduced:
				panels[i].scroll(step)
			else:
				panels[i].glide(step)
		return
	if button_id not in [MOUSE_BUTTON_LEFT,MOUSE_BUTTON_RIGHT,MOUSE_BUTTON_MIDDLE]:
		return
	# The first click may have moved the panel away. The second is still meant for it.
	var facing := titled
	titled = NONE
	if event.double_click and button_id == MOUSE_BUTTON_LEFT and facing != NONE:
		if facing == -1:
			shrink()
		elif facing != HERE:
			var filling: bool = not orbit.target.fill
			expand(facing)
			# Going back skips the view that the first click opened.
			if filling:
				restore = titled_from
		return
	var kind := "turn"
	if button_id in [MOUSE_BUTTON_MIDDLE,MOUSE_BUTTON_RIGHT]:
		kind = "pan"
	elif button_id == MOUSE_BUTTON_LEFT and i >= 0:
		if editing:
			if i == 2 and source.press(event,p):
				return
			kind = "editor"
			forward(i,event,p)
		elif p.x > panels[i].size.x-15 and p.y >= panels[i].TOP and panels[i].limit() > 0:
			kind = "scroll"
		else:
			kind = "click"
	gesture = {"kind":kind,"origin":pos,"panel":i,"local":p,"last":p,"button":button_id,
		"turn":orbit.target.turn,"view":orbit.target,"double":event.double_click,"moved":false,"interrupted":kind not in ["turn","pan"] and orbit.travelling()}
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
				if g.kind == "swap":
					g.order = orbit.place
					g.sizes = range(3).map(func(slot): return orbit.size_at(slot,orbit.target))
				else:
					Input.set_default_cursor_shape(Input.CURSOR_MOVE)
		if g.kind == "turn" and g.moved:
			var turned = orbit.target.duplicate()
			turned.turn = (g.turn-delta*0.004).clamp(-orbit.TURN,orbit.TURN)
			orbit.held = true
			orbit.steer(turned)
		elif g.kind == "pan" and g.moved:
			Input.set_default_cursor_shape(Input.CURSOR_MOVE)
			orbit.held = true
			orbit.steer(orbit.pan(g.view,-delta))
		elif g.kind == "swap":
			orbit.lift(i,g.origin,event.position,g.order,g.sizes)
		elif g.kind == "scroll":
			var panel = panels[i]
			var height = panel.size.y-panel.TOP-12
			var thumb = maxf(32,height*height/(panel.rows.size()*panel.ROW))
			panel.scroll((orbit.pixel(i,event.position).y-panel.TOP-thumb/2)/(height-thumb)*panel.limit()-panel.offset)
		elif g.kind == "editor":
			g.last = orbit.pixel(i,event.position)
			forward(i,event,g.last)
	elif event is InputEventMouseButton and event.button_index == g.button and not event.pressed:
		gesture = {}
		if g.interrupted and not event.canceled and g.kind in ["click","editor","scroll"]:
			# Hold projection during capture. A row action can supersede this focus.
			face(i)
		if event.canceled:
			gesture = g
			cancel()
		elif g.kind == "editor":
			forward(i,event,orbit.pixel(i,event.position))
		elif g.kind == "turn":
			orbit.held = false
			if g.moved:
				orbit.go(orbit.target)
			elif g.double and i < 0:
				focus(-1)
			else:
				orbit.go(orbit.target)
		elif g.kind == "pan":
			if g.moved:
				orbit.held = false
				orbit.go(orbit.target)
			elif g.button == MOUSE_BUTTON_RIGHT:
				menu()
		elif g.kind == "swap":
			orbit.drop(orbit.swap_order(i,event.position,g.order,g.sizes))
			# Keep looking at the same place. Following the panel would hide the swap.
			var faced: int = orbit.target.panel
			var here: int = orbit.at_place(g.order[faced]) if faced >= 0 else faced
			orbit.go(orbit.target if here == faced else orbit.view(here))
		elif not g.moved and g.kind == "click":
			activate(i,g.local,g.double)
