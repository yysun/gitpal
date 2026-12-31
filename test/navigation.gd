# Godot 4.8 rendered integration checks. Run with --path app --script ../test/navigation.gd.
extends SceneTree

var w = preload("res://workspace.gd").new()
var o = w.orbit
var d = w.data
var checks := 0

func _initialize():
	call_deferred("run")

func check(value, reason):
	checks += 1
	if not value:
		push_error(reason)
		quit(1)
		assert(false,reason)

func key(code, ctrl := false, alt := false):
	var e = InputEventKey.new()
	e.keycode = code
	e.pressed = true
	if OS.get_name() == "macOS":
		e.meta_pressed = ctrl
	else:
		e.ctrl_pressed = ctrl
	e.alt_pressed = alt
	root.push_input(e,true)

func mouse(pos, id := 1, down := true, double := false, alt := false):
	var e = InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = id
	e.pressed = down
	e.button_mask = (1 << (id-1)) if down else 0
	e.double_click = double
	e.alt_pressed = alt
	root.push_input(e,true)

func click(pos, double := false, id := 1):
	mouse(pos,id,true,double)
	mouse(pos,id,false)

func move(pos,mask := 1):
	var e = InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = mask
	root.push_input(e,true)

func at(i,x,y):
	return o.screen(i,Vector2(x,y))

func bounds(i):
	for corner in [Vector2.ZERO, Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
		var p = o.screen(i,corner*o.SIZES[i])
		check(Rect2(0,58,w.size.x,w.size.y-116).has_point(p),"corner outside "+str(p))

func framed(i):
	check(o.stable.panel == i and not o.moving,"focus "+str(i))
	check(o.camera.basis.z.is_equal_approx(o.surfaces[i].basis.z),"square")
	check(o.screen(i,o.SIZES[i]/2).distance_to(w.size/2)<1,"center")
	bounds(i)

func sizes():
	for dim in [Vector2i(1440,900),Vector2i(1000,650),Vector2i(1440,700),Vector2i(560,360)]:
		root.size = dim
		for frame in 3:
			await process_frame
		for i in 3:
			bounds(i)
		var scales = [o.view(-1),o.view(1),o.view(1,1,Vector2(0.5,0.5),true)].map(func(state): return o.resolve(state).y)
		check(scales[0] < scales[1] and scales[1] < scales[2],"overview, focus, fill at "+str(dim))
	var panel = w.panels[1]
	check(panel.row_at(Vector2(100,panel.TOP+18*panel.ROW-1)) == 17,"eighteen rows")

func run():
	root.size = Vector2i(1000,650)
	root.add_child(w)
	for frame in 20:
		await process_frame
	check(d.mode == "Graph" and d.head == d.revision and o.stable.panel == -1,"launch")
	var corners := []
	for i in 3:
		bounds(i)
		corners.append(at(i,0,0))
	key(KEY_1)
	check(o.moving,"animated")
	o._process(0.05)
	key(KEY_3)
	await create_timer(0.3).timeout

	framed(2)
	key(KEY_0)
	o.finish()
	key(KEY_3)
	o._process(0.025)
	click(at(1,100,180))
	await create_timer(0.26).timeout
	check(d.revision == 2,"moving click")
	framed(1)
	key(KEY_0)
	o.finish()
	w.toggle_motion()
	for cycle in 100:
		for i in 3:
			key(KEY_1+i)
			framed(i)
		key(KEY_0)
		for i in 3:
			check(corners[i].distance_to(at(i,0,0))<1,"drift")
	for i in 3:
		click(at(i,140,26),true)
		framed(i)
		key(KEY_0)
	key(KEY_LEFT)
	key(KEY_LEFT)
	framed(0)
	for i in 3:
		key(KEY_RIGHT)
	framed(2)
	key(KEY_0)
	click(w.bottom.get_child(2).get_global_rect().get_center())
	framed(0)
	key(KEY_0)
	var bg = Vector2(460,88)
	mouse(bg,4)
	check(o.stable.zoom>1,"background wheel")
	key(KEY_0)
	var point = at(0,115,330)
	mouse(point,4,true,false,true)
	check(o.stable.panel == 0 and Rect2(Vector2.ZERO,w.size).has_point(at(0,115,330)),"zoom to side")
	var pinch = InputEventMagnifyGesture.new()
	pinch.position = w.size/2
	pinch.factor = 8
	root.push_input(pinch,true)
	check(o.stable.zoom==2.4,"pinch clamp")
	var prior = o.pose
	key(KEY_F)
	check(o.stable.fill,"fill")
	key(KEY_F)
	check(o.pose==prior,"restore zoom")
	key(KEY_0)
	mouse(bg)
	move(bg+Vector2(390,70))
	check(o.camera.rotation.x>0,"temporary tilt")
	mouse(bg,1,false)
	framed(0)
	mouse(w.size/2,2)
	move(Vector2(0,200),2)
	mouse(Vector2(0,200),2,false)
	check(not w.dialog.visible and d.mode=="Graph","right drag")
	framed(2)
	click(w.size/2,false,2)
	check(w.dialog.visible,"context")
	key(KEY_ESCAPE)
	key(KEY_0)
	for action in 4:
		mouse(bg)
		move(bg+Vector2(350,10))
		match action:
			0: key(KEY_ESCAPE)
			1: root.focus_exited.emit()
			2: move(bg,0)
			3: root.dpi_changed.emit()
		mouse(bg,1,false)
		check(o.pose==o.resolve(o.view(-1)) and w.gesture.is_empty(),"cancel "+str(action))
	mouse(bg)
	move(bg+Vector2(350,10))
	root.size = Vector2i(1160,760)
	await process_frame
	await process_frame
	mouse(bg,1,false)
	check(o.stable.panel==-1,"resize cancel")
	click(at(1,90,148))
	check(d.revision==1,"resize row")
	click(at(0,290,25))
	framed(0)
	key(KEY_0)
	var graph = w.panels[1]
	mouse(at(1,160,120),4)
	check(graph.offset==0 and o.stable.panel==-1,"wheel boundary")
	var pan = InputEventPanGesture.new()
	pan.position = at(1,160,120)
	pan.delta = Vector2(0,1)
	root.push_input(pan,true)
	check(graph.offset>0 and o.stable.panel==-1,"pan")
	mouse(at(1,710,108))
	move(at(2,110,480))
	mouse(at(2,110,480),1,false)
	check(graph.offset>1000 and o.stable.panel==-1,"scrollbar")
	key(KEY_K,true)
	check(w.dialog.visible and w.query.has_focus(),"search")
	w.query.text = "merge"
	w.find_matches("merge")
	key(KEY_3)
	key(KEY_F)
	key(KEY_ESCAPE)
	check(not w.dialog.visible and o.stable.panel==-1,"dialog priority")
	click(at(0,60,300))
	check(w.panels[0].expanded.has("test"),"folder")
	click(at(0,80,332))
	check(d.mode=="File" and d.file.begins_with("test/"),"open file")
	framed(1)
	key(KEY_LEFT,false,true)
	key(KEY_0)
	graph.scroll(53*graph.ROW-graph.offset)
	click(at(1,120,graph.TOP+9*graph.ROW+14))
	check(d.revision==62 and d.mode=="Graph" and w.panels[2].rows[0]==d.files()[2],"merge changes")
	key(KEY_3)
	click(at(2,110,110))
	check(d.mode=="Diff","diff")
	framed(1)
	# Both side panels remain partly visible at this aspect ratio.
	var other = at(2,35,150)
	check(Rect2(Vector2.ZERO,w.size).has_point(other),"accessible change")
	click(other)
	check(d.file==d.changes()[1] and w.back.size()==1,"change diff")
	for i in 3:
		await process_frame
	var editor = graph.editor
	mouse(at(1,120,210),5)
	await process_frame
	check(editor.scroll_vertical>0,"editor wheel")
	mouse(at(1,40,135))
	move(at(2,10,215))
	mouse(at(2,10,215),1,false)
	check(editor.has_selection(),"cross-edge selection")
	var selected = editor.get_selected_text()
	var scroll = editor.scroll_vertical
	var body = editor.text
	key(KEY_F)
	w.arrival()
	check(o.stable.fill and w.jump.text.contains("New") and editor.text==body,"arrival")
	check(editor.scroll_vertical==scroll and editor.get_selected_text()==selected,"reading state")
	w.toggle_motion()
	key(KEY_F)
	key(KEY_ESCAPE)
	check(o.stable.fill and not o.moving,"cancel restore")
	w.toggle_motion()
	key(KEY_ESCAPE)
	framed(1)
	key(KEY_ESCAPE)
	key(KEY_ESCAPE)
	check(o.stable.panel==-1 and d.mode=="Diff","escape keeps diff")
	key(KEY_K,true)
	check(w.query.text=="merge" and w.results.item_count>0,"search retained")
	key(KEY_ESCAPE)
	key(KEY_LEFT,false,true)
	check(d.mode=="Graph" and d.revision==62 and graph.rows.find(62)*graph.ROW-graph.offset==9*graph.ROW,"merge anchored")
	w.head()
	check(graph.offset==0 and d.revision==d.head,"HEAD")
	framed(1)
	var old = d.request("README.md","File")
	w.switch_tree()
	d.receive(old,"stale")
	check(d.file=="" and d.lines!="stale" and w.back.is_empty(),"old worktree")
	old = d.request("README.md","Diff")
	d.select(4)
	d.receive(old,"stale")
	check(d.lines!="stale","old revision")
	old = d.request("README.md","File")
	w.open("src/preview.gd","File")
	d.receive(old,"stale")
	check(d.lines!="stale","old file")
	w.remove_file()
	check(editor.text.contains("Missing file") and editor.text.contains("preview.gd"),"missing")
	w.head()
	check(d.mode=="Graph","recover")
	w.toggle_motion()
	key(KEY_3)
	root.remove_child(w)
	w.free()
	w = preload("res://workspace.gd").new()
	root.add_child(w)
	o = w.orbit
	check(w.orbit.stable.panel==-1 and w.gesture.is_empty() and w.data.mode=="Graph","restart")
	root.size = Vector2i(560,360)
	for frame in 8:
		await process_frame
	for i in 3:
		bounds(i)
	check(w.bottom.get_parent().size.x <= w.size.x,"narrow controls")
	await sizes()
	print("PASS ",checks," checks")
	quit()
