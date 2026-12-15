extends CharacterBody3D

@export var speed: float = 4.5
@export var jump_velocity: float = 4.5
@export var mouse_sensitivity: float = 0.006
@export var facing_offset: float = 0.0
var gravity: float = ProjectSettings.get_setting("physics/3d/default_gravity")
@onready var spring_arm: SpringArm3D = $SpringArm3D
@onready var character: Node3D = $CharacterModel
@onready var animator: AnimationPlayer = $CharacterModel/AnimationPlayer
var idle_anim: StringName
var walk_anim: StringName
var crouch_anim: StringName
var jump_anim: StringName
var base_scale: Vector3
var standing_height: float = 0.0
var standing_y: float = 0.0
var capsule: CapsuleShape3D
var crouch_walk_anim: StringName

func _ready():
	spring_arm.position = Vector3(0, 1.0, 0)
	spring_arm.rotation = Vector3(deg_to_rad(-52), 0, 0)
	spring_arm.spring_length = 4.5
	spring_arm.collision_mask = 0
	$SpringArm3D/Camera3D.fov = 65.0
	$SpringArm3D/Camera3D.make_current()
	$MeshInstance3D.hide()
	base_scale = character.scale
	var collider = $CollisionShape3D
	if collider.shape is CapsuleShape3D:
		capsule = collider.shape.duplicate() as CapsuleShape3D
		collider.shape = capsule
		standing_height = capsule.height
		standing_y = collider.position.y
	crouch_walk_anim = find_clip(["crouchfwd", "crouchwalk"])
	idle_anim = find_clip(["idle"])
	walk_anim = find_clip(["walkfwd", "jogfwd", "runfwd"])
	crouch_anim = find_clip(["crouchidle", "idlecrouch", "crouch"])
	jump_anim = find_clip(["jump", "jumpstart"])
	for clip in [idle_anim, walk_anim, crouch_anim, crouch_walk_anim]:
		if clip != &"":
			animator.get_animation(clip).loop_mode = Animation.LOOP_LINEAR
	var extra = get_node_or_null("AnimationPlayer")
	if extra is AnimationPlayer:
		extra.stop()
		extra.active = false
	style_character()
	play_clip(idle_anim)

func find_clip(targets: Array) -> StringName:
	for target in targets:
		for clip in animator.get_animation_list():
			var clean = String(clip).to_lower().replace("|", "/").get_file().replace("_", "").replace("-", "").replace(" ", "")
			if clean == target:
				return clip
	return &""

func play_clip(clip: StringName):
	if clip != &"" and animator.current_animation != clip:
		animator.play(clip, 0.18)

func style_character():
	for node in character.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		for i in range(node.mesh.get_surface_count()):
			var source = node.get_active_material(i)
			if not source is StandardMaterial3D:
				continue
			var mat = source.duplicate() as StandardMaterial3D
			var c = mat.albedo_color
			if c.b > c.r * 1.15:
				mat.albedo_color = Color(0.12, 0.15, 0.18, c.a)
			else:
				mat.albedo_color = Color(0.19, 0.32, 0.43, c.a)
			mat.metallic = 0.0
			mat.roughness = 0.85
			node.set_surface_override_material(i, mat)

func _input(event):
	if not is_physics_processing():
		return
	if event is InputEventMouseButton and event.pressed:
		if event.button_index == MOUSE_BUTTON_WHEEL_UP:
			spring_arm.spring_length = maxf(2.5, spring_arm.spring_length - 0.4)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN:
			spring_arm.spring_length = minf(8.0, spring_arm.spring_length + 0.4)
	if event is InputEventMouseMotion and not Input.is_physical_key_pressed(KEY_ALT):
		spring_arm.rotation.y -= event.relative.x * mouse_sensitivity
		spring_arm.rotation.x = clampf(spring_arm.rotation.x - event.relative.y * mouse_sensitivity, deg_to_rad(-80), deg_to_rad(-25))

func _physics_process(delta):
	var covering = Input.is_physical_key_pressed(KEY_C)
	if capsule != null:
		var low = maxf(capsule.radius * 2.0, standing_height * 0.55)
		if not covering and capsule.height < standing_height:
			var test_shape = capsule.duplicate() as CapsuleShape3D
			test_shape.height = standing_height
			var query = PhysicsShapeQueryParameters3D.new()
			query.shape = test_shape
			query.transform = global_transform * Transform3D(Basis.IDENTITY, Vector3($CollisionShape3D.position.x, standing_y + 0.05, $CollisionShape3D.position.z))
			query.exclude = [get_rid()]
			query.collision_mask = collision_mask
			covering = not get_world_3d().direct_space_state.intersect_shape(query, 1).is_empty()
		capsule.height = low if covering else standing_height
		$CollisionShape3D.position.y = standing_y - (standing_height - capsule.height) * 0.5
	if not is_on_floor():
		velocity.y -= gravity * delta
	elif Input.is_physical_key_pressed(KEY_SPACE) and not covering:
		velocity.y = jump_velocity
	var input_dir = Vector2(int(Input.is_physical_key_pressed(KEY_D)) - int(Input.is_physical_key_pressed(KEY_A)), int(Input.is_physical_key_pressed(KEY_S)) - int(Input.is_physical_key_pressed(KEY_W)))
	var direction = (Basis(Vector3.UP, spring_arm.global_rotation.y) * Vector3(input_dir.x, 0, input_dir.y)).normalized()
	if covering:
		direction *= 0.35
	velocity.x = direction.x * speed
	velocity.z = direction.z * speed
	if direction.length() > 0.1:
		character.rotation.y = lerp_angle(character.rotation.y, atan2(direction.x, direction.z) + deg_to_rad(facing_offset), minf(delta * 10.0, 1.0))
	move_and_slide()
	var target_scale = base_scale
	if covering:
		if direction.length() > 0.01 and crouch_walk_anim != &"":
			play_clip(crouch_walk_anim)
		elif crouch_anim != &"":
			play_clip(crouch_anim)
		else:
			play_clip(idle_anim)
			target_scale.y *= 0.65
	elif not is_on_floor():
		play_clip(jump_anim)
	elif direction.length() > 0.1:
		play_clip(walk_anim)
	else:
		play_clip(idle_anim)
	character.scale = character.scale.lerp(target_scale, minf(delta * 12.0, 1.0))
