# Exercise live switches through the actual menu and a disposable preference.
extends SceneTree

const Workspace = preload("res://workspace.gd")
const Themes = preload("res://theme_engine.gd")
var w = Workspace.new()
var failures := 0

func _initialize():
	call_deferred("run")

func check(value, reason):
	if not value:
		failures += 1
		push_error(reason)

func press(caption: String):
	for option in w.dialog.find_children("*","Button",true,false):
		if option is Button and caption in option.text:
			option.pressed.emit()
			return
	check(false,"Missing option "+caption)

func switch_to(title: String):
	w.menu()
	press("Theme")
	if title == Themes.ORIGINAL:
		press(title)
	else:
		w.apply_theme(title,{"editor.background":"#fff"})
	check(w.themes.current == title and not w.dialog.visible,"Switched to "+title)

func run():
	root.size = Vector2i(1280,800)
	var temp := FileAccess.create_temp(FileAccess.WRITE,"gitpal-ui","json",true)
	var path := temp.get_path_absolute()
	temp.close()
	w.themes.restore(path)
	root.add_child(w)
	w.orbit.reduced = true
	var d = w.data
	d.trees = [{"current":true,"name":"root","branch":"main","path":"root"}]
	w.snapshot.branches = ["main","topic"]
	var panel = w.panels[1]
	var before = w.orbit.target.duplicate()
	var original := w.themes.palette as Dictionary
	w.source.switch(true)
	w.source.message.text = "Keep this draft"
	panel.set_viewer_font("",16)
	d.receive(d.request(d.entry("note.txt","Diff")),"@@ review\n-old\n+new\n context\n".repeat(50))
	panel.refresh()
	await process_frame
	panel.editor.select(42,1,42,3)
	panel.editor.scroll_vertical = 35
	await process_frame
	var spot = w.spotted()
	switch_to("Day")
	await process_frame
	check(panel.editor.get_selected_text() == "ne" and w.spotted().scroll == spot.scroll,"Editor state")
	check(panel.editor.get_line_background_color(42) == w.palette.DIFF_LINE_BACKGROUNDS["+"],"Diff recolored")
	check(panel.editor.get_theme_color("font_color") == w.palette.EDITOR_FOREGROUND,"Diff context")
	check(w.source.message.text == "Keep this draft" and w.source.message.get_theme_color("font_color") == w.palette.FOREGROUND,"Commit state")
	check(w.orbit.target == before and panel.text_size == 16,"Navigation and zoom")
	for i in 2:
		w.history_picker(i)
		check(w.history_menu.card.get_theme_stylebox("panel").bg_color == w.palette.MENU_BACKGROUND,"Menu surface")
		check(w.history_menu.accent == (w.palette.BRANCH_ACCENT if i == 0 else w.palette.WORKTREE_ACCENT),"Picker accents")
		var tree: Tree = w.history_menu.list
		for state in ["hovered","hovered_selected","selected"]:
			var fill: Color = tree.get_theme_stylebox(state).bg_color
			var ink := tree.get_theme_color("font_"+state+"_color")
			check(Themes.contrast(ink,w.palette.MENU_BACKGROUND.blend(fill)) >= 4.5,"Rendered Tree colors "+state)
		w.close_history_menu()
	w.menu()
	press("Theme")
	press("Cancel")
	check(w.themes.current == "Day","Cancel")
	w.queue_free()
	await process_frame
	w = Workspace.new()
	w.themes.restore(path)
	root.add_child(w)
	check(w.themes.current == "Day" and w.source.palette == w.palette,"Restart")
	panel = w.panels[1]
	d = w.data
	var part = "[color=descriptionForeground]A [color=textLink.foreground]link[/color] here[/color]\n\n".repeat(80)
	d.receive(d.request(d.entry("doc.md","File")),"Sample",false,[part])
	panel.refresh()
	await process_frame
	var preview: RichTextLabel = panel.preview
	preview.select_all()
	preview.get_v_scroll_bar().value = 150
	await process_frame
	var text := w.selected_text()
	var scroll := preview.get_v_scroll_bar().value
	var selection := Vector2i(preview.get_selection_from(),preview.get_selection_to())
	check(scroll > 0 and "A link here" in text,"Scrolled selection")
	for title in [Themes.ORIGINAL,"Day",Themes.ORIGINAL]:
		switch_to(title)
		await process_frame
		check(w.selected_text() == text and Vector2i(preview.get_selection_from(),preview.get_selection_to()) == selection,"Markdown selection")
		check(is_equal_approx(preview.get_v_scroll_bar().value,scroll),"Preview scroll")
		check(not preview.is_processing_internal(),"No animated markup")
	check(w.palette == original and panel.tone.palette == original,"Reset")
	# The live menu can show both selection and fetch error actions.
	root.size = Vector2i(560,360)
	d.live = true
	w.snapshot.root = "fixture"
	w.fetch_error = "offline"
	w.menu()
	check(w.dialog.size.y <= root.size.y,"All menu actions fit the minimum window")
	d.live = false
	check(w.apply_theme("Test",{"editor.background":"#fff","foreground":"#444"}),"Apply named palette")
	var restored := Themes.new()
	restored.restore(path)
	check(restored.current == "Test" and restored.palette == w.palette,"Named choice persisted")
	w.themes.path = path.path_join("missing")
	check(not w.apply_theme(Themes.ORIGINAL) and w.dialog.visible and w.themes.current == "Test","Visible save error")
	DirAccess.remove_absolute(path)
	print("Workspace theme failures: ",failures)
	quit(1 if failures else 0)
