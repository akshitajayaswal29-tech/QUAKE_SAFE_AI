extends Node3D

@onready var player = $Player
@onready var cam = $Player/SpringArm3D/Camera3D
@onready var body = $Player/MeshInstance3D
@onready var spot = $SafeSpot
@onready var emergency_light = $DirectionalLight3D

const MINT = Color(0.30, 0.95, 0.75)
const ORANGE = Color(1.0, 0.65, 0.35)
const RED = Color(1.0, 0.35, 0.35)
const DARK = Color(0.025, 0.035, 0.045)
var visual_clock: float = 0.0
var original_body_scale: Vector3
var menu_camera_rotation: Vector3

@export var ai_endpoint: String = "http://127.0.0.1:8000/feedback"
var quiz_answers = []
var recovery_answers = []

const SAVE_PATH = "user://quake_progress.cfg"
const LEVEL_NAMES = ["First Tremor", "Rising Pressure", "The Big One"]
const PREP = [10.0, 5.0, 3.0]
const DURATIONS = [15.0, 18.0, 20.0]
const REQUIRED_SCORE = [60, 75, 85]
const REQUIRED_QUIZ = [2, 2, 3]
const DEBRIS_INTERVAL = [1.2, 0.8, 0.55]
const SHAKE = [0.05, 0.08, 0.12]
const AFTERSHOCK_DURATION = 7.0
var aftermath_active = false
var aftermath_score = 0
var aftermath_index = 0
var aftermath_marker: Label3D
var aftermath_panel: Control
var aftermath_wait = false
var aftermath_tasks = [
	["SURROUNDINGS CHECK", "Shaking has stopped. What should you do first?", ["Check for hazards and injuries", "Rush outside without checking", "Ignore the surroundings"], 0],
	["EXIT CHECK", "The usual exit is obstructed. What is safest?", ["Force your way through", "Follow a clear safe exit route", "Use an elevator"], 1],
	["UTILITY HAZARD", "You notice a damaged electrical cable. What should you do?", ["Touch it to check", "Move it aside", "Keep away and alert responsible personnel"], 2],
	["AFTERSHOCK CHECK", "Shaking starts again. What should you do?", ["Drop, Cover and Hold On", "Run toward the exit", "Stand near glass"], 0]
]
var shelter_positions: Array[Vector3] = []
var shelter_labels: Array[Label3D] = []
var flicker_clock: float = 0.0
var flicker_factor: float = 1.0
var aftershock = false
var recovery = 0.0
var intensity_bar: ProgressBar
var intensity_label: Label
var navigation_label: Label
var shelter_marker: Label3D
var furniture_visuals = []
var furniture_origins = []
var dust: CPUParticles3D
var level = 1
var unlocked = 1
var best_scores = [0, 0, 0]
var completed = [false, false, false]
var duration = 15.0
var level_screen: Control
var started = false
var game_over = false
var table_built = false

var lives = 3
var warning = 5.0
var time_left = 15.0
var safety_score = 0.0
var cover_time = 0.0
var spawn_timer = 0.0

var floor_y = 0.0
var mission_spawn := Vector3.ZERO
var spawn_wait := 0.0
var body_y = 0.0
var rocks = []

var original_light_color: Color
var original_light_energy: float

var hud_layer: CanvasLayer
var menu: Control
var hud: PanelContainer
var sound: AudioStreamPlayer

var health_bar: ProgressBar
var timer_bar: ProgressBar
var score_bar: ProgressBar

var health_label: Label
var timer_label: Label
var score_label: Label
var status_label: Label
var instruction_label: Label

var quiz_index = 0
var quiz_score = 0
var quiz_screen: Control

var questions = [
	{
		"question": "What should you do when shaking begins?",
		"answers": [
			"Drop, Cover and Hold On",
			"Stand beside a window",
			"Use the elevator"
		],
		"correct": 0,
		"explanation": "Protect your head and neck under nearby sturdy shelter."
	},
	{
		"question": "What should you do after shaking stops?",
		"answers": [
			"Ignore possible aftershocks",
			"Check for hazards and follow safe exit guidance",
			"Use the elevator immediately"
		],
		"correct": 1,
		"explanation": "Stay alert for hazards and possible aftershocks."
	},
	{
		"question": "What if another earthquake begins?",
		"answers": [
			"Stand near glass",
			"Ignore the shaking",
			"Drop, Cover and Hold On again"
		],
		"correct": 2,
		"explanation": "Use the same protective response during aftershocks."
	}
]


func _ready():
	load_progress()
	body_y = body.position.y
	original_body_scale = body.scale
	menu_camera_rotation = cam.rotation
	polish_lighting()

	original_light_color = emergency_light.light_color
	original_light_energy = emergency_light.light_energy

	hud_layer = CanvasLayer.new()
	add_child(hud_layer)

	make_sound()
	create_hud()
	create_menu()

	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	call_deferred("resume_selected_level")
	setup_exploration()


# =====================================
# UI HELPERS
# =====================================

func make_label(value, font_size, color):
	var item = Label.new()
	item.text = value
	item.add_theme_font_size_override("font_size", font_size)
	item.add_theme_color_override("font_color", color)
	return item


func centered_label(value, font_size, color):
	var item = make_label(value, font_size, color)
	item.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	item.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	item.custom_minimum_size.x = 420
	return item


func make_style(color, border_color):
	var style = StyleBoxFlat.new()
	style.bg_color = color

	style.corner_radius_top_left = 5
	style.corner_radius_top_right = 5
	style.corner_radius_bottom_left = 5
	style.corner_radius_bottom_right = 5

	style.border_width_left = 1
	style.border_width_right = 1
	style.border_width_top = 1
	style.border_width_bottom = 1
	style.border_color = border_color
	style.shadow_color = Color(0, 0, 0, 0.22)
	style.shadow_size = 3
	style.shadow_offset = Vector2(0, 2)

	style.content_margin_left = 16
	style.content_margin_right = 16
	style.content_margin_top = 10
	style.content_margin_bottom = 10

	return style


func make_button(value):
	var button = Button.new()
	button.text = value
	button.custom_minimum_size = Vector2(420, 44)
	button.add_theme_font_size_override("font_size", 18)

	button.add_theme_stylebox_override(
		"normal",
		make_style(Color(0.075, 0.095, 0.115), Color(0.35, 0.43, 0.45))
	)

	button.add_theme_stylebox_override(
		"hover",
		make_style(Color(0.13, 0.23, 0.23), MINT)
	)

	button.add_theme_stylebox_override(
		"pressed",
		make_style(Color(0.15, 0.38, 0.30), MINT)
	)

	button.mouse_entered.connect(func(): animate_button(button, true))
	button.mouse_exited.connect(func(): animate_button(button, false))
	return button


func make_bar(maximum, color):
	var bar = ProgressBar.new()

	bar.max_value = maximum
	bar.value = maximum
	bar.show_percentage = false
	bar.custom_minimum_size = Vector2(240, 12)

	bar.add_theme_stylebox_override(
		"background",
		make_style(Color(0.12, 0.17, 0.22), Color(0.12, 0.17, 0.22))
	)

	bar.add_theme_stylebox_override(
		"fill",
		make_style(color, color)
	)

	return bar


func make_screen():
	var screen = ColorRect.new()
	hud_layer.add_child(screen)
	screen.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	screen.color = Color(DARK.r, DARK.g, DARK.b, 0.94)
	screen.modulate.a = 0.0
	var fade = screen.create_tween()
	fade.tween_property(screen, "modulate:a", 1.0, 0.22)
	return screen


func make_content(screen):
	var center = CenterContainer.new()
	screen.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	var content = VBoxContainer.new()
	content.custom_minimum_size = Vector2(440, 0)
	content.add_theme_constant_override("separation", 8)
	center.add_child(content)

	return content


# =====================================
# START MENU
# =====================================

func create_menu():
	menu = make_screen()
	menu.color = Color(0.025, 0.035, 0.045, 0.79)
	var content = make_content(menu)

	content.add_child(centered_label("QUAKE SAFE", 52, MINT))

	content.add_child(centered_label(
		"EARTHQUAKE PREPAREDNESS SIMULATOR",
		15,
		Color.LIGHT_GRAY
	))

	content.add_child(HSeparator.new())

	content.add_child(centered_label(
		"DROP. COVER. HOLD ON.",
		26,
		Color.WHITE
	))

	content.add_child(centered_label(
		"Learn to respond safely during an earthquake.\nFind nearby sturdy shelter and stay protected.",
		17,
		Color.LIGHT_GRAY
	))

	content.add_child(centered_label(
		"WASD - Move\nC - Hold to take cover\nESC - Release mouse",
		17,
		Color.WHITE
	))

	var play = make_button("PLAY SIMULATION")
	content.add_child(play)
	play.pressed.connect(show_levels)

	var quit = make_button("EXIT GAME")
	content.add_child(quit)
	quit.pressed.connect(exit_game)


func start_game(selected_level):
	if selected_level > unlocked:
		return
	level = selected_level
	configure_mission_environment()
	mission_spawn = player.global_position
	spawn_wait = 0.0
	warning = PREP[level - 1]
	duration = DURATIONS[level - 1] + (AFTERSHOCK_DURATION if level == 3 else 0.0)
	time_left = DURATIONS[level - 1]
	timer_bar.max_value = duration
	timer_bar.value = time_left
	timer_label.text = "TIME: %d s" % int(time_left)
	started = true
	cam.rotation = menu_camera_rotation
	menu.hide()
	level_screen.hide()
	player.set_process_unhandled_input(true)
	hud.show()

	await get_tree().physics_frame
	await get_tree().physics_frame
	player.set_physics_process(true)

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func exit_game():
	get_tree().quit()


func restart_game():
	get_tree().reload_current_scene()


# =====================================
# GAMEPLAY HUD
# =====================================

func create_hud():
	hud = PanelContainer.new()
	hud_layer.add_child(hud)

	hud.position = Vector2(16, 16)

	hud.add_theme_stylebox_override(
		"panel",
		make_style(
			Color(0.025, 0.04, 0.06, 0.92),
			Color(0.2, 0.4, 0.4)
		)
	)

	var content = VBoxContainer.new()
	content.add_theme_constant_override("separation", 3)
	hud.add_child(content)

	content.add_child(make_label("QUAKE SAFE", 24, MINT))
	content.add_child(HSeparator.new())

	health_label = make_label("HEALTH: 3 / 3", 15, Color.WHITE)
	content.add_child(health_label)

	health_bar = make_bar(3, RED)
	content.add_child(health_bar)

	timer_label = make_label("TIME: 15 s", 15, Color.WHITE)
	content.add_child(timer_label)

	timer_bar = make_bar(15, ORANGE)
	content.add_child(timer_bar)

	score_label = make_label("SAFETY SCORE: 0 / 100", 15, Color.WHITE)
	content.add_child(score_label)

	score_bar = make_bar(100, MINT)
	score_bar.value = 0
	content.add_child(score_bar)

	content.add_child(HSeparator.new())

	status_label = make_label("GET READY", 19, ORANGE)
	content.add_child(status_label)

	instruction_label = make_label(
		"Locate nearby shelter.",
		14,
		Color.LIGHT_GRAY
	)

	content.add_child(instruction_label)
	intensity_label = make_label("SIMULATED SHAKING: NONE", 14, Color.WHITE)
	content.add_child(intensity_label)
	intensity_bar = make_bar(100, ORANGE)
	intensity_bar.value = 0
	content.add_child(intensity_bar)
	navigation_label = make_label("", 14, MINT)
	content.add_child(navigation_label)
	hud.hide()


func update_hud(safe):
	health_label.text = "HEALTH: %d / 3" % maxi(lives, 0)
	health_bar.value = maxi(lives, 0)

	timer_label.text = "TIME: %d s" % ceil(maxf(time_left, 0.0))
	timer_bar.value = maxf(time_left, 0.0)

	score_label.text = "SAFETY SCORE: %d / 100" % int(floor(safety_score + 0.0001))
	score_bar.value = safety_score

	if safe:
		status_label.text = "PROTECTED"
		status_label.modulate = MINT
		instruction_label.text = "Keep holding C.\nRemain under shelter."
	else:
		status_label.text = "UNPROTECTED"
		status_label.modulate = RED
		instruction_label.text = "Drop, Cover and Hold On.\nUse nearby sturdy shelter."


# =====================================
# EARTHQUAKE SOUND
# =====================================

func make_sound():
	var data = PackedByteArray()
	var value = 0.0

	for i in range(22050):
		value = value * 0.9 + randf_range(-1.0, 1.0) * 0.1
		data.append(int(clampf(value * 2.5, -1.0, 1.0) * 127) & 255)

	var wav = AudioStreamWAV.new()

	wav.format = AudioStreamWAV.FORMAT_8_BITS
	wav.mix_rate = 22050
	wav.data = data
	wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
	wav.loop_end = 22050

	sound = AudioStreamPlayer.new()
	sound.stream = wav
	sound.volume_db = -14.0

	add_child(sound)


# =====================================
# 3D OBJECTS
# =====================================

func make_box(size, color, pos):
	var box = MeshInstance3D.new()
	var mesh = BoxMesh.new()

	mesh.size = size

	var mat = StandardMaterial3D.new()
	mat.albedo_color = color
	mat.roughness = 0.88

	if color.a < 1.0:
		mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA

	mesh.material = mat
	box.mesh = mesh

	add_child(box)
	box.global_position = pos

	return box


func build_table():
	var origin = player.global_position + Vector3.UP * 0.5

	var query = PhysicsRayQueryParameters3D.create(
		origin,
		origin + Vector3.DOWN * 10
	)

	query.exclude = [player.get_rid()]

	var hit = get_world_3d().direct_space_state.intersect_ray(query)

	floor_y = hit.position.y if hit else player.global_position.y - 1.0

	var c = Vector3(
		spot.global_position.x,
		floor_y,
		spot.global_position.z
	)

	make_box(
		Vector3(1.6, 0.12, 1.6),
		Color(0.19, 0.43, 0.29, 0.65),
		c + Vector3(0, 1.4, 0)
	)

	for x in [-0.7, 0.7]:
		for z in [-0.7, 0.7]:
			make_box(
				Vector3(0.12, 1.4, 0.12),
				Color(0.20, 0.14, 0.10),
				c + Vector3(x, 0.7, z)
			)

	var marker = Label3D.new()
	marker.text = "SAFE ZONE"
	marker.font_size = 48
	marker.modulate = MINT
	marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED

	add_child(marker)
	marker.global_position = c + Vector3(0, 2.0, 0)
	shelter_marker = marker
	shelter_positions.append(c)
	shelter_labels.append(marker)
	discover_shelters()
	marker.visible = level < 3
	setup_environment_effects()

	table_built = true
	create_supplies()
	prep_button.show()


func flat_distance(a, b):
	return Vector2(a.x, a.z).distance_to(Vector2(b.x, b.z))


# =====================================
# FALLING DEBRIS
# =====================================

func spawn_debris():
	var p = player.global_position

	if randf() > 0.4:
		p += Vector3(
			randf_range(-2.5, 2.5),
			0,
			randf_range(-2.5, 2.5)
		)

	var rock = make_box(
		Vector3(0.4, 0.4, 0.4),
		Color(0.35, 0.25, 0.18),
		Vector3(p.x, floor_y + 5, p.z)
	)

	var shadow = make_box(
		Vector3(0.5, 0.02, 0.5),
		Color(1, 0, 0, 0.5),
		Vector3(p.x, floor_y + 0.05, p.z)
	)

	rocks.append([rock, shadow])


func update_debris(delta, safe):
	for item in rocks.duplicate():
		var rock = item[0]

		rock.position.y -= 3.5 * delta
		rock.rotation.x += delta
		rock.rotation.z += delta * 0.5

		var on_table = (
			shelter_distance(rock.position) < 0.65
			and rock.position.y < floor_y + 1.6
		)

		var on_player = (
			flat_distance(rock.position, player.global_position) < 0.6
			and rock.position.y < floor_y + 1.8
		)

		if on_player and not safe and not on_table:
			lives -= 1

		if on_player or on_table or rock.position.y < floor_y + 0.2:
			rock.queue_free()
			item[1].queue_free()
			rocks.erase(item)


# =====================================
# MAIN GAME LOOP
# =====================================

func _physics_process(delta):
	if started and (not game_over or aftermath_active):
		update_interaction()
	if aftermath_active:
		update_aftermath()
		return
	if game_over:
		return

	if not started:
		return

	if not table_built:
		if player.is_on_floor():
			build_table()
		else:
			status_label.text = "LOADING ROOM"
			spawn_wait += delta
			if spawn_wait > 2.0:
				player.global_position = mission_spawn
				player.velocity = Vector3.ZERO
				spawn_wait = 0.0
		return

	var covering = Input.is_physical_key_pressed(KEY_C)

	# Player.gd handles movement lock while keeping skeletal animations running.
	body.scale.y = lerpf(body.scale.y, original_body_scale.y * (0.5 if covering else 1.0), minf(delta * 14.0, 1.0))
	body.position.y = lerpf(body.position.y, body_y - 0.5 if covering else body_y, minf(delta * 14.0, 1.0))

	var safe = (
		covering and player.is_on_floor()
		and shelter_distance(player.global_position) < 0.65
	)

	update_navigation()
	if warning > 0:
		if not preparation_done:
			status_label.text = "PREPARATION"
			instruction_label.text = "SUPPLY TRAINING AREA\nWalk to each station and collect all four items."
			return
		warning -= delta

		status_label.text = "GET READY: %d" % ceil(warning)
		status_label.modulate = ORANGE

		instruction_label.text = (
			"Locate nearby sturdy shelter.\n"
			+ "Prepare to take cover."
		)

		return

	if recovery > 0.0:
		recovery = maxf(0.0, recovery - delta)
		status_label.text = "SHAKING PAUSED"
		status_label.modulate = ORANGE
		instruction_label.text = "Stay alert for aftershocks."
		if recovery <= 0.0:
			time_left = AFTERSHOCK_DURATION
			timer_bar.max_value = AFTERSHOCK_DURATION
		return

	if not sound.playing:
		sound.play()

	var elapsed = minf(delta, time_left)
	time_left = maxf(0.0, time_left - elapsed)

	if safe:
		cover_time += elapsed
		safety_score = minf(100.0, cover_time / duration * 100.0)

	update_environment_effects()
	# Camera shake

	cam.h_offset = SHAKE[level - 1] * (sin(visual_clock * 19.0) * 0.65 + sin(visual_clock * 31.0) * 0.35)
	cam.v_offset = SHAKE[level - 1] * (sin(visual_clock * 23.0) * 0.6 + cos(visual_clock * 13.0) * 0.4)

	# Emergency lighting

	emergency_light.light_color = original_light_color.lerp(Color(1.0, 0.78, 0.58), 0.35)

	flicker_clock -= delta
	if flicker_clock <= 0.0:
		flicker_clock = randf_range(0.65, 1.8)
		flicker_factor = randf_range(0.45, 1.0)
	if level == 3 and time_left < 5.0:
		flicker_factor = 0.12
	emergency_light.light_energy = lerpf(emergency_light.light_energy, original_light_energy * flicker_factor, minf(delta * 3.0, 1.0))

	# Debris generation

	spawn_timer -= delta

	if spawn_timer <= 0:
		spawn_timer = DEBRIS_INTERVAL[level - 1]
		spawn_debris()

	update_debris(delta, safe)
	update_hud(safe)
	if aftershock:
		timer_label.text = "AFTERSHOCK: %d s" % ceil(time_left)
	if lives <= 0:
		finish_game()
	elif time_left <= 0.0:
		if level == 3 and not aftershock:
			aftershock = true
			recovery = 5.0
			sound.stop()
			reset_environment_effects()
			for item in rocks:
				item[0].queue_free()
				item[1].queue_free()
			rocks.clear()
		else:
			finish_game()


# =====================================
# END OF SIMULATION
# =====================================

func finish_game():
	if is_instance_valid(inventory_panel):
		inventory_panel.hide()
	prep_button.hide()
	interaction_label.hide()
	game_over = true
	reset_environment_effects()

	player.set_physics_process(false)
	player.set_process_unhandled_input(false)

	sound.stop()

	cam.h_offset = 0
	cam.v_offset = 0

	emergency_light.light_color = original_light_color
	emergency_light.light_energy = original_light_energy

	for item in rocks:
		item[0].queue_free()
		item[1].queue_free()

	rocks.clear()

	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE

	if lives > 0:
		start_aftermath()
	else:
		show_results()


# =====================================
# PERFORMANCE REPORT
# =====================================

func show_results():
	if is_instance_valid(inventory_panel):
		inventory_panel.hide()
	if is_instance_valid(torch):
		torch.hide()
	hud.hide()

	var result = make_screen()
	var content = make_content(result)

	content.add_child(centered_label(
		"SIMULATION COMPLETE",
		32,
		MINT
	))

	content.add_child(HSeparator.new())

	content.add_child(centered_label(
		"%d / 100" % int(floor(safety_score + 0.0001)),
		60,
		MINT
	))

	content.add_child(centered_label(
		"SAFETY SCORE",
		16,
		Color.LIGHT_GRAY
	))

	var grade = "NEEDS PRACTICE"

	if safety_score >= 85:
		grade = "EXCELLENT RESPONSE"
	elif safety_score >= 60:
		grade = "GOOD RESPONSE"
	elif safety_score >= 35:
		grade = "KEEP IMPROVING"

	content.add_child(centered_label(
		grade,
		23,
		Color.WHITE
	))

	content.add_child(centered_label(
		"Health remaining: %d / 3\nTime protected: %d seconds" % [
			maxi(lives, 0),
			int(cover_time)
		],
		18,
		Color.LIGHT_GRAY
	))

	var feedback = "Remember: Drop, Cover and Hold On."

	if safety_score >= 85:
		feedback = "Excellent use of protective shelter."

	content.add_child(centered_label(
		feedback,
		17,
		MINT
	))

	var next = make_button("CONTINUE TO SAFETY QUIZ")
	content.add_child(next)
	next.pressed.connect(open_quiz.bind(result))

	var restart = make_button("PLAY AGAIN")
	content.add_child(restart)
	restart.pressed.connect(reload_for_level.bind(level))


func open_quiz(result):
	result.queue_free()
	quiz_index = 0
	quiz_score = 0
	show_quiz()


# =====================================
# INTERACTIVE SAFETY QUIZ
# =====================================

func show_quiz():
	quiz_screen = make_screen()

	var content = make_content(quiz_screen)

	content.add_child(centered_label(
		"EARTHQUAKE KNOWLEDGE CHECK",
		24,
		MINT
	))

	content.add_child(centered_label(
		"QUESTION %d / %d" % [
			quiz_index + 1,
			questions.size()
		],
		15,
		Color.LIGHT_GRAY
	))

	content.add_child(HSeparator.new())

	var q = questions[quiz_index]

	var question_label = centered_label(
		q["question"],
		21,
		Color.WHITE
	)

	content.add_child(question_label)

	var buttons = []

	for i in range(q["answers"].size()):
		var button = make_button(q["answers"][i])
		content.add_child(button)
		buttons.append(button)

	var feedback = centered_label(
		"Select the safest response.",
		16,
		Color.LIGHT_GRAY
	)

	content.add_child(feedback)

	var next = make_button("NEXT")
	content.add_child(next)
	next.disabled = true

	next.pressed.connect(next_question)

	for i in range(buttons.size()):
		buttons[i].pressed.connect(
			answer_question.bind(
				i,
				buttons,
				feedback,
				next
			)
		)


func answer_question(index, buttons, feedback, next):
	quiz_answers.append({"question_index": quiz_index, "selected": index, "correct": index == questions[quiz_index]["correct"]})
	var q = questions[quiz_index]

	for button in buttons:
		button.disabled = true

	if index == q["correct"]:
		quiz_score += 1
		feedback.text = "CORRECT!\n" + q["explanation"]
		feedback.modulate = MINT
	else:
		feedback.text = "NOT QUITE.\n" + q["explanation"]
		feedback.modulate = ORANGE

	next.disabled = false


func next_question():
	quiz_screen.queue_free()
	quiz_index += 1

	if quiz_index >= questions.size():
		show_final_report()
	else:
		show_quiz()


# =====================================
# FINAL REPORT
# =====================================

func show_final_report():
	var score = int(floor(safety_score + 0.0001))
	var survived = lives > 0 and time_left <= 0.0 and (level != 3 or aftershock)
	var passed = survived and score >= REQUIRED_SCORE[level - 1] and quiz_score >= REQUIRED_QUIZ[level - 1] and aftermath_score >= aftermath_required()
	best_scores[level - 1] = maxi(best_scores[level - 1], score)
	if passed:
		completed[level - 1] = true
		unlocked = maxi(unlocked, mini(3, level + 1))
	var saved = save_progress()
	var screen = make_screen()
	var content = make_content(screen)
	var heading = "LEVEL COMPLETE" if passed else "TRY AGAIN"
	if passed and level == 3:
		heading = "CAMPAIGN COMPLETE"
	content.add_child(centered_label(heading, 32, MINT if passed else ORANGE))
	content.add_child(centered_label(LEVEL_NAMES[level - 1], 20, Color.WHITE))
	content.add_child(HSeparator.new())
	content.add_child(centered_label("Safety: %d / 100 (need %d)" % [score, REQUIRED_SCORE[level - 1]], 20, Color.WHITE))
	content.add_child(centered_label("Quiz: %d / 3 (need %d)" % [quiz_score, REQUIRED_QUIZ[level - 1]], 20, Color.WHITE))
	content.add_child(centered_label("Simulation completed: " + ("YES" if survived else "NO"), 18, Color.WHITE))
	content.add_child(centered_label("Recovery: %d / %d (need %d)" % [aftermath_score, aftermath_count(), aftermath_required()], 18, Color.WHITE))
	if passed and level < 3:
		content.add_child(centered_label("LEVEL %d UNLOCKED" % (level + 1), 22, MINT))
		var next = make_button("PLAY NEXT LEVEL")
		content.add_child(next)
		next.pressed.connect(reload_for_level.bind(level + 1))
	elif not passed:
		content.add_child(centered_label("Meet all four requirements to advance.", 16, ORANGE))
	if not saved:
		content.add_child(centered_label("Progress could not be saved to disk.", 15, ORANGE))
	var retry = make_button("REPLAY THIS LEVEL")
	content.add_child(retry)
	retry.pressed.connect(reload_for_level.bind(level))
	var levels = make_button("LEVEL SELECTION")
	content.add_child(levels)
	levels.pressed.connect(reload_for_level.bind(0))
	var coach = make_button("PERSONALIZED SAFETY COACH")
	content.add_child(coach)
	coach.pressed.connect(open_coach.bind(screen, score, survived, passed))
	var home = make_button("MAIN MENU")
	content.add_child(home)
	home.pressed.connect(restart_game)


func load_progress():
	var cfg = ConfigFile.new()
	if cfg.load(SAVE_PATH) == OK:
		unlocked = clampi(int(cfg.get_value("progress", "unlocked", 1)), 1, 3)
		for i in range(3):
			best_scores[i] = clampi(int(cfg.get_value("best", str(i), 0)), 0, 100)
			completed[i] = bool(cfg.get_value("completed", str(i), false))


func save_progress():
	var cfg = ConfigFile.new()
	cfg.set_value("progress", "unlocked", unlocked)
	for i in range(3):
		cfg.set_value("best", str(i), best_scores[i])
		cfg.set_value("completed", str(i), completed[i])
	return cfg.save(SAVE_PATH) == OK


func show_levels():
	menu.hide()
	level_screen = make_screen()
	var content = make_content(level_screen)
	content.add_child(centered_label("SELECT YOUR MISSION", 30, MINT))
	for i in range(3):
		var available = i + 1 <= unlocked
		var state = "LOCKED"
		if available:
			state = "COMPLETED" if completed[i] else "AVAILABLE"
		var button = make_button("%02d - %s | %s" % [i + 1, LEVEL_NAMES[i], state])
		button.disabled = not available
		content.add_child(button)
		button.pressed.connect(start_game.bind(i + 1))
		content.add_child(centered_label("Best: %d | Need: %d%% and %d/3 quiz + recovery" % [best_scores[i], REQUIRED_SCORE[i], REQUIRED_QUIZ[i]], 15, Color.LIGHT_GRAY))
	var back = make_button("BACK TO MAIN MENU")
	content.add_child(back)
	back.pressed.connect(close_levels)


func close_levels():
	level_screen.queue_free()
	menu.show()


func reload_for_level(target):
	get_tree().set_meta("quake_next_level", target)
	get_tree().reload_current_scene()


func resume_selected_level():
	if get_tree().has_meta("quake_next_level"):
		var target = int(get_tree().get_meta("quake_next_level"))
		get_tree().remove_meta("quake_next_level")
		show_levels()
		if target > 0 and target <= unlocked:
			start_game(target)


func update_navigation():
	if not preparation_done:
		navigation_label.hide()
		return
	var guided = level == 1 or (level == 2 and warning > 0.0)
	for label in shelter_labels:
		label.visible = guided
	navigation_label.visible = guided
	if not guided:
		return
	var offset: Vector3 = nearest_shelter(player.global_position) - player.global_position
	var distance = Vector2(offset.x, offset.z).length()
	if distance < 0.8:
		navigation_label.text = "SHELTER: HERE - HOLD C"
		return
	var local = Basis(Vector3.UP, -player.get_node("SpringArm3D").global_rotation.y) * offset
	var direction = ""
	if absf(local.x) > absf(local.z):
		direction = "RIGHT (D)" if local.x > 0 else "LEFT (A)"
	else:
		direction = "FORWARD (W)" if local.z < 0 else "BACK (S)"
	if warning > 0.0:
		navigation_label.text = "SHELTER: %.1f m - %s" % [distance, direction]
	else:
		navigation_label.text = "Protect yourself where you are."


func setup_environment_effects():
	# Only animate visual meshes without collision descendants.
	for node in find_children("*", "MeshInstance3D", true, false):
		var name_lower = String(node.name).to_lower()
		if not ("chair" in name_lower or "table" in name_lower or "sofa" in name_lower or "cabinet" in name_lower):
			continue
		# Imported furniture often owns collision bodies; leave those stable.
		if not node.find_children("*", "CollisionObject3D", true, false).is_empty():
			continue
		furniture_visuals.append(node)
		furniture_origins.append(node.position)
	if level == 1:
		return
	dust = CPUParticles3D.new()
	dust.amount = 28 if level == 2 else 48
	dust.lifetime = 2.5
	dust.emitting = false
	dust.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	dust.emission_box_extents = Vector3(3.0, 1.2, 3.0)
	dust.gravity = Vector3(0, -0.15, 0)
	dust.initial_velocity_min = 0.1
	dust.initial_velocity_max = 0.3
	var mesh = SphereMesh.new()
	mesh.radius = 0.018
	mesh.height = 0.036
	mesh.radial_segments = 4
	mesh.rings = 2
	var mat = StandardMaterial3D.new()
	mat.albedo_color = Color(0.7, 0.65, 0.55, 0.35)
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = mat
	dust.mesh = mesh
	add_child(dust)
	dust.global_position = spot.global_position + Vector3.UP * 1.5


func update_environment_effects():
	var strength = [30.0, 60.0, 90.0][level - 1]
	intensity_bar.value = strength
	intensity_label.text = "SIMULATED SHAKING: " + ["MILD", "MODERATE", "STRONG"][level - 1]
	for i in range(furniture_visuals.size()):
		furniture_visuals[i].position = furniture_origins[i] + Vector3(sin(visual_clock * 24.0), 0, cos(visual_clock * 19.0)) * 0.008 * level
	if is_instance_valid(dust):
		dust.emitting = true


func reset_environment_effects():
	cam.h_offset = 0
	cam.v_offset = 0
	emergency_light.light_color = original_light_color
	emergency_light.light_energy = original_light_energy
	intensity_bar.value = 0
	intensity_label.text = "SIMULATED SHAKING: NONE"
	for i in range(furniture_visuals.size()):
		furniture_visuals[i].position = furniture_origins[i]
	if is_instance_valid(dust):
		dust.emitting = false


func aftermath_count():
	return mini(level + 2, aftermath_tasks.size())

func aftermath_required():
	return level

func start_aftermath():
	aftermath_active = true
	interaction_label.show()
	body.scale.y = 1.0
	body.position.y = body_y
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	for label in shelter_labels:
		label.hide()
	navigation_label.hide()
	aftermath_marker = Label3D.new()
	aftermath_marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	aftermath_marker.font_size = 48
	aftermath_marker.modulate = MINT
	add_child(aftermath_marker)
	# Use the known accessible shelter location as a training checkpoint.
	aftermath_marker.global_position = Vector3(spot.global_position.x, floor_y + 2.2, spot.global_position.z)
	update_aftermath()

func update_aftermath():
	if is_instance_valid(aftermath_marker):
		update_exploration_recovery()
		return
	if aftermath_wait:
		return
	var task = aftermath_tasks[aftermath_index]
	status_label.text = "RECOVERY %d / %d" % [aftermath_index + 1, aftermath_count()]
	status_label.modulate = MINT
	aftermath_marker.text = task[0]
	var near = flat_distance(player.global_position, spot.global_position) < 1.5
	instruction_label.text = "Press E to assess checkpoint." if near else "Return to the marked training checkpoint."
	if near and Input.is_physical_key_pressed(KEY_E):
		open_aftermath_question()

func open_aftermath_question():
	aftermath_wait = true
	player.set_physics_process(false)
	player.set_process_unhandled_input(false)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE
	aftermath_panel = make_screen()
	var content = make_content(aftermath_panel)
	var task = aftermath_tasks[aftermath_index]
	content.add_child(centered_label(task[0], 26, MINT))
	var prompt = centered_label(task[1], 18, Color.WHITE)
	prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(prompt)
	var choices = []
	var feedback = centered_label("Choose the safest response.", 16, Color.LIGHT_GRAY)
	var next = make_button("CONTINUE")
	next.disabled = true
	for i in range(3):
		var button = make_button(task[2][i])
		button.add_theme_font_size_override("font_size", 14)
		content.add_child(button)
		choices.append(button)
	content.add_child(feedback)
	content.add_child(next)
	for i in range(3):
		choices[i].pressed.connect(answer_aftermath.bind(i, choices, feedback, next))
	next.pressed.connect(advance_aftermath)

func answer_aftermath(index, choices, feedback, next):
	recovery_answers.append({"question_index": aftermath_index, "selected": index, "correct": index == aftermath_tasks[aftermath_index][3]})
	for button in choices:
		button.disabled = true
	var task = aftermath_tasks[aftermath_index]
	if index == task[3]:
		aftermath_score += 1
		feedback.text = "CORRECT"
	else:
		feedback.text = "Review the correct response: " + task[2][task[3]]
	feedback.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	next.disabled = false

func advance_aftermath():
	aftermath_panel.queue_free()
	aftermath_index += 1
	if aftermath_index >= aftermath_count():
		aftermath_active = false
		interaction_label.hide()
		aftermath_marker.queue_free()
		show_results()
		return
	aftermath_wait = false
	player.set_physics_process(true)
	player.set_process_unhandled_input(true)
	Input.mouse_mode = Input.MOUSE_MODE_VISIBLE


func open_coach(report, score, survived, passed):
	var payload = {
		"schema_version": 1,
		"level": level,
		"safety_score": score,
		"protected_seconds": cover_time,
		"shaking_seconds_planned": duration,
		"health_remaining": maxi(lives, 0),
		"survived": survived,
		"quiz_score": quiz_score,
		"quiz_answers": quiz_answers,
		"recovery_score": aftermath_score,
		"recovery_total": aftermath_count(),
		"recovery_answers": recovery_answers,
		"passed": passed
	}
	var file = FileAccess.open("user://quake_last_performance.json", FileAccess.WRITE)
	if file != null:
		file.store_string(JSON.stringify(payload, "  "))
		file.close()
	report.hide()
	var screen = make_screen()
	var content = make_content(screen)
	content.add_child(centered_label("QUAKE SAFETY COACH", 28, MINT))
	var message = centered_label("Connecting to AI backend...", 16, Color.WHITE)
	message.custom_minimum_size.x = 440
	message.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	content.add_child(message)
	var back = make_button("BACK TO REPORT")
	content.add_child(back)
	var request = HTTPRequest.new()
	screen.add_child(request)
	request.timeout = 15.0
	request.body_size_limit = 16384
	back.pressed.connect(close_coach.bind(screen, report, request))
	request.request_completed.connect(coach_response.bind(message, payload))
	var err = request.request(ai_endpoint, PackedStringArray(["Content-Type: application/json"]), HTTPClient.METHOD_POST, JSON.stringify(payload))
	if err != OK:
		message.text = offline_feedback(payload)

func close_coach(screen, report, request):
	request.cancel_request()
	screen.queue_free()
	report.show()

func coach_response(result, response_code, _headers, response_body, message, payload):
	if result == HTTPRequest.RESULT_SUCCESS and response_code == 200:
		var parsed = JSON.parse_string(response_body.get_string_from_utf8())
		if parsed is Dictionary and parsed.get("feedback", null) is String:
			var feedback = String(parsed["feedback"]).strip_edges()
			if not feedback.is_empty():
				message.text = "BACKEND FEEDBACK\n\n" + feedback.left(650)
				return
	message.text = offline_feedback(payload)

func offline_feedback(payload):
	var advice = "AI unavailable - offline training feedback.\n\n"
	if payload["safety_score"] < REQUIRED_SCORE[level - 1]:
		advice += "Practise Drop, Cover and Hold On.\n"
	if payload["quiz_score"] < REQUIRED_QUIZ[level - 1]:
		advice += "Review the safety quiz explanations.\n"
	if payload["recovery_score"] < aftermath_required():
		advice += "Review safe post-earthquake decisions.\n"
	if not payload["survived"]:
		advice += "Repeat the simulation and practise protective actions.\n"
	if payload["passed"]:
		advice += "You met the game qualification criteria.\n"
	return advice + "Follow local emergency guidance in real events."


# VISUAL POLISH ONLY
func polish_lighting():
	# Ensure ambient illumination even when the imported house has no environment.
	if find_children("*", "WorldEnvironment", true, false).is_empty():
		var world := WorldEnvironment.new()
		world.environment = Environment.new()
		world.environment.background_mode = Environment.BG_COLOR
		add_child(world)
	emergency_light.rotation_degrees = Vector3(-48, -38, 0)
	emergency_light.shadow_enabled = true
	emergency_light.light_color = Color(1.0, 0.89, 0.74)
	emergency_light.light_energy = 1.25
	emergency_light.directional_shadow_max_distance = 28.0
	emergency_light.shadow_bias = 0.08
	emergency_light.shadow_normal_bias = 0.5
	for node in find_children("*", "WorldEnvironment", true, false):
		if node.environment == null:
			continue
		var env: Environment = node.environment.duplicate() as Environment
		node.environment = env
		env.background_color = Color(0.35, 0.40, 0.45)
		env.ambient_light_color = Color(0.85, 0.90, 1.0)
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_energy = 0.95
		env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
		env.adjustment_enabled = true
		env.adjustment_contrast = 1.08
		env.adjustment_saturation = 0.95
		if RenderingServer.get_current_rendering_method() == "forward_plus":
			env.ssao_enabled = true
			env.ssao_radius = 1.2
			env.ssao_intensity = 1.4

func animate_button(button: Button, hovered: bool):
	if button.disabled:
		return
	var old = button.get_meta("hover_tween") if button.has_meta("hover_tween") else null
	if old is Tween and old.is_valid():
		old.kill()
	var tween = button.create_tween()
	button.set_meta("hover_tween", tween)
	tween.tween_property(button, "modulate", Color(1.08, 1.08, 1.08) if hovered else Color.WHITE, 0.15)

func _process(delta):
	visual_clock += delta
	update_tutorial()
	if not started and is_instance_valid(cam):
		cam.rotation = menu_camera_rotation + Vector3(0, sin(visual_clock * 0.35) * 0.035, 0)


func polish_house():
	var house_node = get_node_or_null("house")
	if house_node == null:
		return
	for node in house_node.find_children("*", "MeshInstance3D", true, false):
		if node.mesh == null:
			continue
		for i in range(node.mesh.get_surface_count()):
			var source = node.get_active_material(i)
			if not source is StandardMaterial3D:
				continue
			var mat = source.duplicate() as StandardMaterial3D
			var c = mat.albedo_color
			var gray = (c.r + c.g + c.b) / 3.0
			mat.albedo_color = c.lerp(Color(gray, gray, gray, c.a), 0.23)
			mat.roughness = maxf(mat.roughness, 0.65)
			node.set_surface_override_material(i, mat)


var training_light: OmniLight3D
var training_origin: Vector3
var return_position: Vector3
var training_floor: MeshInstance3D
var supplies: Dictionary = {}
var collected: Array[String] = []
var inventory_panel: PanelContainer
var inventory_text: Label
var torch: SpotLight3D
var preparation_done = false
var inspected: Array[Node3D] = []
var targets: Array[MeshInstance3D] = []
var hovered: MeshInstance3D
var hover_original: Material
var interaction_label: Label
var prep_button: Button
var click_pending = false
var recovery_target: MeshInstance3D
var recovery_used: Array[MeshInstance3D] = []

func setup_exploration():
	var interior = get_node_or_null("RealisticInterior")
	if interior != null:
		interior.hide()
		interior.process_mode = Node.PROCESS_MODE_DISABLED
	var pack = get_node_or_null("FurniturePack")
	if pack != null:
		# Keep the imported pack available, but avoid overlapping the original room.
		pack.hide()
		pack.process_mode = Node.PROCESS_MODE_DISABLED
	for mesh in $house.find_children("*", "MeshInstance3D", true, false):
		if mesh.mesh != null:
			targets.append(mesh)
	interaction_label = make_label("Click objects to inspect", 16, MINT)
	hud.get_child(0).add_child(interaction_label)
	interaction_label.add_theme_font_size_override("font_size", 13)
	interaction_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	interaction_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	interaction_label.hide()
	prep_button = make_button("ENTER SIMULATION ROOM")
	hud.get_child(0).add_child(prep_button)
	prep_button.custom_minimum_size = Vector2(0, 34)
	prep_button.add_theme_font_size_override("font_size", 12)
	prep_button.hide()
	prep_button.pressed.connect(begin_training)
	setup_tutorial()

func begin_training():
	if collected.size() < 4:
		interaction_label.text = "Collect all four emergency supplies first."
		return
	if is_instance_valid(inventory_panel):
		inventory_panel.hide()
	if is_instance_valid(training_light):
		training_light.hide()
	player.global_position = return_position + Vector3.UP * 0.15
	player.velocity = Vector3.ZERO
	preparation_done = true
	if not tutorial_complete:
		tutorial_step = 5
	prep_button.hide()
	interaction_label.hide()

func _unhandled_input(event):
	if event is InputEventKey and event.pressed and not event.echo and started and (not game_over or aftermath_active) and not aftermath_wait:
		if event.physical_keycode == KEY_I and is_instance_valid(inventory_panel):
			inventory_panel.visible = not inventory_panel.visible
		if event.physical_keycode == KEY_F and collected.has("Flashlight") and is_instance_valid(torch):
			torch.visible = not torch.visible
	if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
		click_pending = true

func update_interaction():
	var clicked = click_pending
	click_pending = false
	if get_viewport().gui_get_hovered_control() != null:
		clear_hover()
		return
	if not table_built or (preparation_done and not aftermath_active) or aftermath_wait:
		clear_hover()
		return
	interaction_label.show()
	var mouse = get_viewport().get_mouse_position()
	var origin = cam.project_ray_origin(mouse)
	var query = PhysicsRayQueryParameters3D.create(origin, origin + cam.project_ray_normal(mouse) * 40.0)
	query.exclude = [player.get_rid()]
	var hit = get_world_3d().direct_space_state.intersect_ray(query)
	var mesh: MeshInstance3D = null
	if not hit.is_empty():
		var candidate = hit.collider
		while candidate != null and not candidate is MeshInstance3D:
			candidate = candidate.get_parent()
		if candidate is MeshInstance3D and targets.has(candidate) and flat_distance(hit.position, player.global_position) < 2.5:
			mesh = candidate
	if mesh != hovered:
		clear_hover()
		if mesh != null:
			hovered = mesh
			hover_original = mesh.material_overlay
			var highlight = StandardMaterial3D.new()
			highlight.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			highlight.albedo_color = Color(0.3, 0.95, 0.75, 0.22)
			mesh.material_overlay = highlight
	interaction_label.text = "Emergency kit: %d / 4  |  I: Inventory" % collected.size() if not aftermath_active else "Click a nearby object to assess the room."
	if mesh != null:
		interaction_label.text += "\nClick: " + String(supplies.get(mesh, mesh.name))
		if clicked:
			if supplies.has(mesh) and not aftermath_active:
				var item_name: String = supplies[mesh]
				collected.append(item_name)
				clear_hover()
				targets.erase(mesh)
				supplies.erase(mesh)
				mesh.queue_free()
				refresh_inventory()
			elif aftermath_active:
				if not recovery_used.has(mesh):
					recovery_used.append(mesh)
					clear_hover()
					open_aftermath_question()
			elif not inspected.has(mesh):
				inspected.append(mesh)

func clear_hover():
	if is_instance_valid(hovered):
		hovered.material_overlay = hover_original
	hovered = null

func update_exploration_recovery():
	if aftermath_wait:
		return
	status_label.text = "RECOVERY %d / %d" % [aftermath_index + 1, aftermath_count()]
	status_label.modulate = MINT
	aftermath_marker.hide()
	instruction_label.text = "Explore and click nearby objects.\n" + String(aftermath_tasks[aftermath_index][0])


func create_supplies():
	# Separate walkable training area, outside the house.
	var names: Array[String] = ["Water bottle", "Flashlight", "First-aid kit", "Emergency radio"]
	var offsets = [Vector2(-3,-3), Vector2(3,-3), Vector2(-3,3), Vector2(3,3)]
	training_origin = Vector3(100, 0.0, 100)
	return_position = player.global_position
	training_floor = make_box(Vector3(10,0.3,10), Color(0.36,0.43,0.48), training_origin - Vector3(0,0.15,0))
	var floor_material := training_floor.mesh.surface_get_material(0) as StandardMaterial3D
	floor_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	add_solid_floor(training_floor, Vector3(10, 0.3, 10))
	for x in [-5.0,5.0]:
		var wall = make_box(Vector3(0.2,0.8,10), Color(0.3,0.4,0.45), training_origin + Vector3(x,0.4,0))
		var wall_mat := wall.mesh.surface_get_material(0) as StandardMaterial3D
		wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wall.create_trimesh_collision()
	for z in [-5.0,5.0]:
		var wall = make_box(Vector3(10,0.8,0.2), Color(0.3,0.4,0.45), training_origin + Vector3(0,0.4,z))
		var wall_mat := wall.mesh.surface_get_material(0) as StandardMaterial3D
		wall_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		wall.create_trimesh_collision()
	training_light = OmniLight3D.new()
	add_child(training_light)
	training_light.global_position = training_origin + Vector3(0, 5, 0)
	training_light.omni_range = 18.0
	training_light.light_energy = 4.0
	training_light.light_cull_mask = 0xFFFFF
	training_light.shadow_enabled = false
	player.global_position = training_origin + Vector3(0, maxf(1.2, return_position.y-floor_y+0.1), 0)
	player.velocity = Vector3.ZERO
	for i in range(names.size()):
		var item = MeshInstance3D.new()
		var material = StandardMaterial3D.new()
		material.roughness = 0.65
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		var height: float = 0.18
		if i < 2:
			var cylinder = CylinderMesh.new()
			cylinder.top_radius = 0.075 if i == 0 else 0.055
			cylinder.bottom_radius = cylinder.top_radius
			cylinder.height = 0.28
			item.mesh = cylinder
			height = 0.28
			material.albedo_color = Color(0.18,0.65,0.9) if i == 0 else Color(0.85,0.68,0.25)
		else:
			var shape = BoxMesh.new()
			shape.size = Vector3(0.27,0.18,0.20)
			item.mesh = shape
			material.albedo_color = Color(0.9,0.18,0.2) if i == 2 else Color(0.45,0.65,0.48)
		item.material_override = material
		add_child(item)
		var pedestal = make_box(Vector3(0.85,0.65,0.85), Color(0.18,0.24,0.28), training_origin + Vector3(offsets[i].x,0.325,offsets[i].y))
		var pedestal_mat := pedestal.mesh.surface_get_material(0) as StandardMaterial3D
		pedestal_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		pedestal.create_trimesh_collision()
		item.global_position = training_origin + Vector3(offsets[i].x,0.65 + height/2.0,offsets[i].y)
		item.scale = Vector3(1.5,1.5,1.5)
		item.create_trimesh_collision()
		var tag = Label3D.new()
		tag.text = names[i]
		tag.font_size = 32
		tag.pixel_size = 0.006
		tag.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		tag.position.y = height/2.0 + 0.22
		tag.no_depth_test = true
		item.add_child(tag)
		supplies[item] = names[i]
		targets.append(item)
	inventory_panel = PanelContainer.new()
	hud_layer.add_child(inventory_panel)
	inventory_panel.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
	inventory_panel.offset_left = -260
	inventory_panel.offset_right = -16
	inventory_panel.offset_top = 16
	inventory_panel.add_theme_stylebox_override("panel", make_style(DARK, MINT))
	inventory_text = make_label("", 16, Color.WHITE)
	inventory_panel.add_child(inventory_text)
	inventory_panel.hide()
	refresh_inventory()
	torch = SpotLight3D.new()
	cam.add_child(torch)
	torch.light_energy = 3.0
	torch.spot_range = 12.0
	torch.spot_angle = 35.0
	torch.hide()

func refresh_inventory():
	inventory_text.text = "EMERGENCY KIT  %d / 4\n\n" % collected.size()
	for item_name in ["Water bottle", "Flashlight", "First-aid kit", "Emergency radio"]:
		inventory_text.text += ("Collected: " if collected.has(item_name) else "Missing: ") + item_name + "\n"
	inventory_text.text += "\nI: Close  |  F: Flashlight"


const TUTORIAL_PATH = "user://quake_tutorial.cfg"
var tutorial_complete: bool = false
var tutorial_step: int = 0
var tutorial_panel: PanelContainer
var tutorial_label: Label
var tutorial_origin: Vector3
var tutorial_angle: float
var tutorial_initialized: bool = false
var tutorial_messages: Array[String] = [
	"Move using W, A, S or D.",
	"Move the cursor to rotate the camera. Hold Alt to keep the view still.",
	"Walk to each marked supply station and click the item.",
	"Press I to open your emergency inventory.",
	"Press F to turn on your flashlight.",
	"Close inventory with I if open. Hold C near the shelter during shaking."
]

func setup_tutorial():
	var cfg = ConfigFile.new()
	if cfg.load(TUTORIAL_PATH) == OK:
		tutorial_complete = bool(cfg.get_value("tutorial", "complete", false))
	tutorial_panel = PanelContainer.new()
	hud_layer.add_child(tutorial_panel)
	tutorial_panel.set_anchors_and_offsets_preset(Control.PRESET_CENTER_BOTTOM)
	tutorial_panel.offset_left = -180
	tutorial_panel.offset_right = 180
	tutorial_panel.offset_top = -105
	tutorial_panel.offset_bottom = -12
	tutorial_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_panel.add_theme_stylebox_override("panel", make_style(DARK, MINT))
	tutorial_label = make_label("", 15, Color.WHITE)
	tutorial_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tutorial_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	tutorial_panel.add_child(tutorial_label)
	tutorial_panel.hide()

func update_tutorial():
	if not is_instance_valid(tutorial_panel):
		return
	if tutorial_complete or not started or not table_built or game_over:
		tutorial_panel.hide()
		if tutorial_complete and is_instance_valid(prep_button):
			prep_button.disabled = collected.size() < 4
		return
	if not tutorial_initialized:
		tutorial_initialized = true
		tutorial_origin = player.global_position
		tutorial_angle = player.get_node("SpringArm3D").rotation.y
	match tutorial_step:
		0:
			if flat_distance(player.global_position, tutorial_origin) > 0.35:
				tutorial_step += 1
		1:
			if absf(wrapf(player.get_node("SpringArm3D").rotation.y - tutorial_angle, -PI, PI)) > 0.15:
				tutorial_step += 1
		2:
			if collected.size() >= 4:
				tutorial_step += 1
		3:
			if inventory_panel.visible:
				tutorial_step += 1
		4:
			if torch.visible:
				tutorial_step += 1
		5:
			if preparation_done and warning <= 0.0 and Input.is_physical_key_pressed(KEY_C) and player.is_on_floor() and shelter_distance(player.global_position) < 0.65:
				tutorial_complete = true
				var cfg = ConfigFile.new()
				cfg.set_value("tutorial", "complete", true)
				cfg.save(TUTORIAL_PATH)
				tutorial_panel.hide()
				return
	prep_button.disabled = collected.size() < 4
	tutorial_label.text = "TRAINING GUIDE  %d / 6\n%s" % [tutorial_step + 1, tutorial_messages[tutorial_step]]
	tutorial_panel.show()


# Imported environments: preserve original textures and use world-space bounds.
func asset_bounds(root: Node3D) -> AABB:
	var result := AABB()
	var first := true
	for item in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		if mesh.mesh == null:
			continue
		var bounds: AABB = mesh.global_transform * mesh.get_aabb()
		result = bounds if first else result.merge(bounds)
		first = false
	return result

func enable_asset(root: Node3D):
	root.show()
	root.process_mode = Node.PROCESS_MODE_INHERIT
	for item in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		if mesh.mesh == null:
			continue
		if mesh.find_children("*", "CollisionObject3D", true, false).is_empty():
			mesh.create_trimesh_collision()
		if not targets.has(mesh):
			targets.append(mesh)

func configure_mission_environment():
	var house := get_node("house") as Node3D
	var pack := get_node_or_null("FurniturePack") as Node3D
	var interior := get_node_or_null("RealisticInterior") as Node3D
	var bounds := asset_bounds(house)
	if bounds.size.length() < 0.1:
		return
	# Ensure the original spawn has a solid fallback beneath it.
	if level == 1 or interior == null:
		var spawn: Vector3 = player.global_position
		var fallback = make_box(Vector3(3, 0.2, 3), Color(0.48, 0.38, 0.29), spawn - Vector3(0, 1.2, 0))
		fallback.hide()
		add_solid_floor(fallback, Vector3(3, 0.2, 3))
	# Put the furniture collection in an adjacent walkable showroom,
	# not on top of the existing furniture or inside unknown walls.
	if level == 1 and pack != null:
		var pb := asset_bounds(pack)
		if pb.size.length() > 0.1:
			pack.scale *= 1.8 / maxf(pb.size.y, 0.01)
			pb = asset_bounds(pack)
			var base := Vector3(bounds.end.x + pb.size.x * 0.5 + 3.0, bounds.position.y, bounds.get_center().z)
			pack.global_position += base - Vector3(pb.get_center().x, pb.position.y, pb.get_center().z)
			enable_asset(pack)
			var platform = make_box(Vector3(pb.size.x + 5.0, 0.25, pb.size.z + 5.0), Color(0.48,0.38,0.29), base - Vector3.UP * 0.125)
			platform.create_trimesh_collision()
			var bridge = make_box(Vector3(4.0,0.25,2.5), Color(0.48,0.38,0.29), Vector3(bounds.end.x + 1.0,base.y - 0.125,base.z))
			bridge.create_trimesh_collision()
	if level >= 2 and interior != null:
		var ib := asset_bounds(interior)
		if ib.size.length() < 0.1:
			return
		# Keep the apartment separate so its geometry cannot overlap the house.
		interior.scale *= 3.0 / maxf(ib.size.y, 0.01)
		ib = asset_bounds(interior)
		var base := Vector3(-40.0, 0.0, 0.0)
		interior.global_position += base - Vector3(ib.get_center().x, ib.position.y, ib.get_center().z)
		enable_asset(interior)
		# The apron provides a reliable spawn and shelter even if imported
		# furniture occupies the centre of the apartment.
		ib = asset_bounds(interior)
		var apron_center := Vector3(ib.get_center().x, -0.125, ib.end.z + 2.0)
		var apron = make_box(Vector3(maxf(ib.size.x, 5.0),0.25,4.2), Color(0.48,0.38,0.29), apron_center)
		add_solid_floor(apron, Vector3(maxf(ib.size.x, 5.0), 0.25, 4.2))
		player.global_position = apron_center + Vector3(-1.0, 1.6, 0.0)
		player.velocity = Vector3.ZERO
		spot.global_position = apron_center + Vector3(1.0,0.125,0.0)


func add_solid_floor(mesh: MeshInstance3D, size: Vector3):
	var solid := StaticBody3D.new()
	solid.collision_layer = 1
	solid.collision_mask = 1
	mesh.add_child(solid)
	var collider := CollisionShape3D.new()
	var shape := BoxShape3D.new()
	shape.size = size
	collider.shape = shape
	solid.add_child(collider)


func nearest_shelter(pos: Vector3) -> Vector3:
	var best: Vector3 = spot.global_position
	var distance: float = INF
	for point in shelter_positions:
		var d: float = flat_distance(pos, point)
		if d < distance:
			distance = d
			best = point
	return best

func shelter_distance(pos: Vector3) -> float:
	return flat_distance(pos, nearest_shelter(pos))

func discover_shelters():
	var root = $house if level == 1 else get_node_or_null("RealisticInterior")
	if root == null:
		return
	for item in root.find_children("*", "MeshInstance3D", true, false):
		var mesh := item as MeshInstance3D
		if mesh.mesh == null:
			continue
		var label_name = String(mesh.name).to_lower()
		if not ("table" in label_name or "desk" in label_name):
			continue
		if "glass" in label_name or "coffee" in label_name or "leg" in label_name or "drawer" in label_name:
			continue
		var bounds: AABB = mesh.global_transform * mesh.get_aabb()
		if bounds.size.x < 0.9 or bounds.size.z < 0.8 or bounds.size.y < 0.5 or bounds.size.y > 1.6:
			continue
		var center: Vector3 = bounds.get_center()
		center.y = bounds.position.y
		if shelter_distance(center) < 1.4:
			continue
		# Only mark candidates with clear crouching space underneath.
		var query = PhysicsRayQueryParameters3D.create(center + Vector3.UP * 0.15, center + Vector3.UP * 0.55)
		query.exclude = [player.get_rid()]
		if not get_world_3d().direct_space_state.intersect_ray(query).is_empty():
			continue
		shelter_positions.append(center)
		var marker = Label3D.new()
		marker.text = "TRAINING SHELTER"
		marker.font_size = 36
		marker.modulate = MINT
		marker.billboard = BaseMaterial3D.BILLBOARD_ENABLED
		add_child(marker)
		marker.global_position = center + Vector3.UP * 1.8
		shelter_labels.append(marker)
