# Project tangent planes around the viewer. Every pose is resolved from the current
# window and panel order, so neither fitting nor pointer mapping accumulates error.
extends Node3D

const SIZES = [Vector2(314,620), Vector2(720,684), Vector2(314,620)]
const ANGLE = 0.407
const MIDDLE = 0.28 # half the angle that the middle position covers
const TURN = Vector2(0.7,0.35)
const SPRING = 15.0 # most of a move takes 0.3 s, then it glides to rest
const RADIUS = 1300.0
const OVERVIEW = -1
var camera := Camera3D.new()
var surfaces := []
var panels := []
var stable := view(OVERVIEW)
var target := stable
var pose := Vector4.ZERO
var speed := Vector4.ZERO
var turn := Vector2.ZERO
var swing_speed := Vector2.ZERO
var lean := Vector2.ZERO
var lean_goal := Vector2.ZERO
var held := false # a drag is still moving the goal
var place := [0,1,2] # the position of each panel, from the left
var settling := false
var settled := 0.0
var origins := []
var extents := []
var carried := -1
var carry := Transform3D.IDENTITY
var moving := false
var reduced := false

func view(panel: int, zoom := 1.0, anchor := Vector2(0.5,0.5), fill := false) -> Dictionary:
	return {"panel":panel, "zoom":zoom, "anchor":anchor, "fill":fill, "turn":Vector2.ZERO}

func _ready():
	add_child(camera)
	camera.far = 5000
	camera.current = true
	apply(resolve(stable))

func mount(i: int, panel: Control):
	var vp := SubViewport.new()
	vp.size = SIZES[1]
	vp.size_2d_override = SIZES[1]
	vp.size_2d_override_stretch = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	panel.size = SIZES[1]
	vp.add_child(panel)
	var plane := MeshInstance3D.new()
	plane.mesh = QuadMesh.new()
	plane.mesh.size = SIZES[1]
	plane.transform = home(i)
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = vp.get_texture()
	plane.material_override = mat
	add_child(plane)
	surfaces.append(plane)
	panels.append(panel)
	resize(i,extent(i))

func at_place(slot: int) -> int:
	return place.find(slot)

# A position owns its size and direction. A panel takes both when it moves there.
func extent(i: int) -> Vector2:
	return SIZES[place[i]]

# The size on screen now, which is on its way to extent() during a swap.
func shown(i: int) -> Vector2:
	return surfaces[i].mesh.size

# Each viewport has room for the largest size, so growing only changes how much is shown.
func resize(i: int, dim: Vector2):
	var plane = surfaces[i]
	if plane.mesh.size != dim:
		plane.mesh.size = dim
		plane.material_override.uv1_scale = Vector3(dim.x/SIZES[1].x,dim.y/SIZES[1].y,1)
		panels[i].resize(dim)

func home(i: int) -> Transform3D:
	return at_slot(place[i])

func at_slot(slot: int) -> Transform3D:
	var facing := Basis(Vector3.UP,(1-slot)*ANGLE)
	return Transform3D(facing,-facing.z*RADIUS)

# Glide to the current order. A panel still in hand only takes on its new size.
func settle(keep := -1):
	carried = keep
	origins = surfaces.map(func(plane): return plane.transform)
	extents = surfaces.map(func(plane): return plane.mesh.size)
	settled = 0
	settling = true
	if reduced:
		land(1)

func land(amount: float):
	settling = amount < 1
	for i in 3:
		resize(i,extents[i].lerp(extent(i),amount))
		if i != carried:
			surfaces[i].transform = origins[i].interpolate_with(home(i),amount)
			if not settling:
				surfaces[i].material_override.render_priority = 0

# Carry a panel around the viewer with the pointer. Over another position it takes that
# size and direction at once, and the panel there moves to where this one came from.
func lift(i: int, from: Vector2, to: Vector2, order: Array):
	var rest := at_slot(order[i])
	var plane := Plane(rest.basis.z,rest.origin)
	var a = plane.intersects_ray(camera.position,camera.project_ray_normal(from))
	var b = plane.intersects_ray(camera.position,camera.project_ray_normal(to))
	if a == null or b == null:
		return
	var toward := atan2(-b.x,-b.z)
	var slot := 1 if absf(toward) < MIDDLE else 0 if toward > 0 else 2
	var next := order.duplicate()
	next[order.find(slot)] = order[i]
	next[i] = slot
	if next != place:
		place = next
		settle(i)
	carried = i
	# Transparent panels draw by the distance to their centers, which can hide this one.
	surfaces[i].material_override.render_priority = 1
	# Keep the same part of the header under the pointer as the size changes.
	var ratio: Vector2 = extent(i)/SIZES[order[i]]
	var grab: Vector3 = rest.basis.inverse()*(a-rest.origin)
	var spot: Vector3 = b-rest.basis*(grab*Vector3(ratio.x,ratio.y,1))
	spot *= (RADIUS-70)/Vector2(spot.x,spot.z).length()
	carry = Transform3D(Basis(Vector3.UP,atan2(-spot.x,-spot.z)),spot)
	if reduced:
		surfaces[i].transform = carry

# Trade places with the Viewer in the usual order, so clicks never scramble the sides.
# Bringing the Viewer itself restores that order.
func bring(i: int):
	if i != 1 and place[i] == 1:
		return
	var next := [0,1,2]
	next[1] = i
	next[i] = 1
	if next != place:
		drop(next)

func drop(order: Array):
	place = order
	settle()

# Draw panels at twice their size once a window shows them enlarged.
func sharpen():
	var shown: float = fit(SIZES[1]) * get_window().content_scale_factor
	var density := 2 if shown > 1.3 else 1
	for vp in find_children("*","SubViewport",false,false):
		var wanted := Vector2i(vp.size_2d_override*density)
		if vp.size != wanted:
			vp.size = wanted
			vp.get_child(0).redraw()

func space() -> Vector2:
	return get_viewport().get_visible_rect().size - Vector2(32,140)

func fit(dim: Vector2) -> float:
	var ratio := space() / dim
	return minf(ratio.x, ratio.y)

# Pose components are panel angle in steps, pixels per unit and local offset.
func resolve(state: Dictionary) -> Vector4:
	var i: int = state.panel
	if i == OVERVIEW:
		return Vector4(0, fit(Vector2(1520,724))*state.zoom, 0, 0)
	var ratio: Vector2 = space() / extent(i)
	if not state.fill:
		# Leave the neighbors visible at the sides. Height has little to spare.
		ratio *= Vector2(0.86,0.95)
	var scale_factor: float = minf(ratio.x,ratio.y) * state.zoom
	var overflow: Vector2 = (extent(i) - space()/scale_factor).max(Vector2.ZERO)
	var shift: Vector2 = overflow * (state.anchor - Vector2(0.5,0.5))
	return Vector4((1-place[i])*ANGLE, scale_factor, shift.x, shift.y)

# A turn swings the camera around the point it faces, keeping its distance.
func apply(p: Vector4, swing := Vector2.ZERO):
	pose = p
	turn = swing
	var faced := Basis(Vector3.UP,p.x) * Vector3(p.z,-p.w,-RADIUS)
	camera.basis = Basis.from_euler(Vector3(swing.y+lean.y,p.x+swing.x+lean.x,0))
	camera.position = faced + camera.basis.z*RADIUS
	camera.fov = rad_to_deg(2*atan(get_viewport().get_visible_rect().size.y/(2*RADIUS*p.y)))

# One critically damped spring drives every camera move. It keeps its speed when
# the goal changes, so redirecting a move or letting go of a turn never jerks.
func go(state: Dictionary):
	target = state
	if target.panel != OVERVIEW or reduced:
		lean_goal = Vector2.ZERO
	moving = true
	if reduced or near(0.00001):
		finish()

# The overview leans a little toward the pointer, which shows its depth. A panel
# being read stays still.
func point(at: Vector2):
	if target.panel == OVERVIEW and not reduced:
		var off := (at/get_viewport().get_visible_rect().size-Vector2(0.5,0.5)).clampf(-0.5,0.5)
		lean_goal = -off*Vector2(0.035,0.025)

# Follow a drag without settling on it, so canceling can still go back.
func steer(state: Dictionary):
	target = state
	moving = true
	if reduced:
		apply(resolve(target),target.turn)

func near(limit: float) -> bool:
	var goal := resolve(target)
	return (absf(goal.x-pose.x) < limit and absf(goal.y-pose.y) < limit*goal.y
		and Vector2(goal.z-pose.z,goal.w-pose.w).length() < limit*1000 and turn.distance_to(target.turn) < limit)

# The last pixels of a move look settled, so a click there is an ordinary click.
func travelling() -> bool:
	return moving and not near(0.02)

func finish():
	stable = target
	moving = false
	speed = Vector4.ZERO
	swing_speed = Vector2.ZERO
	apply(resolve(stable),stable.turn)

func cancel():
	target = stable
	held = false
	finish()

func _process(delta: float):
	delta = minf(delta,0.034)
	if lean != lean_goal:
		lean = lean.lerp(lean_goal,1-exp(-6*delta))
		if lean.distance_to(lean_goal) < 0.0001:
			lean = lean_goal
		apply(pose,turn)
	if moving:
		var goal := resolve(target)
		var decay := exp(-SPRING*delta)
		var off := pose-goal
		var push: Vector4 = (speed+off*SPRING)*delta
		speed = (speed-push*SPRING)*decay
		var turned: Vector2 = turn-target.turn
		var twist: Vector2 = (swing_speed+turned*SPRING)*delta
		swing_speed = (swing_speed-twist*SPRING)*decay
		apply(goal+(off+push)*decay,target.turn+(turned+twist)*decay)
		if not held and near(0.0004) and speed.length() < 0.05 and swing_speed.length() < 0.01:
			finish()
	if settling:
		settled += delta
		var x := SPRING*settled
		land(1-(1+x)*exp(-x) if x < 9 else 1.0)
	if carried >= 0:
		surfaces[carried].transform = surfaces[carried].transform.interpolate_with(carry,1-exp(-28*delta))

func pixel(i: int, point: Vector2) -> Vector2:
	var plane = surfaces[i]
	var ray := camera.project_ray_normal(point)
	var hit = Plane(plane.basis.z, plane.position).intersects_ray(camera.position,ray)
	if hit == null:
		return Vector2(-10000,-10000)
	var local: Vector3 = plane.to_local(hit)
	return shown(i)/2 + Vector2(local.x,-local.y)

func screen(i: int, point: Vector2) -> Vector2:
	var d: Vector2 = point - shown(i)/2
	return camera.unproject_position(surfaces[i].to_global(Vector3(d.x,-d.y,0)))

# The nearest panel under the pointer. Turned panels can overlap on screen.
func hit(point: Vector2) -> int:
	var found := OVERVIEW
	var nearest := INF
	for i in 3:
		var local := pixel(i,point)
		if Rect2(Vector2.ZERO,shown(i)).has_point(local):
			var d: Vector2 = local-shown(i)/2
			var distance := camera.position.distance_to(surfaces[i].to_global(Vector3(d.x,-d.y,0)))
			if distance < nearest:
				nearest = distance
				found = i
	return found
