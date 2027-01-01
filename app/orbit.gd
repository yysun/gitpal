# Project tangent planes around the viewer. Every pose is resolved from the current
# window and panel order, so neither fitting nor pointer mapping accumulates error.
extends Node3D

const WIDTHS = [314.0, 720.0, 314.0]
const SPREAD = 1520.0 # the width of all three positions in the overview
const SHORTEST = 684.0
const TALLEST = 1400.0
const EDGE = 1.16 # how much the outer edge of an angled panel is enlarged
const ABOVE = 62.0 # window pixels kept for the header
const BELOW = 10.0
const CLOSER = 1.15 # how much a focused or filled panel is enlarged over the overview
const ANGLE = 0.407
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
var room := Vector2(720,SHORTEST) # what each viewport can hold
var aims := [] # the sizes that panels have or are on their way to
var origins := []
var extents := []
var carried := -1
var carry := Transform3D.IDENTITY
var moving := false
var reduced := false

func view(panel: int, zoom := 1.0, anchor := Vector2(0.5,0.5), fill := false) -> Dictionary:
	return {"panel":panel, "zoom":zoom, "anchor":anchor, "fill":fill, "turn":Vector2.ZERO, "offset":Vector2.ZERO}

func _ready():
	add_child(camera)
	camera.projection = Camera3D.PROJECTION_FRUSTUM
	camera.near = 10
	camera.far = 5000
	camera.current = true
	apply(resolve(stable))

func mount(i: int, panel: Control):
	var vp := SubViewport.new()
	vp.size = room
	vp.size_2d_override = room
	vp.size_2d_override_stretch = true
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	panel.size = room
	vp.add_child(panel)
	var plane := MeshInstance3D.new()
	plane.mesh = QuadMesh.new()
	plane.mesh.size = room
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

# Panels are as tall as the window allows. Enlarging the text therefore shows fewer rows.
func tall(state: Dictionary) -> float:
	return minf(TALLEST,space().y*(0.95 if state.panel != OVERVIEW and not state.fill else 1.0)/base(state))

# A position owns its size and direction. A panel takes both when it moves there.
func size_at(slot: int, state: Dictionary) -> Vector2:
	var straight: bool = slot == (1 if state.panel == OVERVIEW else seat(state.panel,state))
	var width: float = full_width(state) if state.fill and straight else WIDTHS[slot]
	return Vector2(floorf(width),floorf(tall(state)/(1.0 if straight else EDGE)))

func extent(i: int, state := target) -> Vector2:
	return size_at(seat(i,state),state)

# A filled panel takes the middle while it is filled, trading places with the one there.
# The order itself stays, so leaving fill puts both back.
func seat(i: int, state: Dictionary) -> int:
	if state.fill and i == state.panel:
		return 1
	if state.fill and place[i] == 1:
		return place[state.panel]
	return place[i]

func full_width(state: Dictionary) -> float:
	return space().x/base(state)

# The size on screen now, which is on its way to extent() during a swap.
func shown(i: int) -> Vector2:
	return surfaces[i].mesh.size

# Each viewport has room for the largest size, so growing only changes how much is shown.
func resize(i: int, dim: Vector2):
	var plane = surfaces[i]
	plane.material_override.uv1_scale = Vector3(dim.x/room.x,dim.y/room.y,1)
	if plane.mesh.size != dim:
		plane.mesh.size = dim
		panels[i].resize(dim,i == target.panel,extent(i).x)

func home(i: int) -> Transform3D:
	return at_slot(seat(i,target))

func at_slot(slot: int) -> Transform3D:
	var angle := (1-slot)*ANGLE
	if target.fill:
		# Keep each neighbor just outside the window, where turning the view finds it.
		var edge := get_viewport().get_visible_rect().size.x/2/base(target)+8
		angle = (1-slot)*(atan(edge/RADIUS)+atan(WIDTHS[slot]/2/RADIUS))
	var facing := Basis(Vector3.UP,angle)
	return Transform3D(facing,-facing.z*RADIUS)

# Glide to the current order. A panel still in hand only takes on its new size.
func settle(keep := -1):
	aims = range(3).map(func(i): return extent(i))
	carried = keep
	origins = surfaces.map(func(plane): return plane.transform)
	extents = surfaces.map(func(plane): return plane.mesh.size)
	settled = 0
	settling = true
	if reduced:
		land(1)

# Focus and fill change how tall panels are.
func reshape():
	if surfaces.size() == 3 and aims != range(3).map(func(i): return extent(i)):
		settle(carried)

func land(amount: float):
	settling = amount < 1
	for i in 3:
		resize(i,extents[i].lerp(extent(i),amount))
		if i != carried:
			surfaces[i].transform = origins[i].interpolate_with(home(i),amount)
			if not settling:
				surfaces[i].material_override.render_priority = 0

# Test the original positions so the moving panels cannot change the drop target.
func swap_order(i: int, point: Vector2, order: Array, sizes: Array) -> Array:
	var slot := hit(point,sizes)
	if slot == OVERVIEW or slot == order[i]:
		return order
	var next := order.duplicate()
	next[order.find(slot)] = order[i]
	next[i] = slot
	return next

func lift(i: int, from: Vector2, to: Vector2, order: Array, sizes: Array):
	var next := swap_order(i,to,order,sizes)
	if next != place:
		place = next
		settle(i)
	var rest := at_slot(order[i])
	var plane := Plane(rest.basis.z,rest.origin)
	var a = plane.intersects_ray(camera.position,ray(from))
	var b = plane.intersects_ray(camera.position,ray(to))
	if a == null or b == null:
		return
	carried = i
	# Transparent panels draw by the distance to their centers, which can hide this one.
	surfaces[i].material_override.render_priority = 1
	# Keep the same part of the header under the pointer as the size changes.
	var ratio: Vector2 = extent(i)/sizes[order[i]]
	var grab: Vector3 = rest.basis.inverse()*(a-rest.origin)
	var spot: Vector3 = b-rest.basis*(grab*Vector3(ratio.x,ratio.y,1))
	spot *= (RADIUS-70)/Vector2(spot.x,spot.z).length()
	carry = Transform3D(Basis(Vector3.UP,atan2(-spot.x,-spot.z)),spot)
	if reduced:
		surfaces[i].transform = carry

# Trade places with the center panel in the usual order, so clicks never scramble the sides.
# Bringing that panel itself restores that order.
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

# Fit the viewports to the window. Draw panels at twice their size once it shows them enlarged.
func sharpen():
	var full := view(1,1,Vector2(0.5,0.5),true)
	room = Vector2(maxf(WIDTHS[1],ceilf(full_width(full))),ceilf(tall(view(OVERVIEW))))
	var shown: float = base(full) * get_window().content_scale_factor
	var density := 2 if shown > 1.3 else 1
	for vp in find_children("*","SubViewport",false,false):
		var wanted := Vector2i(room*density)
		if vp.size != wanted or vp.size_2d_override != Vector2i(room):
			vp.size_2d_override = room
			vp.size = wanted
			vp.get_child(0).redraw()
	settle()
	land(1)

func space() -> Vector2:
	return get_viewport().get_visible_rect().size - Vector2(32,ABOVE+BELOW)

# The middle of the space below the header.
func center() -> Vector2:
	return get_viewport().get_visible_rect().size/2 + Vector2(0,(ABOVE-BELOW)/2)

# Pixels per unit before any zoom.
func base(state: Dictionary) -> float:
	var overview := minf(space().x/SPREAD,space().y/SHORTEST)
	if state.panel == OVERVIEW:
		return overview
	return minf(overview*CLOSER,space().x/WIDTHS[1])

# Pose components are panel angle in steps, pixels per unit and local offset.
func resolve(state: Dictionary) -> Vector4:
	var i: int = state.panel
	var scale_factor: float = base(state) * state.zoom
	var angle := 0.0 if i == OVERVIEW else (1-seat(i,state))*ANGLE
	var shift: Vector2 = overflow(state) * (state.anchor - Vector2(0.5,0.5)) + state.offset/scale_factor
	return Vector4(angle, scale_factor, shift.x, shift.y)

# How much of the faced panel does not fit in the window.
func overflow(state: Dictionary) -> Vector2:
	if state.panel == OVERVIEW:
		return Vector2.ZERO
	return (extent(state.panel,state) - space()/(base(state)*state.zoom)).max(Vector2.ZERO)

# Move the camera by a distance in screen pixels.
func pan(state: Dictionary, delta: Vector2) -> Dictionary:
	var next := state.duplicate()
	var hidden := overflow(state)
	for axis in 2:
		if hidden[axis] > 0:
			next.anchor[axis] = clampf(state.anchor[axis]+delta[axis]/(base(state)*state.zoom*hidden[axis]),0,1)
		else:
			# On a fitted axis keep the scene center within the window.
			var limit := space()[axis]/2
			next.offset[axis] = clampf(state.offset[axis]+delta[axis],-limit,limit)
	return next

# A turn swings the camera around the point it faces, keeping its distance.
func apply(p: Vector4, swing := Vector2.ZERO):
	pose = p
	turn = swing
	var faced := Basis(Vector3.UP,p.x) * Vector3(p.z,-p.w,-RADIUS)
	camera.basis = Basis.from_euler(Vector3(swing.y+lean.y,p.x+swing.x+lean.x,0))
	camera.position = faced + camera.basis.z*RADIUS
	# Shift the picture, not the camera, so the space below the header keeps a true perspective.
	var per_pixel := camera.near/(RADIUS*p.y)
	camera.size = get_viewport().get_visible_rect().size.y*per_pixel
	camera.frustum_offset = Vector2(0,(ABOVE-BELOW)/2*per_pixel)

# One critically damped spring drives every camera move. It keeps its speed when
# the goal changes, so redirecting a move or letting go of a turn never jerks.
func go(state: Dictionary):
	target = state
	reshape()
	if target.panel != OVERVIEW or reduced:
		lean_goal = Vector2.ZERO
	moving = true
	if reduced or (near(0.00001) and not widening()):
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

# Entering or leaving full width may only resize panels. It can be canceled until they rest.
func widening() -> bool:
	return settling and target.fill != stable.fill

func near(limit: float) -> bool:
	var goal := resolve(target)
	return (absf(goal.x-pose.x) < limit and absf(goal.y-pose.y) < limit*goal.y
		and Vector2(goal.z-pose.z,goal.w-pose.w).length() < limit*1000 and turn.distance_to(target.turn) < limit)

# The last pixels of a move look settled, so a click there is an ordinary click.
func travelling() -> bool:
	return moving and not near(0.02)

func finish():
	if stable.panel != target.panel:
		for panel in panels:
			panel.faced_camera = panel.index == target.panel
			panel.redraw()
	stable = target
	moving = false
	speed = Vector4.ZERO
	swing_speed = Vector2.ZERO
	apply(resolve(stable),stable.turn)

func cancel():
	target = stable
	held = false
	reshape()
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
		if not held and not widening() and near(0.0004) and speed.length() < 0.05 and swing_speed.length() < 0.01:
			finish()
	if settling:
		settled += delta
		var x := SPRING*settled
		land(1-(1+x)*exp(-x) if x < 9 else 1.0)
	if carried >= 0:
		surfaces[carried].transform = surfaces[carried].transform.interpolate_with(carry,1-exp(-28*delta))

# The direction from the camera through a window pixel, allowing for the space kept for the header.
func ray(point: Vector2) -> Vector3:
	var off := point-center()
	return (camera.basis*Vector3(off.x,-off.y,-RADIUS*pose.y)).normalized()

func pixel(i: int, point: Vector2) -> Vector2:
	return project_pixel(surfaces[i].transform,shown(i),point)

func project_pixel(plane: Transform3D, dim: Vector2, point: Vector2) -> Vector2:
	var intersection = Plane(plane.basis.z,plane.origin).intersects_ray(camera.position,ray(point))
	if intersection == null:
		return Vector2(-10000,-10000)
	var local: Vector3 = plane.inverse()*intersection
	return dim/2 + Vector2(local.x,-local.y)

func screen(i: int, point: Vector2) -> Vector2:
	var d: Vector2 = point - shown(i)/2
	var seen: Vector3 = camera.basis.inverse()*(surfaces[i].to_global(Vector3(d.x,-d.y,0))-camera.position)
	return center() + Vector2(seen.x,-seen.y)*RADIUS*pose.y/-seen.z

# The nearest panel under the pointer. Turned panels can overlap on screen.
# During a swap, return the slot under the pointer instead of a moving panel.
func hit(point: Vector2, slot_sizes := []) -> int:
	var found := OVERVIEW
	var nearest := INF
	for i in 3:
		var plane: Transform3D = surfaces[i].transform if slot_sizes.is_empty() else at_slot(i)
		var dim: Vector2 = shown(i) if slot_sizes.is_empty() else slot_sizes[i]
		var local := project_pixel(plane,dim,point)
		if Rect2(Vector2.ZERO,dim).has_point(local):
			var d := local-dim/2
			var distance := camera.position.distance_to(plane*Vector3(d.x,-d.y,0))
			if distance < nearest:
				nearest = distance
				found = i
	return found
