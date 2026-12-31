# Rendered wake-up probe. Use the same input sequence on both builds.
extends SceneTree

var workspace = preload("res://workspace.gd").new()
var gaps := []
var first := []
var travel := []
var frames := []

func _initialize():
	call_deferred("run")

func report(label, values):
	values.sort()
	print(label, " median=", values[values.size()/2], " p95=", values[ceili(values.size()*0.95)-1])

func run():
	root.size = Vector2i(1000,650)
	root.add_child(workspace)
	var orbit = workspace.orbit
	await create_timer(1.0).timeout
	print("display Hz=", DisplayServer.screen_get_refresh_rate())
	for i in 16:
		var previous = Time.get_ticks_usec()
		var last = previous
		while last - previous < 600000:
			await process_frame
			var now = Time.get_ticks_usec()
			gaps.append((now-last)/1000.0)
			last = now
		var pixels = root.get_texture().get_image().get_data()
		var pose = orbit.pose
		var key := InputEventKey.new()
		key.keycode = KEY_1 if i%2 == 0 else KEY_3
		key.pressed = true
		var start = Time.get_ticks_usec()
		root.push_input(key,true)
		var count = 0
		while orbit.moving:
			await RenderingServer.frame_post_draw
			if orbit.pose != pose:
				if count == 0:
					first.append((Time.get_ticks_usec()-start)/1000.0)
				count += 1
		travel.append((Time.get_ticks_usec()-start)/1000.0)
		frames.append(count)
		if count < 2 or orbit.stable.panel != (0 if i%2 == 0 else 2) or root.get_texture().get_image().get_data() == pixels:
			push_error("Focus did not render")
			quit(1)
			return
	report("idle loop gap ms",gaps)
	report("input to first moving frame ms",first)
	report("travel ms",travel)
	report("motion frames",frames)
	workspace.focus(-1)
	await create_timer(0.8).timeout
	var drawn = Engine.get_frames_drawn()
	await create_timer(1.0).timeout
	print("draws during static second=",Engine.get_frames_drawn()-drawn)
	var before = root.get_texture().get_image().get_data()
	workspace.arrival()
	await create_timer(0.15).timeout
	if before == root.get_texture().get_image().get_data():
		push_error("Idle arrival did not redraw the workspace")
		quit(1)
		return
	print("PASS rendered idle transitions")
	quit()
