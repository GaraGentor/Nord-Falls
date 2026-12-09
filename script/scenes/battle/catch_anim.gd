extends Control

## Hypnose: über der Spirale locken nacheinander zwei Sätze, das Monster wiegt sich im Takt.
## Geschafft: goldene Funken sprühen aus dem Monster. Nicht geschafft: pechschwarze Funken regnen von oben.

const CALLS := ["BATTLE_CATCH_CALL_1", "BATTLE_CATCH_CALL_2"]
## Satz tippt sich ein, bleibt kurz stehen und verblasst
const CALL_TYPE_SECONDS := 0.9
const CALL_HOLD_SECONDS := 0.5
const CALL_FADE_SECONDS := 0.25
const RESULT_SECONDS := 3.0
const SWAY_SECONDS := 0.7
const SWAY_SCALE := Vector2(1.06, 1.06)
const FAILED_MON_COLOR := Color(0.25, 0.22, 0.3)
const GOLD := Color(1.0, 0.84, 0.35)
const GOLD_END := Color(1.0, 0.55, 0.1, 0.0)

var catched: bool = false

@export var msg: Label

@onready var _spiral: Control = $TextureRect
@onready var _mon_texture: TextureRect = $TextureRect/MonTexture
@onready var _call_label: Label = $TextureRect/Label

var _sway: Tween
var _particles: CPUParticles2D

func _catch_animation(mon: Monster) -> void:
	Monmap.show_on(_mon_texture, mon._name, Monmap.LARGE)
	_mon_texture.modulate = Color.WHITE
	_mon_texture.pivot_offset = _mon_texture.size / 2
	_call_label.text = ""
	visible = true
	_start_sway()
	for call_key in CALLS:
		await _say(tr(call_key))
	_stop_sway()
	await _suspense()
	catch_mon(mon)
	display_progress(mon)

# ── Fang-Moment: das Monster zuckt ein paar Mal gegen die Hypnose an, kurze Stille, dann der Aufschlag ──
const TWITCHES := 2
const TWITCH_ANGLE := 0.14
const TWITCH_SECONDS := 0.07
const TWITCH_PAUSE := 0.32
## Stille vor dem Ergebnis
const HOLD_SECONDS := 0.28
const PUNCH_SCALE := Vector2(1.3, 1.3)
const SHAKE_PIXELS := 22.0
const SHAKE_SECONDS := 0.4
const FLASH_SUCCESS := Color(1.0, 0.95, 0.75, 0.85)
const FLASH_FAILED := Color(0.05, 0.0, 0.08, 0.6)

func _suspense() -> void:
	var tween := create_tween()
	for i in TWITCHES:
		# das zweite Zucken ist heftiger
		var angle := TWITCH_ANGLE * (1.0 + i * 0.6)
		tween.tween_property(_mon_texture, "rotation", angle, TWITCH_SECONDS)
		tween.tween_property(_mon_texture, "rotation", -angle, TWITCH_SECONDS * 2.0)
		tween.tween_property(_mon_texture, "rotation", 0.0, TWITCH_SECONDS)
		tween.tween_interval(TWITCH_PAUSE)
	# die Spirale hält den Atem an
	tween.tween_property(_spiral, "modulate", Color(0.6, 0.6, 0.6), HOLD_SECONDS * 0.5)
	tween.tween_interval(HOLD_SECONDS * 0.5)
	await tween.finished

## Aufschlag des Ergebnisses: Blitz über die ganze Fläche, Monster springt (Erfolg) oder reißt sich ruckartig los
func _impact(success: bool) -> void:
	_spiral.modulate = Color.WHITE
	var flash := ColorRect.new()
	flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flash.color = FLASH_SUCCESS if success else FLASH_FAILED
	_spiral.add_child(flash)
	flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fade := flash.create_tween()
	fade.tween_property(flash, "color:a", 0.0, 0.45).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_QUAD)
	fade.tween_callback(flash.queue_free)
	if success:
		_mon_texture.scale = PUNCH_SCALE
		create_tween().tween_property(_mon_texture, "scale", Vector2.ONE, 0.5) \
			.set_trans(Tween.TRANS_ELASTIC).set_ease(Tween.EASE_OUT)
		_pop_label()
	_shake_mon(SHAKE_PIXELS if success else SHAKE_PIXELS * 0.8, not success)

## Wackeln des Monsters; beim Losreißen nur seitlich, wie ein Ruck
func _shake_mon(pixels: float, sideways: bool) -> void:
	var rest := _mon_texture.position
	var tween := create_tween()
	var steps := 8
	for i in steps:
		var strength := pixels * (1.0 - float(i) / steps)
		var offset := Vector2(strength * (1 if i % 2 == 0 else -1), 0.0 if sideways else randf_range(-strength, strength))
		tween.tween_property(_mon_texture, "position", rest + offset, SHAKE_SECONDS / steps)
	tween.tween_property(_mon_texture, "position", rest, SHAKE_SECONDS / steps)

func _pop_label() -> void:
	msg.pivot_offset = msg.size / 2
	msg.scale = Vector2(1.4, 1.4)
	create_tween().tween_property(msg, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Das Monster wiegt sich, solange gelockt wird
func _start_sway() -> void:
	_sway = create_tween().set_loops().set_trans(Tween.TRANS_SINE)
	_sway.tween_property(_mon_texture, "scale", SWAY_SCALE, SWAY_SECONDS)
	_sway.tween_property(_mon_texture, "scale", Vector2.ONE, SWAY_SECONDS)

func _stop_sway() -> void:
	_sway.kill()
	_mon_texture.scale = Vector2.ONE

func _say(text: String) -> void:
	_call_label.text = text
	_call_label.visible_ratio = 0.0
	_call_label.modulate.a = 1.0
	var tween := create_tween()
	tween.tween_property(_call_label, "visible_ratio", 1.0, CALL_TYPE_SECONDS)
	tween.tween_interval(CALL_HOLD_SECONDS)
	tween.tween_property(_call_label, "modulate:a", 0.0, CALL_FADE_SECONDS)
	await tween.finished

func catch_mon(mon: Monster) -> void:
	catched = Helper.will_catch_mon(mon)
	if catched:
		Events.mon_is_catched.emit(mon)
		mon.unlock_skills()
		# Zusatzaktionen gibt es für eigene Monster nur über den Kerkermeister
		mon._initial_moves = Monster.BASE_MOVES
		# frisch gefangener Biom-Boss: sein Ei gibt es erst nach dem nächsten Biom-Boss (level_up.gd _add_egg_loot)
		if State.is_boss_fight:
			mon._caught_at_boss_depth = State.map_level
		State.catched_mons.append(mon)
		State.mark_mon_caught(mon._name)
		# Bonus-Kampf nach dem Endboss: der Weltenfresser ist ab jetzt als Ei freigeschaltet
		WorldEater.on_caught(mon)
		State.run_catches += 1
		State.enemy_mons.remove_at(State.enemy_mons.find(mon))

func display_progress(mon: Monster) -> void:
	if catched:
		msg.text = tr("BATTLE_CATCH_SUCCESS")
		_spawn_gold_sparkles()
	else:
		msg.text = tr("BATTLE_CATCH_FAILED")
		_spawn_black_rain()
		create_tween().tween_property(_mon_texture, "modulate", FAILED_MON_COLOR, 0.6)
	msg.visible = true
	_impact(catched)
	await get_tree().create_timer(RESULT_SECONDS).timeout
	visible = false
	msg.visible = false
	_particles.queue_free()
	_particles = null
	Events.finish_catching.emit(catched, mon)

func _new_particles(amount: int, lifetime: float) -> CPUParticles2D:
	var particles := CPUParticles2D.new()
	var pixel := Image.create(1, 1, false, Image.FORMAT_RGBA8)
	pixel.fill(Color.WHITE)
	particles.texture = ImageTexture.create_from_image(pixel)
	particles.amount = amount
	particles.lifetime = lifetime
	# unter den Texten, über dem Monster
	_spiral.add_child(particles)
	_spiral.move_child(particles, _mon_texture.get_index() + 1)
	_particles = particles
	return particles

## Goldene Funken sprühen rundum aus dem Monster und sinken dann ab
func _spawn_gold_sparkles() -> void:
	var sparkles := _new_particles(140, 1.6)
	sparkles.position = _mon_texture.get_rect().get_center()
	sparkles.emission_shape = CPUParticles2D.EMISSION_SHAPE_SPHERE
	sparkles.emission_sphere_radius = 90.0
	sparkles.direction = Vector2.UP
	sparkles.spread = 180.0
	sparkles.initial_velocity_min = 120.0
	sparkles.initial_velocity_max = 420.0
	sparkles.gravity = Vector2(0, 160)
	sparkles.scale_amount_min = 4.0
	sparkles.scale_amount_max = 10.0
	sparkles.explosiveness = 0.35
	var ramp := Gradient.new()
	ramp.colors = PackedColorArray([Color.WHITE, GOLD, GOLD_END])
	ramp.offsets = PackedFloat32Array([0.0, 0.25, 1.0])
	sparkles.color_ramp = ramp

## Pechschwarze Funken regnen von oben über die ganze Breite
func _spawn_black_rain() -> void:
	var rain := _new_particles(320, 1.8)
	rain.position = Vector2(_spiral.size.x / 2, -20.0)
	rain.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	rain.emission_rect_extents = Vector2(_spiral.size.x / 2, 10.0)
	rain.direction = Vector2.DOWN
	rain.spread = 4.0
	rain.initial_velocity_min = 260.0
	rain.initial_velocity_max = 520.0
	rain.gravity = Vector2(0, 180)
	rain.scale_amount_min = 4.0
	rain.scale_amount_max = 12.0
	rain.color = Color.BLACK
