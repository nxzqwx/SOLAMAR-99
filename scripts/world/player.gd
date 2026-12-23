class_name PlayerController
extends CharacterBody3D

@export var walk_speed: float = 4.35
@export var sprint_speed: float = 6.20
@export var jump_velocity: float = 6.15
@export var mouse_sensitivity: float = 0.0022
@export var stick_look_speed: float = 2.35
@export var gravity: float = 17.5
@export var interact_distance: float = 3.25
@export var allow_flashlight: bool = true

@onready var head: Node3D = $Head
@onready var camera: Camera3D = $Head/Camera3D
@onready var interact_ray: RayCast3D = $Head/Camera3D/InteractRay
@onready var flashlight: SpotLight3D = $Head/Camera3D/Flashlight
@onready var ground_ray: RayCast3D = $GroundRay

const NOKIA_PHONE_SCENE: PackedScene = preload("res://assets/models/nokia_phone.glb")
const FLASHLIGHT_HAND_SCENE: PackedScene = preload("res://assets/models/flashlight_handheld.glb")

var _pitch: float = 0.0
var _bob_time: float = 0.0
var _step_accum: float = 0.0
var _base_head_y: float = 1.62
var _current_target: Interactable = null
var _controls_locked: bool = false
var _external_lock: bool = false
var _flashlight_on: bool = false
var _coyote_timer: float = 0.0

var _joy_sprint_toggled: bool = false
var _r2_was_down: bool = false
var _l2_was_down: bool = false

var _held_anchor: Node3D = null
var _held_visual: Node3D = null
var _held_scene: PackedScene = null
var _held_item_name: String = ""

# Real 3D Handheld Props (3D Nokia renders on crisp post-PS1 layer so LCD text is razor-sharp while world stays PS1!)
var _phone_layer: CanvasLayer = null
var _phone_3d_vp: SubViewport = null
var _phone_hand_root: Node3D = null
var _phone_lcd_mesh: MeshInstance3D = null
var _phone_draw_t: float = 0.0

var _flash_hand_root: Node3D = null
var _flash_lens_mat: StandardMaterial3D = null
var _flash_draw_t: float = 0.0

var _sway_offset: Vector2 = Vector2.ZERO

signal hover_changed(prompt: String)
signal projectile_thrown(body: RigidBody3D)

func _ready() -> void:
	collision_layer = 0
	collision_mask = 3
	floor_max_angle = deg_to_rad(52.0)
	floor_snap_length = 0.25

	interact_ray.collision_mask = 5
	interact_ray.target_position = Vector3(0.0, 0.0, -interact_distance)
	interact_ray.enabled = true

	ground_ray.collision_mask = 1
	ground_ray.target_position = Vector3(0.0, -1.6, 0.0)
	ground_ray.enabled = true

	_held_anchor = Node3D.new()
	_held_anchor.name = "HeldItemAnchor"
	_held_anchor.position = Vector3(0.38, -0.30, -0.68)
	camera.add_child(_held_anchor)

	_setup_handheld_3d_props()

	_base_head_y = head.position.y
	if flashlight != null:
		flashlight.visible = true
		flashlight.light_energy = 0.0
	_flashlight_on = false

	Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	GameState.note_opened.connect(_on_ui_opened)
	GameState.note_closed.connect(_on_ui_closed)
	GameState.padlock_ui_opened.connect(_on_padlock_opened)
	GameState.padlock_ui_closed.connect(_on_padlock_closed)
	GameState.phone_state_changed.connect(_on_phone_state_changed)
	GameState.ending_triggered.connect(_on_ending_triggered)

func _setup_handheld_3d_props() -> void:
	# 1. REAL 3D HANDHELD 1999 NOKIA PHONE ON CRISP POST-PS1 LAYER (layer 15, ABOVE RetroOverlay layer 10!)
	# Renders the 3D Nokia into a transparent SubViewport, then displays it via a TextureRect with our subtle
	# retro VHS soft-blur shader so the background stays 100% transparent AND the phone blends into the PS1 world!
	_phone_layer = CanvasLayer.new()
	_phone_layer.name = "Phone3DOverlayLayer"
	_phone_layer.layer = 15
	add_child(_phone_layer)

	_phone_3d_vp = SubViewport.new()
	_phone_3d_vp.name = "Phone3DViewport"
	_phone_3d_vp.size = Vector2i(960, 720)
	_phone_3d_vp.transparent_bg = true
	_phone_3d_vp.own_world_3d = true
	_phone_3d_vp.handle_input_locally = false
	_phone_3d_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	_phone_layer.add_child(_phone_3d_vp)

	var vp_wrap: TextureRect = TextureRect.new()
	vp_wrap.name = "Phone3DContainer"
	vp_wrap.set_anchors_preset(Control.PRESET_FULL_RECT)
	vp_wrap.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	vp_wrap.stretch_mode = TextureRect.STRETCH_SCALE
	vp_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	vp_wrap.texture = _phone_3d_vp.get_texture()
	var p_sh: Shader = load("res://shaders/phone_soft_retro.gdshader") as Shader
	if p_sh != null:
		var p_mat: ShaderMaterial = ShaderMaterial.new()
		p_mat.shader = p_sh
		vp_wrap.material = p_mat
	_phone_layer.add_child(vp_wrap)

	# Soft tactile 3D lighting strictly for the handheld Nokia casing (never blows out in sun or vanishes in dark!)
	var p_env: WorldEnvironment = WorldEnvironment.new()
	var env_res: Environment = Environment.new()
	env_res.background_mode = Environment.BG_CLEAR_COLOR
	env_res.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env_res.ambient_light_color = Color(0.68, 0.72, 0.78)
	env_res.ambient_light_energy = 0.72
	p_env.environment = env_res
	_phone_3d_vp.add_child(p_env)

	var p_key_light: DirectionalLight3D = DirectionalLight3D.new()
	p_key_light.rotation_degrees = Vector3(-28.0, 26.0, 0.0)
	p_key_light.light_color = Color(1.0, 0.96, 0.90)
	p_key_light.light_energy = 0.85
	_phone_3d_vp.add_child(p_key_light)

	var p_cam: Camera3D = Camera3D.new()
	p_cam.name = "Phone3DCam"
	p_cam.current = true
	p_cam.fov = 58.0
	p_cam.near = 0.03
	p_cam.far = 4.0
	_phone_3d_vp.add_child(p_cam)

	_phone_hand_root = Node3D.new()
	_phone_hand_root.name = "HandheldNokiaRoot"
	_phone_hand_root.position = Vector3(0.24, -0.38, -0.22)
	_phone_hand_root.rotation_degrees = Vector3(-40.0, -18.0, -12.0)
	_phone_hand_root.scale = Vector3(1.18, 1.18, 1.18)
	_phone_hand_root.visible = false
	p_cam.add_child(_phone_hand_root)

	if NOKIA_PHONE_SCENE != null:
		var phone_vis: Node3D = NOKIA_PHONE_SCENE.instantiate() as Node3D
		phone_vis.name = "NokiaPhone3D"
		_phone_hand_root.add_child(phone_vis)
		_phone_lcd_mesh = _find_mesh_by_name(phone_vis, "NokiaLCDScreen")
		_disable_shadows_recursive(phone_vis)
		_apply_matte_nokia_materials(phone_vis)

	# 2. REAL 3D HANDHELD RETRO METALLIC FLASHLIGHT (Left Hand Viewmodel inside main PS1 3D camera!)
	_flash_hand_root = Node3D.new()
	_flash_hand_root.name = "HandheldFlashlightRoot"
	_flash_hand_root.position = Vector3(-0.28, -0.38, -0.18)
	_flash_hand_root.rotation_degrees = Vector3(-42.0, 10.0, 12.0)
	_flash_hand_root.scale = Vector3(1.12, 1.12, 1.12)
	_flash_hand_root.visible = false
	camera.add_child(_flash_hand_root)

	if FLASHLIGHT_HAND_SCENE != null:
		var fl_vis: Node3D = FLASHLIGHT_HAND_SCENE.instantiate() as Node3D
		fl_vis.name = "Flashlight3D"
		_flash_hand_root.add_child(fl_vis)
		_disable_shadows_recursive(fl_vis)
		var lens_m: MeshInstance3D = _find_mesh_by_name(fl_vis, "FlashLens")
		if lens_m != null:
			_flash_lens_mat = StandardMaterial3D.new()
			_flash_lens_mat.albedo_color = Color(1.0, 0.96, 0.84)
			_flash_lens_mat.emission_enabled = true
			_flash_lens_mat.emission = Color(1.0, 0.94, 0.78)
			_flash_lens_mat.emission_energy_multiplier = 0.0
			lens_m.material_override = _flash_lens_mat

func bind_nokia_lcd_texture(tex: Texture2D) -> void:
	if _phone_lcd_mesh == null or tex == null:
		return
	var mat: StandardMaterial3D = StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_texture = tex
	mat.albedo_color = Color(1.0, 1.0, 1.0)
	mat.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR
	_phone_lcd_mesh.material_override = mat

func _find_mesh_by_name(node: Node, target_name: String) -> MeshInstance3D:
	if node is MeshInstance3D and node.name.begins_with(target_name):
		return node as MeshInstance3D
	for child in node.get_children():
		var res: MeshInstance3D = _find_mesh_by_name(child, target_name)
		if res != null:
			return res
	return null

func _apply_matte_nokia_materials(node: Node) -> void:
	if node is MeshInstance3D:
		var mi: MeshInstance3D = node as MeshInstance3D
		if not mi.name.begins_with("NokiaLCDScreen"):
			var nm: String = mi.name
			var mat: StandardMaterial3D = StandardMaterial3D.new()
			mat.roughness = 0.88
			mat.metallic = 0.08
			if nm.begins_with("NokiaSilver") or nm.begins_with("NokiaNavi") or nm.begins_with("NokiaName"):
				mat.albedo_color = Color(0.42, 0.46, 0.52)
			elif nm.begins_with("NokiaKeyCall"):
				mat.albedo_color = Color(0.14, 0.42, 0.20)
			elif nm.begins_with("NokiaKeyEnd"):
				mat.albedo_color = Color(0.46, 0.14, 0.14)
			elif nm.begins_with("NokiaBtn"):
				mat.albedo_color = Color(0.24, 0.28, 0.36)
			elif nm.begins_with("NokiaBezel") or nm.begins_with("NokiaSpeaker"):
				mat.albedo_color = Color(0.05, 0.07, 0.08)
			else:
				mat.albedo_color = Color(0.10, 0.13, 0.20)
			mi.material_override = mat
	for child in node.get_children():
		_apply_matte_nokia_materials(child)

func _disable_shadows_recursive(node: Node) -> void:
	if node is GeometryInstance3D:
		(node as GeometryInstance3D).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	for child in node.get_children():
		_disable_shadows_recursive(child)

func _get_hud() -> Node:
	var scn: Node = get_tree().current_scene
	return scn.get_node_or_null("HUD") if scn != null else null

func set_look_angles(yaw_deg: float, pitch_deg: float) -> void:
	rotation_degrees.y = yaw_deg
	_pitch = deg_to_rad(clampf(pitch_deg, -78.0, 78.0))
	head.rotation.x = _pitch

func set_controls_locked(locked: bool) -> void:
	_external_lock = locked
	_controls_locked = _external_lock or GameState.is_ui_blocking()
	if _controls_locked:
		hover_changed.emit("")

func is_flashlight_on() -> bool:
	return _flashlight_on

func toggle_flashlight() -> void:
	if not allow_flashlight or flashlight == null:
		return
	_flashlight_on = not _flashlight_on
	flashlight.light_energy = 3.2 if _flashlight_on else 0.0
	if _flash_lens_mat != null:
		_flash_lens_mat.emission_energy_multiplier = 2.6 if _flashlight_on else 0.0
	AudioManager.play_sfx("sfx_padlock_click", -7.5, 1.35, 1.45)

func perform_jump() -> void:
	if _coyote_timer > 0.0 or is_on_floor():
		velocity.y = jump_velocity
		_coyote_timer = 0.0
		floor_snap_length = 0.0
		AudioManager.play_footstep(_detect_surface())

func has_held_item() -> bool:
	return _held_scene != null

func hold_throwable(item_name: String, prop_scene: PackedScene) -> void:
	if GameState.is_phone_open():
		GameState.set_phone_screen("closed")
	if _held_visual != null:
		_held_visual.queue_free()
		_held_visual = null
	_held_item_name = item_name
	_held_scene = prop_scene
	if prop_scene != null and _held_anchor != null:
		_held_visual = prop_scene.instantiate() as Node3D
		_held_visual.scale = Vector3(0.88, 0.88, 0.88)
		_held_anchor.add_child(_held_visual)
	AudioManager.play_sfx("sfx_paper", -6.0, 0.85, 0.95)
	_emit_active_prompt()

func throw_held_item() -> RigidBody3D:
	if _held_scene == null:
		return null
	var scene_to_spawn: PackedScene = _held_scene
	_held_scene = null
	_held_item_name = ""
	if _held_visual != null:
		_held_visual.queue_free()
		_held_visual = null

	var rb: RigidBody3D = RigidBody3D.new()
	rb.name = "ThrownBuffetProp"
	rb.collision_layer = 8
	rb.collision_mask = 1
	rb.mass = 0.65
	rb.gravity_scale = 0.80
	var vis: Node3D = scene_to_spawn.instantiate() as Node3D
	rb.add_child(vis)
	var cs: CollisionShape3D = CollisionShape3D.new()
	var sph: SphereShape3D = SphereShape3D.new()
	sph.radius = 0.13
	cs.shape = sph
	rb.add_child(cs)

	var forward: Vector3 = -camera.global_transform.basis.z.normalized()
	get_tree().current_scene.add_child(rb)
	rb.global_position = camera.global_position + forward * 0.72 + Vector3(0.0, -0.08, 0.0)
	rb.linear_velocity = forward * 13.5 + Vector3.UP * 2.4
	rb.angular_velocity = Vector3(randf_range(-8.0, 8.0), randf_range(-6.0, 6.0), randf_range(-8.0, 8.0))
	AudioManager.play_sfx("sfx_paper", -4.5, 0.68, 0.78)
	projectile_thrown.emit(rb)
	_emit_active_prompt()
	return rb

func _emit_active_prompt() -> void:
	if GameState.is_phone_open():
		hover_changed.emit("")
		return
	if _current_target != null:
		hover_changed.emit("INTERACT")
	elif _held_scene != null:
		hover_changed.emit("THROW")
	else:
		hover_changed.emit("")

func _on_ui_opened(_id: String) -> void:
	_controls_locked = true
	hover_changed.emit("")

func _on_ui_closed(_id: String) -> void:
	if not _external_lock and not GameState.is_ui_blocking():
		_controls_locked = false
		_emit_active_prompt()

func _on_padlock_opened(_room_num: int) -> void:
	_controls_locked = true
	hover_changed.emit("")

func _on_padlock_closed() -> void:
	if not _external_lock and not GameState.is_ui_blocking():
		_controls_locked = false
		_emit_active_prompt()

func _on_phone_state_changed(_mode: String) -> void:
	_controls_locked = _external_lock or GameState.is_ui_blocking()
	_emit_active_prompt()

func _on_ending_triggered() -> void:
	_external_lock = true
	_controls_locked = true
	hover_changed.emit("")

func _unhandled_input(event: InputEvent) -> void:
	if GameState.is_reading_note:
		if event.is_action_pressed("interact") or event.is_action_pressed("ui_cancel"):
			GameState.close_note()
		return
	if GameState.is_padlock_open:
		if event.is_action_pressed("ui_cancel"):
			GameState.close_padlock_ui()
		return

	if _controls_locked or _external_lock:
		return

	var hud_node: Node = _get_hud()

	# Pull out / navigate / stow 3D Handheld Nokia Phone!
	if event is InputEventKey:
		var pke: InputEventKey = event as InputEventKey
		if pke.pressed and not pke.echo:
			if pke.keycode == KEY_C:
				GameState.toggle_phone()
				return
			elif pke.keycode == KEY_G or pke.keycode == KEY_TAB:
				GameState.open_phone_uploads()
				return
			elif GameState.is_phone_open():
				if pke.keycode == KEY_1 or pke.keycode == KEY_KP_1:
					GameState.set_phone_screen("translate")
					return
				elif pke.keycode == KEY_2 or pke.keycode == KEY_KP_2:
					GameState.set_phone_screen("uploads")
					return
				elif GameState.phone_screen == "home":
					if pke.keycode == KEY_UP or pke.keycode == KEY_DOWN:
						if hud_node != null and hud_node.has_method("toggle_phone_home_selection"):
							hud_node.call("toggle_phone_home_selection")
						return
					elif pke.keycode == KEY_ENTER or pke.keycode == KEY_KP_ENTER:
						if hud_node != null and hud_node.has_method("confirm_phone_home_selection"):
							hud_node.call("confirm_phone_home_selection")
						return
				elif GameState.phone_screen == "translate":
					if pke.keycode == KEY_Z or pke.keycode == KEY_EQUAL or pke.keycode == KEY_UP:
						GameState.step_phone_zoom(1)
						return
					elif pke.keycode == KEY_Q or pke.keycode == KEY_MINUS or pke.keycode == KEY_DOWN:
						GameState.step_phone_zoom(-1)
						return
				elif GameState.phone_screen == "uploads":
					if pke.keycode == KEY_LEFT or pke.keycode == KEY_Q:
						if hud_node != null and hud_node.has_method("step_phone_sms"):
							hud_node.call("step_phone_sms", -1)
						return
					elif pke.keycode == KEY_RIGHT or pke.keycode == KEY_E:
						if hud_node != null and hud_node.has_method("step_phone_sms"):
							hud_node.call("step_phone_sms", 1)
						return

	if event is InputEventMouseButton:
		var mb: InputEventMouseButton = event as InputEventMouseButton
		if mb.pressed:
			if mb.button_index == MOUSE_BUTTON_RIGHT:
				GameState.toggle_phone()
				return
			elif mb.button_index == MOUSE_BUTTON_WHEEL_UP and GameState.is_phone_open():
				if GameState.phone_screen == "translate":
					GameState.step_phone_zoom(1)
				elif GameState.phone_screen == "home" and hud_node != null:
					hud_node.call("toggle_phone_home_selection")
				elif GameState.phone_screen == "uploads" and hud_node != null:
					hud_node.call("step_phone_sms", -1)
				return
			elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and GameState.is_phone_open():
				if GameState.phone_screen == "translate":
					GameState.step_phone_zoom(-1)
				elif GameState.phone_screen == "home" and hud_node != null:
					hud_node.call("toggle_phone_home_selection")
				elif GameState.phone_screen == "uploads" and hud_node != null:
					hud_node.call("step_phone_sms", 1)
				return
			elif mb.button_index == MOUSE_BUTTON_LEFT:
				if Input.get_mouse_mode() != Input.MOUSE_MODE_CAPTURED:
					Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
				elif GameState.phone_screen == "home":
					if hud_node != null and hud_node.has_method("confirm_phone_home_selection"):
						hud_node.call("confirm_phone_home_selection")
				elif GameState.phone_screen == "translate":
					GameState.phone_scan_requested.emit()
				elif GameState.phone_screen == "uploads":
					if hud_node != null and hud_node.has_method("step_phone_sms"):
						hud_node.call("step_phone_sms", 1)
				elif _held_scene != null:
					throw_held_item()
				elif _current_target != null:
					_current_target.interact(self)
				return

	if event is InputEventJoypadButton:
		var jb: InputEventJoypadButton = event as InputEventJoypadButton
		if jb.pressed:
			if jb.button_index == JOY_BUTTON_LEFT_STICK:
				_joy_sprint_toggled = not _joy_sprint_toggled
				return
			elif jb.button_index == JOY_BUTTON_BACK:
				GameState.open_phone_uploads()
				return
			elif GameState.is_phone_open():
				if jb.button_index == JOY_BUTTON_DPAD_UP:
					if GameState.phone_screen == "home" and hud_node != null:
						hud_node.call("toggle_phone_home_selection")
					elif GameState.phone_screen == "translate":
						GameState.step_phone_zoom(1)
					return
				elif jb.button_index == JOY_BUTTON_DPAD_DOWN:
					if GameState.phone_screen == "home" and hud_node != null:
						hud_node.call("toggle_phone_home_selection")
					elif GameState.phone_screen == "translate":
						GameState.step_phone_zoom(-1)
					return
				elif jb.button_index == JOY_BUTTON_DPAD_LEFT and GameState.phone_screen == "uploads" and hud_node != null:
					hud_node.call("step_phone_sms", -1)
					return
				elif jb.button_index == JOY_BUTTON_DPAD_RIGHT and GameState.phone_screen == "uploads" and hud_node != null:
					hud_node.call("step_phone_sms", 1)
					return
			if jb.button_index == JOY_BUTTON_RIGHT_SHOULDER:
				if GameState.phone_screen == "translate":
					GameState.phone_scan_requested.emit()
				elif _held_scene != null:
					throw_held_item()
				return

	if event is InputEventMouseMotion and Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
		var mm: InputEventMouseMotion = event as InputEventMouseMotion
		rotate_y(-mm.relative.x * mouse_sensitivity)
		_pitch = clampf(_pitch - mm.relative.y * mouse_sensitivity, deg_to_rad(-78.0), deg_to_rad(78.0))
		head.rotation.x = _pitch
		_sway_offset.x = clampf(_sway_offset.x - mm.relative.x * 0.00018, -0.014, 0.014)
		_sway_offset.y = clampf(_sway_offset.y + mm.relative.y * 0.00014, -0.012, 0.012)
	elif event.is_action_pressed("ui_cancel"):
		if GameState.phone_screen == "translate" or GameState.phone_screen == "uploads":
			GameState.set_phone_screen("home")
		elif GameState.phone_screen == "home":
			GameState.set_phone_screen("closed")
		elif Input.get_mouse_mode() == Input.MOUSE_MODE_CAPTURED:
			Input.set_mouse_mode(Input.MOUSE_MODE_VISIBLE)
		else:
			Input.set_mouse_mode(Input.MOUSE_MODE_CAPTURED)
	elif event.is_action_pressed("jump"):
		perform_jump()
	elif event.is_action_pressed("interact"):
		if GameState.phone_screen == "home":
			if hud_node != null and hud_node.has_method("confirm_phone_home_selection"):
				hud_node.call("confirm_phone_home_selection")
		elif GameState.phone_screen == "translate":
			GameState.phone_scan_requested.emit()
		elif GameState.phone_screen == "uploads":
			if hud_node != null and hud_node.has_method("step_phone_sms"):
				hud_node.call("step_phone_sms", 1)
		elif _current_target != null:
			_current_target.interact(self)
		elif _held_scene != null:
			throw_held_item()
	elif event.is_action_pressed("flashlight"):
		toggle_flashlight()

func _read_gamepad_axes() -> Dictionary:
	var pads: Array[int] = Input.get_connected_joypads()
	if pads.is_empty():
		return {"move": Vector2.ZERO, "look": Vector2.ZERO, "r2": 0.0, "l2": 0.0}
	var dev: int = pads[0]
	var move_v: Vector2 = Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_LEFT_X),
		Input.get_joy_axis(dev, JOY_AXIS_LEFT_Y)
	)
	var look_v: Vector2 = Vector2(
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_X),
		Input.get_joy_axis(dev, JOY_AXIS_RIGHT_Y)
	)
	var r2_v: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_RIGHT)
	var l2_v: float = Input.get_joy_axis(dev, JOY_AXIS_TRIGGER_LEFT)
	return {"move": move_v, "look": look_v, "r2": r2_v, "l2": l2_v}

func _update_handheld_3d_animations(delta: float) -> void:
	_sway_offset = _sway_offset.lerp(Vector2.ZERO, clampf(delta * 8.0, 0.0, 1.0))
	var bob_x: float = cos(_bob_time * 0.5) * 0.0045
	var bob_y: float = sin(_bob_time) * 0.0055

	# 1. Smoothly whip out / stow crisp 3D Nokia Phone in Right Hand!
	var phone_target: float = 1.0 if GameState.is_phone_open() else 0.0
	_phone_draw_t = lerpf(_phone_draw_t, phone_target, clampf(delta * 11.5, 0.0, 1.0))
	var phone_vis_now: bool = _phone_draw_t > 0.02
	if _phone_3d_vp != null:
		_phone_3d_vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS if phone_vis_now else SubViewport.UPDATE_DISABLED
	if _phone_layer != null:
		_phone_layer.visible = phone_vis_now
	if _phone_hand_root != null:
		_phone_hand_root.visible = phone_vis_now
		if phone_vis_now:
			var stowed_pos: Vector3 = Vector3(0.22, -0.34, -0.22)
			var held_pos: Vector3 = Vector3(0.088, -0.022, -0.215) if GameState.phone_screen == "uploads" else Vector3(0.112, -0.032, -0.238)
			var stowed_rot: Vector3 = Vector3(-42.0, -22.0, -14.0)
			var held_rot: Vector3 = Vector3(3.0, -9.0, 1.2) if GameState.phone_screen == "uploads" else Vector3(2.0, -12.0, 1.5)
			var p: Vector3 = stowed_pos.lerp(held_pos, _phone_draw_t)
			p.x += _sway_offset.x + bob_x
			p.y += _sway_offset.y + bob_y
			_phone_hand_root.position = p
			_phone_hand_root.rotation_degrees = stowed_rot.lerp(held_rot, _phone_draw_t)

	# 2. Smoothly whip out / stow 3D Handheld Flashlight in Left Hand!
	var fl_target: float = 1.0 if _flashlight_on else 0.0
	_flash_draw_t = lerpf(_flash_draw_t, fl_target, clampf(delta * 12.0, 0.0, 1.0))
	if _flash_hand_root != null:
		_flash_hand_root.visible = _flash_draw_t > 0.02
		if _flash_hand_root.visible:
			var f_stowed_p: Vector3 = Vector3(-0.26, -0.36, -0.16)
			var f_held_p: Vector3 = Vector3(-0.155, -0.118, -0.245)
			var f_stowed_r: Vector3 = Vector3(-44.0, 12.0, 14.0)
			var f_held_r: Vector3 = Vector3(3.0, -4.0, 3.0)
			var fp: Vector3 = f_stowed_p.lerp(f_held_p, _flash_draw_t)
			fp.x += _sway_offset.x * 0.85 - bob_x
			fp.y += _sway_offset.y * 0.85 + bob_y
			_flash_hand_root.position = fp
			_flash_hand_root.rotation_degrees = f_stowed_r.lerp(f_held_r, _flash_draw_t)

func _physics_process(delta: float) -> void:
	var pad: Dictionary = _read_gamepad_axes()

	var l2_down: bool = float(pad["l2"]) > 0.45
	if l2_down and not _l2_was_down and not _external_lock and not GameState.is_reading_note and not GameState.is_padlock_open and not GameState.ending_reached:
		GameState.toggle_phone()
	_l2_was_down = l2_down

	_update_handheld_3d_animations(delta)

	if _controls_locked or _external_lock or GameState.is_ui_blocking():
		velocity.x = lerpf(velocity.x, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		velocity.z = lerpf(velocity.z, 0.0, clampf(delta * 10.0, 0.0, 1.0))
		if not is_on_floor():
			velocity.y -= gravity * delta
		move_and_slide()
		return

	if is_on_floor():
		_coyote_timer = 0.12
		if velocity.y < 0.0:
			velocity.y = -0.1
		floor_snap_length = 0.25
	else:
		_coyote_timer = maxf(0.0, _coyote_timer - delta)
		velocity.y -= gravity * delta
		if velocity.y > 0.0:
			floor_snap_length = 0.0

	var r2_down: bool = float(pad["r2"]) > 0.45
	if r2_down and not _r2_was_down:
		perform_jump()
	_r2_was_down = r2_down

	var look_v: Vector2 = pad["look"] as Vector2
	if look_v.length() > 0.15:
		var lmag: float = clampf((look_v.length() - 0.15) / 0.85, 0.0, 1.0)
		var ldir: Vector2 = look_v.normalized() * pow(lmag, 1.45)
		var cam_mult: float = 0.72 if GameState.phone_screen == "translate" else 1.0
		rotate_y(-ldir.x * stick_look_speed * cam_mult * delta)
		_pitch = clampf(_pitch - ldir.y * stick_look_speed * 0.82 * cam_mult * delta, deg_to_rad(-78.0), deg_to_rad(78.0))
		head.rotation.x = _pitch

	var key_x: float = Input.get_axis("move_left", "move_right")
	var key_z: float = Input.get_axis("move_forward", "move_back")
	var key_vec: Vector2 = Vector2(key_x, key_z)

	var joy_vec: Vector2 = pad["move"] as Vector2
	var joy_len: float = joy_vec.length()
	var analog_strength: float = 0.0
	var input_2d: Vector2 = Vector2.ZERO

	if key_vec.length_squared() > 0.01:
		input_2d = key_vec.normalized()
		analog_strength = 1.0
	elif joy_len > 0.14:
		analog_strength = clampf((joy_len - 0.14) / 0.86, 0.0, 1.0)
		input_2d = joy_vec.normalized()
	else:
		_joy_sprint_toggled = false

	var move_dir: Vector3 = (transform.basis * Vector3(input_2d.x, 0.0, input_2d.y))
	move_dir.y = 0.0
	if move_dir.length_squared() > 0.001:
		move_dir = move_dir.normalized()

	var is_sprinting: bool = Input.is_action_pressed("sprint") or _joy_sprint_toggled
	var target_spd: float = 0.0
	if analog_strength > 0.0:
		if is_sprinting and analog_strength > 0.55 and GameState.phone_screen != "translate":
			target_spd = lerpf(walk_speed, sprint_speed, clampf((analog_strength - 0.55) / 0.45, 0.0, 1.0))
		else:
			target_spd = lerpf(0.85, walk_speed, pow(analog_strength, 1.25))

	var accel: float = 12.0 if move_dir.length_squared() > 0.001 else 10.0
	velocity.x = lerpf(velocity.x, move_dir.x * target_spd, clampf(delta * accel, 0.0, 1.0))
	velocity.z = lerpf(velocity.z, move_dir.z * target_spd, clampf(delta * accel, 0.0, 1.0))
	move_and_slide()

	var horiz_speed: float = Vector2(velocity.x, velocity.z).length()
	if is_on_floor() and horiz_speed > 0.35:
		var bob_freq: float = lerpf(4.2, 8.2, clampf(horiz_speed / sprint_speed, 0.0, 1.0))
		var bob_amp: float = lerpf(0.016, 0.044, clampf(horiz_speed / walk_speed, 0.0, 1.0))
		_bob_time += delta * bob_freq
		head.position.y = lerpf(head.position.y, _base_head_y + sin(_bob_time) * bob_amp, clampf(delta * 12.0, 0.0, 1.0))
		_step_accum += horiz_speed * delta
		if _step_accum >= 1.95:
			_step_accum = 0.0
			AudioManager.play_footstep(_detect_surface())
	else:
		head.position.y = lerpf(head.position.y, _base_head_y, clampf(delta * 8.0, 0.0, 1.0))

	if _held_anchor != null and _held_visual != null:
		_held_anchor.position.y = -0.30 + sin(_bob_time * 0.9) * 0.012
		_held_anchor.visible = not GameState.is_phone_open()

	_update_interact_hover()

func _detect_surface() -> String:
	if ground_ray.is_colliding():
		var col_obj: Object = ground_ray.get_collider()
		if col_obj is Node:
			var n: Node = col_obj as Node
			var nm: String = n.name.to_lower()
			var pnm: String = n.get_parent().name.to_lower() if n.get_parent() != null else ""
			var comb: String = nm + " " + pnm
			if comb.contains("pier") or comb.contains("bridge") or comb.contains("boardwalk"):
				return "wood"
			if comb.contains("lawn") or comb.contains("palmisland") or comb.contains("grass"):
				return "grass"
			if comb.contains("hallway") or comb.contains("backrooms") or comb.contains("r401") or comb.contains("r403") or comb.contains("broom"):
				if global_position.y < -20.2 or global_position.y > -1.0:
					return "carpet"
				return "stone"
			if comb.contains("sand") or comb.contains("beach"):
				return "sand"
	return "stone"

func _update_interact_hover() -> void:
	var found: Interactable = null
	if interact_ray.is_colliding():
		var hit: Object = interact_ray.get_collider()
		if hit is Interactable:
			var it: Interactable = hit as Interactable
			if it.enabled:
				found = it
	if found != _current_target:
		_current_target = found
		_emit_active_prompt()
