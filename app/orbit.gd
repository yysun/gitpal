# Project fixed tangent planes. Every pose is resolved from the current window,
# so neither fitting nor pointer mapping accumulates transform error.
extends Node3D

const SIZES = [Vector2(314,620), Vector2(720,684), Vector2(314,620)]
const ANGLE = 0.407
const RADIUS = 1300.0
const OVERVIEW = -1
var camera := Camera3D.new()
var surfaces := []
var stable := view(OVERVIEW)
var target := stable
var pose := Vector4.ZERO
var start := Vector4.ZERO
var moving := false
var elapsed := 0.0
var reduced := false

func view(panel: int, zoom := 1.0, anchor := Vector2(0.5,0.5), fill := false) -> Dictionary:
	return {"panel":panel, "zoom":zoom, "anchor":anchor, "fill":fill}

func _ready():
	add_child(camera)
	camera.far = 5000
	camera.current = true
	apply(resolve(stable))

func mount(i: int, panel: Control):
	var vp := SubViewport.new()
	vp.size = SIZES[i]
	vp.transparent_bg = true
	vp.render_target_update_mode = SubViewport.UPDATE_ONCE
	add_child(vp)
	panel.size = SIZES[i]
	vp.add_child(panel)
	var plane := MeshInstance3D.new()
	plane.mesh = QuadMesh.new()
	plane.mesh.size = SIZES[i]
	plane.rotation.y = (1-i)*ANGLE
	plane.position = -plane.basis.z * RADIUS
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.albedo_texture = vp.get_texture()
	plane.material_override = mat
	add_child(plane)
	surfaces.append(plane)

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
	var ratio: Vector2 = space() / SIZES[i]
	if not state.fill:
		# Leave the neighbors visible at the sides. Height has little to spare.
		ratio *= Vector2(0.86,0.95)
	var scale_factor: float = minf(ratio.x,ratio.y) * state.zoom
	var overflow: Vector2 = (SIZES[i] - space()/scale_factor).max(Vector2.ZERO)
	var shift: Vector2 = overflow * (state.anchor - Vector2(0.5,0.5))
	return Vector4(i-1, scale_factor, shift.x, shift.y)

func apply(p: Vector4, tilt := 0.0):
	pose = p
	camera.rotation = Vector3(tilt,-p.x*ANGLE,0)
	camera.position = camera.basis * Vector3(p.z,-p.w,0)
	camera.fov = rad_to_deg(2*atan(get_viewport().get_visible_rect().size.y/(2*RADIUS*p.y)))

func go(state: Dictionary):
	target = state
	start = pose
	elapsed = 0
	moving = true
	if reduced or pose.is_equal_approx(resolve(state)):
		finish()

func finish():
	stable = target
	moving = false
	apply(resolve(stable))

func cancel():
	target = stable
	finish()

func _process(delta):
	if moving:
		elapsed += delta
		var t := minf(elapsed/0.20,1)
		if t >= 1:
			finish()
		else:
			apply(start.lerp(resolve(target),1-pow(1-t,3)))

func pixel(i: int, point: Vector2) -> Vector2:
	var plane = surfaces[i]
	var ray := camera.project_ray_normal(point)
	var hit = Plane(plane.basis.z, plane.position).intersects_ray(camera.position,ray)
	if hit == null:
		return Vector2(-10000,-10000)
	var local: Vector3 = plane.to_local(hit)
	return SIZES[i]/2 + Vector2(local.x,-local.y)

func screen(i: int, point: Vector2) -> Vector2:
	var d: Vector2 = point - SIZES[i]/2
	return camera.unproject_position(surfaces[i].to_global(Vector3(d.x,-d.y,0)))

func hit(point: Vector2) -> int:
	for i in 3:
		if Rect2(Vector2.ZERO,SIZES[i]).has_point(pixel(i,point)):
			return i
	return OVERVIEW
