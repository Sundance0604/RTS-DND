extends RefCounted
const PAN_SPEED := 730.0
const TURN_SPEED := 1.65
const BORDER := 12.0
const ALT_KEYS := [KEY_W, KEY_A, KEY_S, KEY_D, KEY_Q, KEY_E]

static func is_camera_key(ev:InputEventKey) -> bool:
	return ev.alt_pressed and ev.keycode in ALT_KEYS

static func edge_pan(p:Vector2, size:Vector2) -> Vector2:
	if not Rect2(Vector2.ZERO,size).has_point(p): return Vector2.ZERO
	return Vector2(int(p.x>=size.x-BORDER)-int(p.x<BORDER), int(p.y<BORDER)-int(p.y>=size.y-BORDER))

static func sample(arena,dt:float) -> void:
	if arena.hud.chat.visible or not arena.get_window().has_focus(): return
	var pan := Input.get_vector("ui_left","ui_right","ui_down","ui_up")
	var turn := 0
	if Input.is_key_pressed(KEY_ALT):
		pan.x += int(Input.is_key_pressed(KEY_D))-int(Input.is_key_pressed(KEY_A))
		pan.y += int(Input.is_key_pressed(KEY_W))-int(Input.is_key_pressed(KEY_S))
		turn = int(Input.is_key_pressed(KEY_Q))-int(Input.is_key_pressed(KEY_E))
	var viewport:Viewport = arena.get_viewport()
	if arena.pointer_inside and not arena.hud.dragging:
		pan += edge_pan(viewport.get_mouse_position(), viewport.get_visible_rect().size)
	if turn != 0 or not pan.is_zero_approx():
		arena.pan_camera(pan.limit_length(1.0)*PAN_SPEED*dt,turn*TURN_SPEED*dt)
