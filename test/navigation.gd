# Godot 4.8 rendered integration checks. Run with --path app --script ../test/navigation.gd.
extends SceneTree

var w = preload("res://workspace.gd").new()
var o = w.orbit
var d = w.data
var checks := 0
# Pass "retina" to repeat every check with doubled pixels.
var density := 2 if "retina" in OS.get_cmdline_user_args() else 1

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

func mouse(pos, id := 1, down := true, double := false, alt := false, ctrl := false):
	var e = InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = id
	e.pressed = down
	e.button_mask = (1 << (id-1)) if down else 0
	e.double_click = double
	e.alt_pressed = alt
	e.meta_pressed = ctrl and OS.get_name() == "macOS"
	e.ctrl_pressed = ctrl and OS.get_name() != "macOS"
	root.push_input(e,true)

func click(pos, double := false, id := 1):
	mouse(pos,id)
	mouse(pos,id,false)
	if double:
		again(pos,id)

# Only the second press of a double-click is marked as one.
func again(pos, id := 1):
	mouse(pos,id,true,true)
	mouse(pos,id,false)

func move(pos,mask := 1):
	var e = InputEventMouseMotion.new()
	e.position = pos
	e.global_position = pos
	e.button_mask = mask
	root.push_input(e,true)

# The middle of a row while its list is at the top.
func row(i,x,n):
	return at(i,x,w.panels[i].TOP+(n+0.5)*w.panels[i].ROW)

func at(i,x,y):
	return o.screen(i,Vector2(x,y))

func bounds(i):
	for corner in [Vector2.ZERO, Vector2.RIGHT,Vector2.DOWN,Vector2.ONE]:
		var p = o.screen(i,corner*o.shown(i))
		check(Rect2(0,58,w.size.x,w.size.y-60).has_point(p),"corner outside "+str(p))

func framed(i):
	check(o.stable.panel == i and not o.moving,"focus "+str(i))
	check(o.camera.basis.z.is_equal_approx(o.surfaces[i].basis.z),"square")
	check(o.screen(i,o.shown(i)/2).distance_to(o.center())<1,"center")
	bounds(i)

func seen(x):
	var found := []
	for y in range(64,int(w.size.y),80):
		found.append(o.hit(Vector2(x,y)))
	return found

# The panel takes the width of the window.
func filled(i):
	framed(i)
	check(o.stable.fill,"fill "+str(i))
	var left = o.screen(i,Vector2.ZERO).x
	var right = o.screen(i,o.shown(i)).x
	check(left < 20 and right > w.size.x-20,"full width %s to %s of %s" % [left,right,w.size.x])

# Check visibility once per panel and window size.
func neighbors(i):
	for x in range(1,int(w.size.x),40):
		check(seen(x).all(func(j): return j in [i,-1]),"neighbors wait outside the window")
	var others := []
	for amount in [0.4,-0.4]:
		o.apply(o.pose,Vector2(amount,0))
		for x in range(1,int(w.size.x),40):
			for j in seen(x):
				if j not in [i,-1] and j not in others:
					others.append(j)
	o.apply(o.pose,o.stable.turn)
	check(others.size() == 2,"turning shows both neighbors, not only "+str(others))

func snap():
	o.finish()
	o.land(1)

func sizes():
	for dim in [Vector2i(1440,900),Vector2i(1000,650),Vector2i(1440,700),Vector2i(560,360)]:
		root.size = dim*density
		for frame in 3:
			await process_frame
		for i in 3:
			bounds(i)
		o.drop([1,0,2])
		for i in 3:
			bounds(i)
		o.drop([0,1,2])
		var panel = w.panels[1]
		if dim.y == 900:
			check(panel.row_at(Vector2(100,panel.TOP+32*panel.ROW-1)) == 31,"thirty-two rows")
		check(o.screen(1,o.pixel(1,Vector2(300,300))).distance_to(Vector2(300,300)) < 0.01,"pixels round trip")
		check(o.camera.unproject_position(o.surfaces[0].position).distance_to(at(0,o.shown(0).x/2,o.shown(0).y/2)) < 0.5,"pointer matches the picture")
		var scales = [o.view(-1),o.view(1),o.view(1,1,Vector2(0.5,0.5),true)].map(func(state): return o.resolve(state).y)
		check(scales[0] < scales[1] and scales[1] <= scales[2],"overview, focus, fill at "+str(dim))
		for i in 3:
			w.focus(i)
			snap()
			key(KEY_F)
			snap()
			filled(i)
			neighbors(i)
			key(KEY_F)
			snap()
			check(o.stable.panel == i and not o.stable.fill,"F returns to focus")
		w.focus(-1)
		snap()

func sky():
	for x in range(5,int(w.size.x),15):
		for y in [70,w.size.y-75]:
			if o.hit(Vector2(x,y)) < 0:
				return Vector2(x,y)
	check(false,"no background visible")

# Every step of a move stays close to the last, even when it is redirected.
func smooth():
	var last = o.turn.x
	var pace := 0.0
	var spot = sky()
	mouse(spot)
	for i in 60:
		if i < 20:
			move(spot+Vector2(i*6,0))
		elif i == 20:
			mouse(spot+Vector2(114,0),1,false)
			check(absf(o.turn.x-o.target.turn.x) > 0.01,"a turn glides after release")
		o._process(1/60.0)
		var now = o.turn.x-last
		check(absf(now-pace) < 0.012,"no jerk in frame "+str(i))
		pace = now
		last = o.turn.x
	check(is_equal_approx(o.stable.turn.x,-0.456) and not o.moving,"the turn comes to rest")
	spot = sky()
	mouse(spot)
	move(spot+Vector2(200,0))
	o._process(0.034)
	key(KEY_ESCAPE)
	check(is_equal_approx(o.turn.x,-0.456),"escape returns to the view before the drag")
	mouse(spot+Vector2(200,0),1,false)
	key(KEY_ESCAPE)
	o.finish()
	mouse(at(1,160,200),5)
	var panel = w.panels[1]
	check(panel.offset == 0 and panel.wanted == 76,"wheel eases")
	for i in 60:
		panel._process(1/60.0)
	check(panel.offset == 76 and not panel.is_processing(),"wheel arrives")
	panel.scroll(-76)

func title(i):
	return at(i,60,30)

func rest():
	for i in 90:
		o._process(1/60.0)

func graph_to(n):
	w.panels[1].scroll(n*w.panels[1].ROW-w.panels[1].offset)

# Sequences that once went wrong around full width.
func mixed():
	for k in [KEY_F,KEY_2,KEY_0]:
		w.focus(-1)
		rest()
		var from = sky()
		mouse(from)
		move(from+Vector2(60,0))
		key(k)
		rest()
		check(not o.moving and not o.held,"a key during a turn comes to rest")
		check(o.stable.fill == (k == KEY_F) and o.stable.panel == (-1 if k == KEY_0 else 1),"the key still decides")
		mouse(from+Vector2(60,0),1,false)
		rest()
		check(not o.moving and o.stable == o.target,"letting go changes nothing")
	var g = w.panels[1]
	for go in [func(): w.expand(1),func(): w.focus(1)]:
		w.focus(-1)
		rest()
		graph_to(0)
		var last = g.row_at(Vector2(200,g.size.y-13))-1
		click(row(1,200,last))
		go.call()
		rest()
		var bottom = g.TOP+(last+1)*g.ROW-g.offset
		check(d.revision == g.rows[last] and g.offset > 0 and bottom <= g.size.y-11,"the selected commit stays in view")
		w.focus(-1)
		rest()
		graph_to(0)
		click(row(1,200,2))
		go.call()
		rest()
		check(g.offset == 0,"a visible selection moves nothing")
	# Files was put in the middle. Reading a file and going back leaves it there.
	w.focus(-1)
	o.drop([1,0,2])
	rest()
	w.expand(0)
	rest()
	click(row(0,150,1))
	rest()
	filled(1)
	check(o.place == [1,0,2],"opening keeps the order")
	click(at(1,40,73))
	rest()
	key(KEY_F)
	rest()
	check(o.place == [1,0,2] and o.stable.panel == -1,"leaving from Files keeps the order")
	for k in [KEY_F,KEY_ESCAPE]:
		o.drop([1,0,2])
		w.expand(0)
		rest()
		click(row(0,150,1))
		rest()
		key(k)
		rest()
		check(d.mode == "File" and w.panels[1].wide() and not o.stable.fill,"leaving on a file keeps it readable")
		key(KEY_0)
		w.head()
		w.focus(-1)
	# The file that is already open still leads back to the list.
	for i in [0,2]:
		d.select(d.head)
		w.refresh()
		o.drop([0,1,2])
		w.focus(-1)
		rest()
		click(row(i,150,1 if i == 0 else 0))
		rest()
		w.expand(i)
		rest()
		click(row(i,150,1 if i == 0 else 0))
		rest()
		filled(1)
		click(at(1,40,73))
		rest()
		filled(i)
	w.focus(-1)
	o.drop([0,1,2])
	graph_to(0)
	rest()

# Full width lasts while moving from panel to panel, until it is left on purpose.
func wide_mode():
	for start in [-1,0,2]:
		for i in [0,2]:
			for twice in [false,true]:
				w.data.select(w.data.revision)
				w.refresh()
				o.drop([0,1,2])
				w.focus(start)
				rest()
				w.expand(i)
				rest()
				filled(i)
				click(row(i,150,1 if i == 0 else 0),twice)
				rest()
				check(d.mode != "Graph","a row opens at full width")
				filled(1)
				click(at(1,40,73),twice)
				rest()
				check(d.mode == "Graph","Back at full width")
				filled(i)
				w.head()
				rest()
				filled(1)
				key(KEY_F)
				rest()
				check(not o.stable.fill and o.stable.panel == (-1 if start < 0 else 1),"leaving keeps the panel in view")
	# Graph, Changes, diff and back again, with the graph where it was.
	for twice in [false,true]:
		w.expand(1)
		rest()
		graph_to(10)
		click(row(1,200,3),twice)
		rest()
		check(d.revision == 13 and d.mode == "Graph","a commit opens Changes only")
		filled(2)
		w._process(0)
		check(w.panels[2].returns,"Changes offers Back")
		click(row(2,150,0))
		rest()
		check(d.mode == "Diff","diff from Changes")
		filled(1)
		if twice:
			key(KEY_LEFT,false,true)
			rest()
			filled(2)
			key(KEY_LEFT,false,true)
		else:
			click(at(1,40,73),true)
			rest()
			filled(2)
			click(at(2,40,73),true)
		rest()
		filled(1)
		check(d.mode == "Graph" and d.revision == 13 and w.panels[1].offset == 10*w.panels[1].ROW,"the graph is where it was")
		w.focus(-1)
		rest()
		click(row(1,200,2))
		rest()
		check(o.stable.panel == -1,"elsewhere a commit only selects")
		w._process(0)
		check(not w.panels[2].returns,"no Back beside the graph")
		graph_to(0)
	# Turn until a neighbor shows, then pick it.
	w.expand(1)
	rest()
	for amount in [0.4,-0.4]:
		var state = o.target.duplicate()
		state.turn = Vector2(amount,0)
		o.go(state)
		rest()
		for i in [0,2]:
			var p = at(i,60,26)
			if Rect2(Vector2(0,58),w.size-Vector2(0,58)).has_point(p) and o.hit(p) == i:
				click(p)
				rest()
				filled(i)
				check(o.place == [0,1,2],"a neighbor's title swaps nothing at full width")
				w.expand(1)
				rest()
				break
	w.focus(-1)
	rest()

# Runs with and without animation. Without it, the Viewer is already under the second press.
func titles():
	for i in [2,0,2,1]:
		click(title(i))
		rest()
		check(o.place == [0,1,2],"a title click swaps nothing")
		framed(i)
		w.focus(-1)
		rest()
	for wait in [0,6,20,90]:
		for i in [0,2]:
			var p = title(i)
			click(p)
			for n in wait:
				o._process(1/60.0)
			again(p)
			rest()
			check(o.place == [0,1,2] and o.stable.panel == i,"a double click stays with its panel")
			filled(i)
			p = title(i)
			click(p)
			for n in wait:
				o._process(1/60.0)
			check(o.target.fill,"one click on a filled title does nothing")
			again(p)
			rest()
			check(o.place == [0,1,2] and o.stable.panel == -1,"a double click goes back")
	var away = title(0)
	click(away)
	rest()
	mouse(away,1,true,true) # the second press of a double click, then a drag
	move(away+Vector2(300,0))
	mouse(away+Vector2(300,0),1,false)
	rest()
	check(o.place == [0,1,2] and w.gesture.is_empty(),"dragging the second press moves nothing")
	key(KEY_0)
	rest()
	click(title(2))
	rest()
	w.focus(-1)
	rest()
	click(sky(),true)
	check(o.stable.panel == -1 and o.place == [0,1,2],"clicks elsewhere are not redirected")
	# The pointer decides, not the panel that was faced before.
	o.drop([0,1,2])
	w.focus(1)
	rest()
	var edge = title(2)
	check(Rect2(Vector2.ZERO,w.size).has_point(edge) and o.hit(edge) == 2,"a neighbor's title shows beside the Viewer")
	click(edge)
	rest()
	check(o.place == [0,1,2] and o.stable.panel == 2,"a neighbor's title faces that neighbor")
	# The same holds while the view is still moving.
	w.focus(-1)
	rest()
	w.focus(1)
	o._process(0.03)
	click(title(2))
	rest()
	check(o.place == [0,1,2] and o.stable.panel == 2,"a title click during a move faces that panel")
	for y in [6,30,49]:
		for i in 3:
			o.drop([0,1,2])
			w.focus(i)
			rest()
			click(at(i,60,y),true)
			rest()
			filled(i)
			var order = o.place.duplicate()
			var held = at(i,200,y)
			mouse(held)
			move(held+Vector2(-120,0))
			mouse(held+Vector2(-120,0),1,false)
			rest()
			check(o.place == order and o.stable.fill,"a filled header swaps nothing")
			key(KEY_ESCAPE)
			rest()
			check(o.stable.panel == i and not o.stable.fill,"escape returns to the faced panel")
			key(KEY_F)
			rest()
			click(at(i,60,y),true)
			rest()
			check(o.stable.panel == i and not o.stable.fill,"a double click returns to the faced panel")
	for i in [0,2]:
		for wait in [0,6,20]:
			w.focus(-1)
			o.bring(i)
			rest()
			var spot = row(i,150,1 if i == 0 else 0)
			click(spot)
			check(d.mode != "Graph","row opens")
			for n in wait:
				o._process(1/60.0)
			again(spot)
			rest()
			check(o.place == [0,1,2] and o.stable.panel == 1 and not o.stable.fill,"double clicking a row ends at the Viewer")
			w.focus(-1)
			o.bring(i)
			rest()
			var link = at(1,40,73)
			click(link)
			for n in wait:
				o._process(1/60.0)
			again(link)
			rest()
			check(o.place == [0,1,2] and o.stable.panel == 1 and d.mode == "Graph","double clicking Back ends at the Viewer")
	w.focus(-1)
	rest()
	click(title(2))
	w.search()
	w.dialog.hide()
	again(w.size/2)
	check(not o.stable.fill,"a dialog ends the double click")
	w.open(d.changes()[0],"Diff")
	o.bring(0)
	w.focus(-1)
	rest()
	drop(at(1,140,40),at(0,300,300))
	w.previous()
	mouse(at(0,300,300),1,false)
	rest()
	check(o.place == [0,1,2] and o.stable.panel == 1,"Back during a drag still shows the Viewer")
	wide_mode()
	mixed()
	# Everything that shows content in the Viewer needs its wide position.
	for facing in [-1,2,1]:
		for act in ["change","file","head"]:
			o.bring(2)
			w.focus(facing)
			rest()
			match act:
				"change": w.open(d.changes()[0],"Diff")
				"file": w.open(d.files()[0],"File")
				"head": w.head()
			rest()
			check(o.place == [0,1,2] and o.stable.panel == 1 and w.panels[1].wide(),"content opens in the middle: "+act)
			framed(1)
			d.select(d.revision)
			w.refresh()
	o.drop([2,1,0])
	w.focus(-1)
	rest()
	w.open(d.changes()[0],"Diff")
	check(o.place == [2,1,0],"a dragged order stays while the Viewer is in the middle")
	o.bring(2)
	rest()
	w.previous()
	rest()
	check(o.place == [0,1,2] and d.mode == "Graph" and o.stable.panel == 1,"back also shows the Viewer")
	w.focus(-1)
	rest()

# Runs with and without animation. History and File share the center.
func centers():
	w.switch_tree()
	w.switch_tree()
	rest()
	for k in [KEY_4,KEY_5]:
		key(k)
		rest()
		check(d.mode == "Graph" and o.stable.panel == -1,"no such view")
	for n in 2:
		key(KEY_2)
		rest()
		w._process(0)
		check(d.mode == "Graph" and o.stable.panel == 1 and not w.panels[1].switchable(),"only History while no file is open")
	w.focus(-1)
	rest()
	var editor = w.panels[1].editor
	click(row(1,200,3))
	graph_to(2)
	click(row(2,110,0))
	rest()
	var files = d.changes()
	check(d.content.listed and d.content.label == d.hash_for(3),"a diff knows its commit")
	editor.scroll_vertical = 20
	editor.select(22,0,22,3)
	var kept = func(): return d.mode == "Diff" and d.file == files[0] and editor.visible and editor.scroll_vertical == 20 and editor.get_selected_text().length() == 3
	# [view before, panel that shows after]
	for from in [o.view(-1),o.view(1),o.view(0),o.view(2),o.view(1,1,Vector2(0.5,0.5),true),o.view(0,1,Vector2(0.5,0.5),true),o.view(2,1,Vector2(0.5,0.5),true)]:
		for order in [[0,1,2],[1,0,2],[2,1,0]]:
			o.drop(order.duplicate())
			o.go(from.duplicate())
			rest()
			for content in [false,true]:
				w.show_center(content)
				rest()
				check(o.stable.panel == (-1 if from.panel < 0 else 1) and o.stable.fill == from.fill,"showing a view keeps the framing")
				check(d.mode == ("Diff" if content else "Graph"),"the view shows")
				check(from.fill or o.place[1] == 1,"the view is in the middle")
				check(w.panels[1].title() == ("File" if content else "History"),"its header names the view")
			check(kept.call(),"the place in the file is kept")
			check(d.revision == 3 and w.panels[1].offset == 2*w.panels[1].ROW,"the place in the graph is kept")
			# By key: the first press faces the center as it is, the next ones switch it.
			o.drop(order.duplicate())
			o.go(from.duplicate())
			rest()
			if from.panel != 1:
				key(KEY_2)
				rest()
				check(o.stable.panel == 1 and not o.stable.fill and d.mode == "Diff","the first press faces it")
			for view in ["Graph","Diff"]:
				key(KEY_2)
				rest()
				check(d.mode == view and o.stable.panel == 1 and o.stable.fill == (from.fill and from.panel == 1),"the next press switches")
			check(kept.call(),"and keeps the place")
			w.focus(1)
			rest()
			framed(1)
	# By the header: the name of the other view in History, Back in File.
	for order in [[0,1,2],[1,0,2]]:
		w.show_center(true)
		o.drop(order.duplicate())
		w.focus(-1)
		rest()
		click(at(1,40,73))
		rest()
		check(d.mode == "Graph","Back shows History")
		w.focus(-1)
		o.drop(order.duplicate())
		rest()
		var spot = w.panels[1].switch_area().get_center()
		check(w.panels[1].switch_at(spot),"File is offered")
		click(at(1,spot.x,spot.y),true)
		rest()
		check(d.mode == "Diff" and o.stable.panel == -1 and not o.stable.fill,"a double click switches once")
	w.focus(-1)
	o.drop([0,1,2])
	# Reading the same file from full-width Changes leads back there.
	w.expand(2)
	rest()
	w.show_center(true)
	rest()
	key(KEY_LEFT,false,true)
	rest()
	filled(2)
	key(KEY_LEFT,false,true)
	rest()
	filled(1)
	check(d.mode == "Graph","then to History")
	key(KEY_2)
	rest()
	key(KEY_LEFT,false,true)
	rest()
	filled(1)
	check(d.mode == "Graph" and not d.content.is_empty(),"Back from File goes to History")
	w.focus(-1)
	rest()
	# Another commit does not change what is open.
	click(row(1,200,8))
	check(d.revision == 10 and d.file == files[0] and not d.follows(),"the file stays open")
	w.show_center(true)
	rest()
	check(kept.call() and d.content.label == d.hash_for(3),"it still names its commit")
	for n in [1,2,3,3]:
		key(KEY_BRACKETRIGHT)
		check(d.file == files[n] and editor.text.contains(files[n]) and editor.text.contains(d.hash_for(3)),"next "+str(n))
	check(editor.scroll_vertical == 0 and not editor.has_selection(),"another file starts at its top")
	check(d.revision == 10 and o.stable.panel == -1,"stepping moves nothing else")
	for n in [2,1,0,0]:
		key(KEY_BRACKETLEFT)
		check(d.file == files[n],"previous "+str(n))
	# Quick clicks on next arrive as double clicks.
	for order in [[0,1,2],[1,0,2]]:
		o.drop(order)
		rest()
		var panel = w.panels[1]
		var next = panel.step_area(1).get_center()
		check(panel.step_area(-1).position.x > 180 and panel.step_at(next) == 1,"steps fit")
		click(at(1,next.x,next.y),true)
		check(d.file == files[2] and o.stable.panel == -1,"two clicks step twice")
		click(at(1,next.x,next.y),true)
		check(d.file == files[3] and o.stable.panel == -1,"a click at the end does nothing")
		var before = panel.step_area(-1).get_center()
		click(at(1,before.x,before.y),true)
		click(at(1,before.x,before.y))
		check(d.file == files[0],"and back")
	o.drop([0,1,2])
	rest()
	var spot = sky()
	mouse(spot)
	move(spot+Vector2(60,0))
	key(KEY_BRACKETRIGHT)
	mouse(spot+Vector2(60,0),1,false)
	key(KEY_2)
	key(KEY_2)
	rest()
	check(d.mode == "Graph" and w.gesture.is_empty() and not o.moving,"keys during a turn")
	# A key while a press holds a moving panel lets it finish.
	for k in [KEY_2,KEY_BRACKETLEFT]:
		w.show_center(true)
		w.focus(-1)
		rest()
		key(KEY_2)
		for n in 4:
			o._process(1/60.0)
		mouse(at(1,300,300))
		key(k)
		mouse(at(1,300,300),1,false)
		rest()
		check(o.stable.panel == 1 and not o.moving and o.pose.is_equal_approx(o.resolve(o.target)),"a held move goes on")
	w.show_center(false)
	w.step(1)
	w.show_center(true)
	while d.file != files[1]:
		key(KEY_BRACKETRIGHT if files.find(d.file) < 1 else KEY_BRACKETLEFT)
	w.show_center(false)
	w.focus(-1)
	rest()
	# Up and Down walk the commits and keep the selected one in view.
	w.select_revision(0)
	graph_to(0)
	key(KEY_UP)
	check(d.revision == 0,"Up stops at the first commit")
	var graph = w.panels[1]
	for n in 50:
		key(KEY_DOWN)
		check(d.revision == n+1 and graph.sees(n+1),"Down "+str(n))
	check(graph.offset > 0 and o.stable.panel == -1 and d.file == files[1],"only the selection moves")
	graph_to(0)
	key(KEY_UP)
	check(d.revision == 49 and graph.sees(49),"back to the selection after scrolling away")
	for n in 60:
		key(KEY_DOWN)
	check(d.revision == 95,"Down stops at the last commit")
	w.expand(1)
	rest()
	key(KEY_UP)
	rest()
	filled(1)
	check(d.revision == 94,"full width stays on the graph")
	w.expand(2)
	rest()
	key(KEY_UP)
	check(d.revision == 94,"nothing moves out of sight")
	w.focus(-1)
	rest()
	w.show_center(true)
	key(KEY_UP)
	check(d.revision == 94,"nothing moves behind a file")
	w.show_center(false)
	rest()
	# The same path in another commit is another diff.
	key(KEY_BRACKETRIGHT)
	check(d.file == files[1] and d.mode == "Graph","no stepping in History")
	w.select_revision(2)
	w.open(files[1],"Diff",true)
	check(d.content.label == d.hash_for(2) and editor.text.contains(d.hash_for(2)) and d.follows(),"the same path in another commit")
	# Where it was opened from last decides.
	editor.scroll_vertical = 20
	w.open(files[1],"Diff")
	check(editor.scroll_vertical == 20 and d.beside(1) == "" and w.panels[1].step_at(w.panels[1].step_area(1).get_center()) == 0,"no steps without a list")
	key(KEY_BRACKETRIGHT)
	check(d.file == files[1],"next does nothing without a list")
	w.open(files[1],"Diff",true)
	check(editor.scroll_vertical == 20 and d.beside(1) != "","the list is back")
	# Text and diff of the same file, by key and by click.
	w.focus(1)
	rest()
	editor.set_line_as_first_visible(20)
	for order in [[0,1,2],[1,0,2]]:
		w.focus(-1)
		o.drop(order)
		rest()
		var panel = w.panels[1]
		var text = panel.kind_area("Text").get_center()
		var diff = panel.kind_area("Diff").get_center()
		check(panel.kind_area("Diff").end.x < panel.size.x-60,"toggle fits")
		click(at(1,diff.x,diff.y),true)
		check(d.mode == "Diff" and editor.get_first_visible_line() == 20 and o.stable.panel == -1,"the current one does nothing")
		click(at(1,text.x,text.y))
		check(d.mode == "File" and editor.text.begins_with("#") and editor.syntax_highlighter == null and range(editor.get_line_count()).all(func(i): return editor.get_line_background_color(i).a == 0) and d.content.label == d.hash_for(2),"text")
		key(KEY_SPACE)
		check(d.mode == "Diff" and editor.get_first_visible_line() == 20 and editor.syntax_highlighter != null,"diff again, in place")
	o.drop([0,1,2])
	rest()
	# Code scrolls sideways, while prose wraps at the panel edge.
	d.receive(d.request(d.entry("sample.gd","File")),"var value = 123 + ".repeat(60))
	w.refresh()
	var bar = editor.get_h_scroll_bar()
	check(editor.gutters_draw_line_numbers,"code shows line numbers")
	check(editor.get_line_wrap_count(0) == 0 and bar.max_value > bar.page,"long code lines scroll horizontally")
	editor.scroll_horizontal = 80
	var code_spot = w.spotted()
	editor.scroll_horizontal = 0
	w.put_back(code_spot)
	check(editor.scroll_horizontal == 80,"restore horizontal code position")
	d.receive(d.request(d.entry("sample.gd","Diff")),"@@ -1 +1 @@\n-old\n+new")
	w.refresh()
	check(not editor.gutters_draw_line_numbers,"diff rows are not source lines")
	d.receive(d.request(d.entry("LICENSE","File")),("\tword"+" and another word".repeat(20)+"\n").repeat(200))
	w.refresh()
	editor.set_line_as_first_visible(100)
	check(not editor.gutters_draw_line_numbers,"prose hides line numbers")
	check(editor.get_line_wrap_count(100) > 0 and editor.get_h_scroll_bar().max_value <= editor.size.x,"long lines wrap")
	for state in [o.view(1,1,Vector2(0.5,0.5),true),o.view(-1)]:
		var rows = editor.get_line_wrap_count(100)
		o.go(state)
		o.land(0.5)
		var width = editor.size.x
		rest()
		check(editor.size.x == width and width == w.panels[1].size.x-24,"wrapped once for the new width")
		check(editor.get_line_wrap_count(100) != rows and editor.get_first_visible_line() == 100,"the same line stays at the top")
	# A place found at one width is the same line at another, also in the middle of it.
	editor.set_line_as_first_visible(100,1)
	var found = w.spotted()
	o.go(o.view(1,1,Vector2(0.5,0.5),true))
	rest()
	editor.scroll_vertical = 0
	w.put_back(found)
	check(found.scroll == Vector2i(1,100) and editor.get_first_visible_line() == 100,"the place is a line")
	w.focus(-1)
	rest()
	w.open("LICENSE","File")
	key(KEY_SPACE)
	check(d.mode == "File" and not d.has_other(),"an unchanged file has no diff")
	w.open(files[1],"Diff",true)
	w.head()
	key(KEY_SPACE)
	check(d.mode == "Graph" and d.file == files[1],"HEAD keeps the file")
	w.select_revision(0)
	w.switch_tree()
	check(d.mode == "Graph" and d.content.is_empty() and editor.text == "","another worktree closes it")
	w.switch_tree()
	w.focus(-1)
	rest()

func leaning():
	move(Vector2(3,w.size.y/2),0)
	check(o.lean == Vector2.ZERO and o.lean_goal.x > 0.01,"lean eases in")
	for i in 120:
		o._process(1/60.0)
	check(o.lean == o.lean_goal and o.turn == Vector2.ZERO,"lean comes to rest")
	for i in 3:
		bounds(i)
	w.focus(1)
	for i in 120:
		o._process(1/60.0)
	move(Vector2(3,w.size.y/2),0)
	check(o.lean == Vector2.ZERO and o.lean_goal == Vector2.ZERO,"a panel being read stays still")
	framed(1)
	key(KEY_0)
	o.finish()
	move(w.size/2,0)

func drop(from, to):
	mouse(from)
	move(from.lerp(to,0.5))
	move(to)

# 0 also undoes swaps. Escape and R only move the camera.
func default_order():
	for order in [[1,0,2],[2,1,0],[1,2,0]]:
		for from in [func(): w.focus(-1),func(): w.focus(0),func(): w.expand(2)]:
			o.drop(order.duplicate())
			from.call()
			rest()
			key(KEY_R)
			rest()
			key(KEY_ESCAPE)
			rest()
			check(o.place == order,"R and escape keep the order")
			from.call()
			rest()
			key(KEY_0)
			rest()
			check(o.place == [0,1,2] and o.stable == o.view(-1),"0 restores the order and the overview")
			for i in 3:
				check(o.surfaces[i].transform.is_equal_approx(o.home(i)) and o.shown(i) == o.extent(i),"each panel returns to its position")
	# Pressing it while a header is dragged also ends at the default.
	o.drop([1,0,2])
	rest()
	mouse(title(0))
	move(title(2))
	key(KEY_0)
	rest()
	mouse(title(2),1,false)
	rest()
	check(o.place == [0,1,2] and w.gesture.is_empty(),"0 during a drag restores the order")

func swaps():
	# The release can land beyond the last motion event.
	var start = at(0,140,40)
	var middle = at(1,300,300)
	var right = at(2,150,300)
	drop(start,middle)
	mouse(right,1,false)
	check(o.place == [2,1,0],"release swaps with the final panel, leaving the middle alone")
	o.drop([0,1,2])
	var outside = Vector2(right.x,0)
	drop(start,outside)
	mouse(outside,1,false)
	check(o.place == [0,1,2],"dropping above a panel restores the original positions")
	var before = [0,1,2].map(func(i): return o.screen(i,o.shown(i)/2).x)
	var over = at(1,300,300)
	drop(at(0,140,40),over)
	check(o.place==[1,0,2] and w.panels[0].size==o.size_at(1,o.target) and w.panels[1].size==o.size_at(0,o.target),"sizes swap while dragging")
	check(o.surfaces[1].transform.is_equal_approx(o.home(1)) and absf(o.surfaces[0].rotation.y) < 0.2,"directions swap while dragging")
	check(o.screen(0,Vector2(140,40)*o.size_at(1,o.target)/o.size_at(0,o.target)).distance_to(over) < 60,"panel follows the pointer")
	check(o.surfaces[0].material_override.render_priority == 1,"dragged panel in front")
	move(at(1,150,300))
	check(o.place==[0,1,2] and w.panels[1].size==o.size_at(1,o.target),"moving back undoes it")
	move(over)
	key(KEY_ESCAPE)
	mouse(over,1,false)
	check(o.place==[0,1,2] and o.surfaces[0].transform.is_equal_approx(o.home(0)) and o.surfaces[0].material_override.render_priority == 0,"escape puts it back")
	for pair in [[0,1],[1,2],[0,2]]:
		var order = o.place.duplicate()
		var to = at(pair[1],150,300)
		drop(at(pair[0],140,40),to)
		mouse(to,1,false)
		check(o.place[pair[0]]==order[pair[1]] and o.place[pair[1]]==order[pair[0]],"swapped "+str(pair))
		for i in 3:
			var slot = o.place[i]
			check(o.shown(i)==o.size_at(slot,o.target) and w.panels[i].size==o.size_at(slot,o.target),"size of the new place")
			check(is_equal_approx(o.surfaces[i].rotation.y,(1-slot)*o.ANGLE),"direction of the new place")
		check(w.panels[1].editor.size.x < w.panels[1].size.x,"editor fits")
		var mode = d.mode
		for i in 3:
			bounds(i)
			check(o.hit(at(i,100,300))==i,"panel under pointer after swap")
			key(KEY_1+i)
			framed(i)
			key(KEY_0)
		check(mode==d.mode and o.stable.panel==-1,"swap opens nothing")
	# While a panel is faced, a swap leaves the camera where it was.
	for pair in [[1,0],[1,2],[0,1],[2,1]]:
		o.drop([0,1,2])
		w.focus(1)
		rest()
		var to = at(pair[1],o.shown(pair[1]).x-20 if pair[1] == 0 else 20.0,300)
		var angle = o.pose.x
		drop(title(pair[0]),to)
		mouse(to,1,false)
		rest()
		var wanted = [0,1,2]
		wanted[pair[0]] = pair[1]
		wanted[pair[1]] = pair[0]
		check(o.place == wanted,"a title drag swaps while facing a panel "+str(pair))
		check(o.stable.panel == o.at_place(1) and is_equal_approx(o.pose.x,angle),"the view stays in place "+str(pair))
		framed(o.at_place(1))
	o.drop([0,1,2])
	w.focus(-1)
	rest()
	key(KEY_LEFT)
	key(KEY_LEFT)
	framed(o.at_place(0))
	key(KEY_0)
	o.drop([0,1,2])
	for i in 3:
		check(absf(o.screen(i,o.shown(i)/2).x-before[i]) < 1,"original places")
	click(at(1,140,26),true)
	filled(1)
	click(at(1,140,26),true)
	check(o.stable.panel==-1,"double click again goes back")

# Send either modifier independently of the test platform.
func command(pos, down := true, meta := false):
	var e = InputEventMouseButton.new()
	e.position = pos
	e.global_position = pos
	e.button_index = 1
	e.pressed = down
	e.button_mask = 1 if down else 0
	e.meta_pressed = meta
	e.ctrl_pressed = not meta
	root.push_input(e,true)

# Runs with and without animation. Panning moves a zoomed panel and nothing else.
func pans():
	var middle = Vector2(w.size.x/2,w.size.y/2+40)
	for content in [false,true]:
		if content:
			w.open("README.md","File")
		w.focus(1)
		rest()
		w.zoom(2.0,o.center())
		rest()
		var mode = "File" if content else "Graph"
		var point = o.shown(1)/2
		var selection = [d.revision,d.file,w.panels[1].offset,w.panels[1].editor.scroll_vertical]
		for step in [[KEY_A,Vector2.LEFT],[KEY_W,Vector2.UP],[KEY_S,Vector2.DOWN],[KEY_D,Vector2.RIGHT]]:
			var start = o.screen(1,point)
			key(step[0])
			release(step[0])
			frames(90)
			var movement = start-o.screen(1,point)
			check(movement.distance_to(step[1]*w.STEP) < 0.1,mode+" pan "+OS.get_keycode_string(step[0])+" "+str(movement))
			check(o.stable.panel == 1 and o.stable.zoom == 2 and d.mode == mode and selection == [d.revision,d.file,w.panels[1].offset,w.panels[1].editor.scroll_vertical],"zoom, content and scroll stay in "+mode)
		for state in [o.view(1,2),o.view(1,2,Vector2(0.5,0.5),true),o.view(0,2.4)]:
			for swing in [Vector2.ZERO,Vector2(0.15,0.05)]:
				for button in [2,3]:
					state.turn = swing
					o.go(state.duplicate())
					rest()
					var spot = o.pixel(state.panel,middle)
					var chosen = [d.revision,d.mode,d.file,o.place.duplicate()]
					# Files fits across, so horizontal movement uses the scene offset.
					var across = 1.0 if state.panel == 1 else 0.0
					var end = Vector2(0.5-across/2,0)
					check((o.overflow(state).x > 0) == (across > 0) and o.overflow(state).y > 0,"what is hidden")
					var by = Vector2(40,30)
					var mask = 1 << (button-1)
					mouse(middle,button)
					move(middle+by,mask)
					rest()
					check(at(state.panel,spot.x,spot.y).distance_to(middle+by) < (1.0 if swing == Vector2.ZERO else 12.0),"the panel follows the pointer")
					# The edge stops it.
					move(middle+Vector2(5000,5000),mask)
					rest()
					mouse(middle+Vector2(5000,5000),button,false)
					rest()
					check(o.stable.anchor == end and not o.held and w.gesture.is_empty(),"panning stops at the edge")
					check(o.stable.zoom == state.zoom and o.stable.turn == swing and o.stable.fill == state.fill and o.stable.panel == state.panel,"zoom, turn and fill stay")
					if swing == Vector2.ZERO:
						var corner = at(state.panel,0,0)
						check(corner.x >= 0 and (corner.x < 20 or across == 0) and corner.y > 58 and corner.y < 70,"the hidden corner is in view "+str(corner))
					check(chosen == [d.revision,d.mode,d.file,o.place],"panning opens nothing")
					check(not w.panels[1].editor.has_selection(),"panning selects no text")
					# Turning afterwards pivots on the spot that was panned to.
					var faced = o.screen(state.panel,o.pixel(state.panel,o.center()))
					var turned = o.stable.duplicate()
					turned.turn = swing+Vector2(0.2,0)
					var pivot = o.pixel(state.panel,o.center())
					o.go(turned)
					rest()
					if swing == Vector2.ZERO:
						check(at(state.panel,pivot.x,pivot.y).distance_to(faced) < 1,"a turn pivots on that spot")
					var before = o.pose
					mouse(middle,3)
					move(middle-Vector2(90,60),4)
					o._process(0.03)
					key(KEY_ESCAPE)
					mouse(middle-Vector2(90,60),3,false)
					check(o.pose == before and o.stable.anchor == end,"escape puts the pan back")
		w.show_center(content)
		w.focus(1)
		rest()
		framed(1)
		# Dragging left and down matches D then W, even without zoom.
		for i in [1,2,-1]:
			w.focus(i)
			rest()
			if i == 2:
				key(KEY_F)
				rest()
			var by = Vector2(-w.STEP,w.STEP)
			for code in [KEY_D,KEY_W]:
				key(code)
				release(code)
			frames(90)
			var keyboard = o.pose
			key(KEY_R)
			rest()
			for button in [2,3]:
				var mask = 1 << (button-1)
				mouse(middle,button)
				move(middle+by/2,mask)
				move(middle+by,mask)
				mouse(middle+by,button,false)
				rest()
				check(o.pose.is_equal_approx(keyboard) and o.turn == Vector2.ZERO,"drag matches keyboard pan "+str([button,i]))
				key(KEY_R)
				rest()
		# Without a drag, the key changes nothing about a click.
		var chosen = d.revision
		command(row(1,200,5))
		command(row(1,200,5),false)
		rest()
		if content:
			check(d.mode == "File" and d.revision == chosen,"a command click in a file selects no commit")
		else:
			check(d.revision == w.panels[1].rows[5],"a command click still selects")
			w.select_revision(0)
		key(KEY_0)
		rest()
	w.head()
	w.focus(-1)
	o.drop([0,1,2])
	rest()

func release(code):
	var e = InputEventKey.new()
	e.keycode = code
	root.push_input(e,true)

func frames(n):
	for i in n:
		w._process(1/60.0)
		o._process(1/60.0)

# Runs with and without animation. W, A, S and D look around a zoomed panel, R resets it.
func walks():
	for state in [o.view(1,2),o.view(1,2,Vector2(0.5,0.5),true)]:
		for swing in [Vector2.ZERO,Vector2(0.15,0.05)]:
			for pair in [[KEY_W,Vector2(0.5,0)],[KEY_A,Vector2(0,0.5)],[KEY_S,Vector2(0.5,1)],[KEY_D,Vector2(1,0.5)]]:
				state.turn = swing
				o.go(state.duplicate())
				rest()
				var chosen = [d.revision,d.mode,d.file,w.panels[1].offset]
				# A tap within one frame still moves, and the right way.
				key(pair[0])
				release(pair[0])
				frames(90)
				var way = (pair[1]-Vector2(0.5,0.5)).sign()
				var tapped = o.stable.anchor-Vector2(0.5,0.5)
				check(not o.moving and tapped.sign() == way and absf((tapped*o.overflow(o.stable)*o.resolve(o.stable).y).length()-w.STEP) < 0.1,"a tap moves one step "+str(tapped))
				key(pair[0])
				frames(20)
				check(o.moving and (o.target.anchor-o.stable.anchor).sign() == way,"holding goes on")
				key(KEY_ESCAPE)
				frames(90)
				check(o.stable.anchor-Vector2(0.5,0.5) == tapped and not o.moving and w.walking.is_empty(),"escape puts it back and stops")
				release(pair[0])
				key(pair[0])
				frames(240)
				release(pair[0])
				frames(90)
				check(o.stable.anchor == pair[1] and not o.moving and not o.held,"it stops at the edge "+str(o.stable.anchor))
				check(o.stable.zoom == 2 and o.stable.turn == swing and o.stable.fill == state.fill,"zoom, turn and fill stay")
				check(chosen == [d.revision,d.mode,d.file,w.panels[1].offset],"moving opens nothing")
				key(KEY_R)
				rest()
				framed(1)
				check(o.stable == o.view(1,1,Vector2(0.5,0.5),state.fill),"R resets")
	# Two keys move diagonally, no faster than one. Opposite keys cancel out.
	o.go(o.view(1,2.4))
	rest()
	key(KEY_W)
	key(KEY_D)
	var before = o.target.anchor
	frames(6)
	var hidden = o.overflow(o.target)*o.resolve(o.target).y
	check(absf(((o.target.anchor-before)*hidden).length()-90) < 1,"diagonal pace")
	release(KEY_W)
	key(KEY_A)
	before = o.target.anchor
	frames(6)
	check(o.target.anchor == before,"opposite keys stand still")
	release(KEY_A)
	release(KEY_D)
	frames(90)
	check(not o.moving and not o.held,"and come to rest")
	# Moving and turning at once, released in either order.
	for first in ["key","mouse"]:
		o.go(o.view(1,2.4))
		rest()
		var spot = w.size/2
		mouse(spot)
		move(spot+Vector2(-50,0))
		key(KEY_D)
		frames(6)
		if first == "key":
			release(KEY_D)
			frames(3)
			check(o.held,"the drag goes on")
			mouse(spot+Vector2(-50,0),1,false)
		else:
			mouse(spot+Vector2(-50,0),1,false)
			frames(3)
			release(KEY_D)
		frames(90)
		check(not o.moving and not o.held and is_equal_approx(o.stable.turn.x,0.2) and o.stable.anchor.x > 0.5,"turning while moving, "+first+" first")
	# A dialog or another window takes the key, which must not stick.
	for lost in ["dialog","focus"]:
		o.go(o.view(1,2))
		rest()
		key(KEY_S)
		frames(3)
		if lost == "dialog":
			w.search()
			frames(3)
			release(KEY_S)
			key(KEY_D)
			w.dialog.hide()
		else:
			root.focus_exited.emit()
		before = o.target.anchor
		frames(90)
		check(o.target.anchor == before and not o.moving and not o.held and w.walking.is_empty(),"a lost key stops: "+lost)
	# Pan immediately after selecting a view, without zooming first.
	key(KEY_1)
	key(KEY_A)
	release(KEY_A)
	frames(90)
	check(o.stable.panel == 0 and is_equal_approx(o.pose.z*o.pose.y,-w.STEP),"A pans left after 1")
	key(KEY_D)
	release(KEY_D)
	frames(90)
	check(o.stable.panel == 0 and is_zero_approx(o.pose.z),"D pans Files back to center")
	for i in [2,0,1,-1]:
		key(KEY_1+i)
		key(KEY_D)
		release(KEY_D)
		frames(90)
		check(o.stable.panel == i and is_equal_approx(o.pose.z*o.pose.y,w.STEP),"D pans right after "+str(i+1))
		key(KEY_W)
		frames(5)
		release(KEY_W)
		frames(90)
		check(o.pose.w*o.pose.y < -w.STEP and not o.moving,"hold W to pan up")
		key(KEY_R)
		rest()
		check(o.stable == o.view(i),"R recenters "+str(i+1))
	# F opens the center from overview or expands the selected panel.
	for i in [1,0]:
		if i == 0:
			key(KEY_1)
		key(KEY_F)
		for step in [[KEY_A,-1],[KEY_D,0],[KEY_D,1]]:
			key(step[0])
			release(step[0])
			frames(90)
			check(o.stable.fill and o.stable.panel == i and is_equal_approx(o.pose.z*o.pose.y,step[1]*w.STEP),"full-width pan on panel "+str(i+1)+" to step "+str(step[1]))
		key(KEY_F)
		rest()
	o.go(o.view(-1,0.8))
	rest()
	key(KEY_R)
	rest()
	check(o.stable == o.view(-1),"R resets the overview")

func run():
	root.content_scale_factor = density
	root.size = Vector2i(1000,650)*density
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
	await create_timer(0.9).timeout

	framed(2)
	key(KEY_0)
	o.finish()
	key(KEY_3)
	o._process(0.025)
	click(row(1,100,2))
	await create_timer(0.9).timeout
	check(d.revision == 2,"moving click")
	framed(1)
	key(KEY_0)
	o.finish()
	leaning()
	smooth()
	titles()
	centers()
	pans()
	walks()
	w.toggle_motion()
	for i in 3:
		key(KEY_1+i)
		framed(i)
	key(KEY_0)
	for i in 3:
		check(corners[i].distance_to(at(i,0,0))<1,"drift")
	for i in 3:
		click(at(i,140,26),true)
		filled(i)
		key(KEY_0)
	o.drop([0,1,2])
	key(KEY_LEFT)
	key(KEY_LEFT)
	framed(0)
	for i in 3:
		key(KEY_RIGHT)
	framed(2)
	key(KEY_0)
	key(KEY_1)
	framed(0)
	for pair in [[KEY_EQUAL,KEY_MINUS],[KEY_PLUS,KEY_UNDERSCORE],[KEY_KP_ADD,KEY_KP_SUBTRACT]]:
		var before = o.stable.zoom
		key(pair[0])
		release(pair[0])
		var enlarged = o.stable.zoom
		check(enlarged > before and o.stable.panel == 0,"keyboard zoom in")
		key(pair[1])
		release(pair[1])
		check(o.stable.zoom < enlarged and o.stable.panel == 0,"keyboard zoom out")
	key(KEY_PLUS)
	var tapped = o.target.zoom
	frames(1)
	check(o.target.zoom > tapped,"plus continues zooming on the first frame")
	tapped = o.target.zoom
	frames(29)
	check(o.target.zoom > tapped,"hold plus to keep zooming in")
	release(KEY_PLUS)
	var stopped = o.target.zoom
	frames(20)
	check(o.target.zoom == stopped,"release plus stops zooming")
	key(KEY_MINUS)
	tapped = o.target.zoom
	frames(1)
	check(o.target.zoom < tapped,"minus continues zooming on the first frame")
	tapped = o.target.zoom
	frames(29)
	check(o.target.zoom < tapped,"hold minus to keep zooming out")
	release(KEY_MINUS)
	stopped = o.target.zoom
	frames(20)
	check(o.target.zoom == stopped,"release minus stops zooming")
	key(KEY_0)
	var bg = sky()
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
	var turned = o.turn
	check(is_equal_approx(turned.x,-0.7) and is_equal_approx(turned.y,-0.28),"turn follows the drag up to its limit")
	mouse(bg+Vector2(390,70),1,false)
	check(o.turn==turned and o.stable.panel==-1 and o.stable.turn==turned,"turn stays after release")
	click(row(1,90,1))
	check(d.revision==1,"row under a turned view")
	mouse(sky(),4)
	check(o.stable.turn==turned,"zoom keeps the turn")
	key(KEY_ESCAPE)
	check(o.turn==Vector2.ZERO and o.pose==o.resolve(o.view(-1)),"escape straightens")
	mouse(w.size/2,2)
	move(w.size/2+Vector2(-100,0),2)
	mouse(w.size/2+Vector2(-100,0),2,false)
	check(not w.dialog.visible and d.mode=="Graph" and o.turn == Vector2.ZERO and o.stable.offset.x != 0,"right drag pans at the usual zoom")
	# Cmd and Ctrl change nothing about a left drag, even in a zoomed view.
	for meta in [false,true]:
		key(KEY_0)
		w.zoom(1.5,o.center())
		var still = o.stable.offset
		command(row(1,100,3),true,meta)
		var from = row(1,100,3)
		move(from+Vector2(-100,0))
		command(from+Vector2(-100,0),false,meta)
		check(is_equal_approx(o.turn.x,0.4) and o.stable.offset == still,("Cmd" if meta else "Ctrl")+" drag turns like a plain drag")
	# The same when zoomed in, and a right click still opens the menu.
	key(KEY_0)
	w.zoom(1.5,o.center())
	var offset = o.stable.offset
	mouse(w.size/2,2)
	move(w.size/2+Vector2(-100,0),2)
	mouse(w.size/2+Vector2(-100,0),2,false)
	check(o.turn == Vector2.ZERO and o.stable.offset != offset and not o.held and not w.dialog.visible,"right drag pans a zoomed overview")
	click(w.size/2,false,2)
	check(w.dialog.visible,"right click opens the menu when zoomed")
	key(KEY_ESCAPE)
	check(not w.dialog.visible,"escape closes the menu")
	key(KEY_0)
	click(sky(),true)
	check(o.turn==Vector2.ZERO,"double click on the background straightens")
	for i in 3:
		var chosen = d.revision
		var order = o.place.duplicate()
		var spot = row(i,100,3)
		mouse(spot)
		move(spot+Vector2(-100,50))
		mouse(spot+Vector2(-100,50),1,false)
		check(is_equal_approx(o.turn.x,0.4) and is_equal_approx(o.turn.y,-0.2),"dragging a list turns the view "+str(i))
		check(d.revision==chosen and d.mode=="Graph" and o.place==order and w.gesture.is_empty(),"a turn selects nothing "+str(i))
		key(KEY_ESCAPE)
		check(o.turn==Vector2.ZERO,"escape straightens a list drag")
	w.select_revision(0)
	titles()
	centers()
	pans()
	walks()
	w.select_revision(0)
	swaps()
	default_order()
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
		check(o.pose==o.resolve(o.view(-1)) and o.turn==Vector2.ZERO and w.gesture.is_empty(),"cancel "+str(action))
	mouse(bg)
	move(bg+Vector2(350,10))
	root.size = Vector2i(1160,760)*density
	await process_frame
	await process_frame
	mouse(bg,1,false)
	check(o.stable.panel==-1,"resize cancel")
	click(row(1,90,1))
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
	move(at(2,110,600))
	mouse(at(2,110,600),1,false)
	check(graph.offset>1000 and o.stable.panel==-1,"scrollbar")
	key(KEY_K,true)
	check(w.dialog.visible and w.query.has_focus(),"search")
	w.query.text = "merge"
	w.find_matches("merge")
	key(KEY_3)
	key(KEY_F)
	key(KEY_ESCAPE)
	check(not w.dialog.visible and o.stable.panel==-1,"dialog priority")
	click(row(0,60,6))
	check(w.panels[0].expanded.has("test"),"folder")
	click(row(0,80,7))
	check(d.mode=="File" and d.file.begins_with("test/"),"open file")
	framed(1)
	key(KEY_LEFT,false,true)
	key(KEY_0)
	graph.scroll(53*graph.ROW-graph.offset)
	click(at(1,120,graph.TOP+9*graph.ROW+14))
	check(d.revision==62 and d.mode=="Graph" and w.panels[2].rows[0]==d.files()[2],"merge changes")
	key(KEY_3)
	click(row(2,110,0))
	check(d.mode=="Diff","diff")
	framed(1)
	# Both side panels remain partly visible at this aspect ratio.
	var other = row(2,35,1)
	check(Rect2(Vector2.ZERO,w.size).has_point(other),"accessible change")
	click(other)
	check(d.file==d.changes()[1],"change diff")
	for i in 3:
		await process_frame
	var editor = graph.editor
	mouse(at(1,120,210),5)
	await process_frame
	check(editor.scroll_vertical>0,"editor wheel")
	var first_line = editor.get_first_visible_line()
	var original_size = editor.get_theme_font_size("font_size")
	var original_zoom = o.stable.zoom
	mouse(at(1,120,210),MOUSE_BUTTON_WHEEL_UP,true,false,false,true)
	check(editor.get_theme_font_size("font_size") == original_size+1,"increase viewer font")
	mouse(at(1,120,210),MOUSE_BUTTON_WHEEL_DOWN,true,false,false,true)
	check(editor.get_theme_font_size("font_size") == original_size and editor.get_first_visible_line() == first_line and o.stable.zoom == original_zoom,"restore font without moving the view")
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
	var old = d.request(d.entry("README.md","File"))
	w.switch_tree()
	d.receive(old,"stale")
	check(d.file=="" and d.lines!="stale" and d.mode=="Graph" and d.content.is_empty(),"old worktree")
	old = d.request(d.entry("README.md","Diff"))
	d.select(4)
	d.receive(old,"stale")
	check(d.lines!="stale","old revision")
	old = d.request(d.entry("README.md","File"))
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
	root.size = Vector2i(560,360)*density
	for frame in 8:
		await process_frame
	for i in 3:
		bounds(i)
	check(w.top.get_parent().get_combined_minimum_size().x <= w.size.x-32,"narrow controls")
	root.size = Vector2i(900,650)*density
	for frame in 8:
		await process_frame
	check(w.top.get_parent().get_combined_minimum_size().x <= w.size.x-32,"full controls %s" % w.top.get_parent().get_combined_minimum_size().x)
	await sizes()
	print("PASS ",checks," checks")
	quit()
