# Drive projected controls and check cross-window preference boundaries.
extends SceneTree

const Workspace = preload("res://workspace.gd")
const Session = preload("res://session.gd")
var args := OS.get_cmdline_user_args()
var folder := args[2].replace("\\","/")
var failures := 0

func _initialize():
	call_deferred("run")

func check(ok, why):
	if not ok:
		push_error(why)
		failures += 1

func window(id):
	var w = Workspace.new()
	w.appearance.restore(folder)
	w.snapshot.node = args[0]
	w.snapshot.helper = args[1]
	root.add_child(w)
	w.snapshot.root = folder.path_join(id)
	return w

func action(parent, text):
	for b in parent.find_children("*","Button",true,false):
		if text in b.text:
			return b
	check(false,"Missing "+text)

func tap(w, target):
	var local = target.get_global_rect().get_center()-Vector2(w.settings.size_2d_override)/2
	var pt = w.settings.plane.to_global(Vector3(local.x,-local.y,0)*w.settings.unit)
	var v = w.orbit.camera.to_local(pt)
	var event := InputEventMouseButton.new()
	event.button_index = MOUSE_BUTTON_LEFT
	event.position = w.orbit.center()+Vector2(v.x,-v.y)*w.orbit.RADIUS*w.orbit.pose.y/-v.z
	event.pressed = true
	root.push_input(event,true)
	event.pressed = false
	root.push_input(event,true)

func frames():
	for i in 4:
		await process_frame

func font(w, amount):
	w.viewer_font()
	w.options.get_child(-2).get_line_edit().text = str(amount)
	action(w.options,"Apply").pressed.emit()

func run():
	root.size = Vector2i(560,360)
	var a = window("a")
	a.data.live = true
	a.menu()
	a.data.live = false
	await frames()
	check(a.settings.plane.visible and a.dialog.visible,"Visible settings")
	a.settings.scroll.scroll_vertical = 999
	await frames()
	var last = action(a.options,"Claude Code")
	check(a.settings.scroll.get_global_rect().has_point(last.get_global_rect().get_center()),"Last action reachable")
	tap(a,action(a.settings.nav,"File viewer font"))
	await frames()
	check(a.settings.heading.text == "File viewer font","Projected sidebar")
	a.options.get_child(-2).value = 28
	action(a.options,"Cancel").pressed.emit()
	check(a.panels[1].text_size != 28,"Font cancel")
	a.theme_menu()
	while a.theme_scan.is_started():
		await process_frame
	await frames()
	tap(a,action(a.settings.nav,"Background"))
	await frames()
	check(a.theme_picker == null and a.settings.heading.text == "Background","Leave Theme")
	action(a.options,"Alpine").pressed.emit()
	check(a.backdrop.texture == a.appearance.ALPINE,"Alpine")
	a.pick_background()
	var picker = a.get_child(-1)
	picker.hide()
	picker.canceled.emit()
	check(a.appearance.name == "Alpine","Cancel image")
	var file := folder.path_join("custom.png")
	var image := Image.create(16,12,false,Image.FORMAT_RGB8)
	image.fill(Color.RED)
	check(image.save_png(file) == OK,"Fixture")
	var b = window("b")
	a.pick_background()
	picker = a.get_child(-1)
	picker.hide()
	picker.file_selected.emit(file)
	check(a.worker.is_started() and a.dialog == a.plain_dialog and a.noticed,"Modal image read")
	while a.worker.is_started():
		await process_frame
	if a.dialog == a.plain_dialog:
		push_error(a.options.get_child(-2).text)
	check(a.appearance.name == "Custom","Import")
	DirAccess.remove_absolute(file)
	b.menu()
	action(b.settings.nav,"Reduced motion").pressed.emit()
	font(a,17)
	font(b,21)
	a.data.live = true
	a.menu()
	action(a.options,"Auto-fetch").pressed.emit()
	a.data.live = false
	for w in [a,b]:
		var session := Session.new()
		session.path = w.snapshot.root+".cfg"
		session.save(w)
		w.queue_free()
	await process_frame
	a = window("a")
	b = window("b")
	for w in [a,b]:
		Session.new().restore(w,w.snapshot.root+".cfg")
		check(w.appearance.name == "Custom" and w.orbit.reduced,"Independent global saves")
		check(w.backdrop.texture.get_size() == Vector2(16,12),"Local copy")
		check(w.auto_fetch == (w == b) and w.panels[1].text_size == (17 if w == a else 21),"Per-folder settings")
	b.toggle_motion()
	a.background_menu()
	action(a.options,"Solid").pressed.emit()
	await frames()
	var c = window("c")
	check(not c.orbit.reduced and c.appearance.name == "Solid","Last selection after delayed load")
	c.apply_theme("Paper",{"editor.background":"#fff"})
	check(c.backdrop.texture.get_size() == Vector2.ONE,"Solid follows palette")
	c.choose_background("Earth")
	check(c.backdrop.texture == c.appearance.EARTH,"Earth")
	c.appearance.folder = folder.path_join("missing")
	c.choose_background("Alpine")
	check(c.appearance.name == "Earth" and c.dialog == c.plain_dialog,"Failed save")
	var broken := FileAccess.open(folder.path_join("background"),FileAccess.WRITE)
	broken.store_string("broken image")
	broken.close()
	c.appearance.restore(folder)
	check(c.appearance.name == "Earth","Damaged preference")
	if failures == 0:
		print("Settings passed")
	quit(failures)
