class_name FinalBossIntro
extends Control

## Auftritt des Endbosses (State.is_final_boss), bevor seine Boss-Relikte vorgestellt werden (battle.gd _ready):
## der Boss taucht groß aus der Dunkelheit auf und lacht, zwei Blitze schlagen ein (weißer Blitz, Zacken über den
## ganzen Bildschirm, Wackeln), dann seine Drohung. Ein Klick überspringt die Wartezeit nach einem Text.

const THEME := preload("res://script/ui/materials/pixel_font_theme.tres")
const BACKDROP_COLOR := Color(0, 0, 0, 0.88)
const TEXT_COLOR := Color(0.92, 0.9, 0.85)
const THREAT_COLOR := Color(0.93, 0.25, 0.2)
const BOLT_COLOR := Color(0.8, 0.85, 1.0)
const TEXT_FONT_SIZE := 40
const THREAT_FONT_SIZE := 64
const TEXT_WIDTH := 1100
const BOSS_SIZE := 420.0

const FADE_SECONDS := 0.5
const RISE_SECONDS := 1.2
const RISE_OFFSET := 60.0
const LAUGH_TYPE_SECONDS := 2.4
const THREAT_TYPE_SECONDS := 1.0
## Lesezeit nach einem Text (Klick überspringt)
const READ_SECONDS := 2.2
## Lachen: der Boss hüpft im Takt
const LAUGH_BOB := 0.06
const LAUGH_BEAT := 0.14
## Blitze
const FLASH_SECONDS := 0.45
const BOLT_SECONDS := 0.35
const BETWEEN_BOLTS := 0.45
const SHAKE_STRENGTH := 26.0
const SHAKE_DECAY := 5.0

var _content: Control
var _boss: TextureRect
var _text: Label
var _flash: ColorRect
var _bolts: Bolts
var _shake := 0.0
var _clicked := false

func _ready() -> void:
	theme = THEME
	z_index = 16
	mouse_filter = Control.MOUSE_FILTER_STOP
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var backdrop := ColorRect.new()
	backdrop.color = BACKDROP_COLOR
	backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(backdrop)
	backdrop.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

	# wackelt bei Blitzen als Ganzes
	_content = Control.new()
	_content.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_content)
	_content.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var center := CenterContainer.new()
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_content.add_child(center)
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 24)
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	center.add_child(box)

	# eigener Halter, damit der Boss schweben und hüpfen kann, ohne das Layout zu verschieben
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(BOSS_SIZE, BOSS_SIZE)
	holder.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(holder)
	_boss = TextureRect.new()
	_boss.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_boss.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_boss.size = Vector2(BOSS_SIZE, BOSS_SIZE)
	_boss.pivot_offset = Vector2(BOSS_SIZE / 2, BOSS_SIZE)
	_boss.material = Monmap.MONSTER_MATERIAL
	_boss.mouse_filter = Control.MOUSE_FILTER_IGNORE
	holder.add_child(_boss)

	_text = Label.new()
	_text.custom_minimum_size.x = TEXT_WIDTH
	_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_text.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_text.add_theme_font_size_override("font_size", TEXT_FONT_SIZE)
	_text.add_theme_color_override("font_color", TEXT_COLOR)
	_text.add_theme_color_override("font_outline_color", Color.BLACK)
	_text.add_theme_constant_override("outline_size", 8)
	_text.mouse_filter = Control.MOUSE_FILTER_IGNORE
	box.add_child(_text)

	_bolts = Bolts.new()
	add_child(_bolts)
	_flash = ColorRect.new()
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_flash)
	_flash.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

func _input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_clicked = true

func _process(delta: float) -> void:
	if _shake > 0.0:
		_shake = maxf(0.0, _shake - SHAKE_DECAY * delta * SHAKE_STRENGTH)
		_content.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
	elif _content.position != Vector2.ZERO:
		_content.position = Vector2.ZERO

## Spielt den ganzen Auftritt und entfernt sich danach selbst. laugh_key/threat_key: eigene Texte (Bonus-Kampf WorldEater)
func play(boss: Monster, laugh_key := "FINAL_BOSS_LAUGH", threat_key := "FINAL_BOSS_THREAT") -> void:
	_boss.texture = Monmap.texture(boss._name, Monmap.MEDIUM)
	modulate.a = 0.0
	_boss.modulate = Color(0, 0, 0, 0)
	_boss.position.y = RISE_OFFSET
	_boss.scale = Vector2.ONE * 0.85
	await create_tween().tween_property(self, "modulate:a", 1.0, FADE_SECONDS).finished

	# aus der Dunkelheit emporsteigen
	var rise := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	rise.tween_property(_boss, "modulate", Color.WHITE, RISE_SECONDS)
	rise.tween_property(_boss, "position:y", 0.0, RISE_SECONDS)
	rise.tween_property(_boss, "scale", Vector2.ONE, RISE_SECONDS)
	await rise.finished

	# Lachen
	var laugh := _laugh()
	await _say(tr(laugh_key), TEXT_FONT_SIZE, TEXT_COLOR, LAUGH_TYPE_SECONDS)
	laugh.kill()
	_boss.scale = Vector2.ONE
	await _wait_read()

	# Blitz, Blitz
	create_tween().tween_property(_text, "modulate:a", 0.0, 0.2)
	for i in 2:
		await _strike()
		await get_tree().create_timer(BETWEEN_BOLTS).timeout

	# Drohung
	_text.modulate.a = 1.0
	create_tween().tween_property(_boss, "scale", Vector2.ONE * 1.12, THREAT_TYPE_SECONDS) \
		.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	_shake = SHAKE_STRENGTH * 0.4
	await _say(tr(threat_key), THREAT_FONT_SIZE, THREAT_COLOR, THREAT_TYPE_SECONDS)
	await _wait_read()

	await create_tween().tween_property(self, "modulate:a", 0.0, FADE_SECONDS).finished
	queue_free()

## Der Boss hüpft lachend auf und ab, bis der Tween beendet wird
func _laugh() -> Tween:
	var tween := create_tween().set_loops()
	tween.tween_property(_boss, "scale", Vector2(1.0 + LAUGH_BOB * 0.5, 1.0 - LAUGH_BOB), LAUGH_BEAT)
	tween.tween_property(_boss, "scale", Vector2(1.0 - LAUGH_BOB * 0.3, 1.0 + LAUGH_BOB), LAUGH_BEAT)
	return tween

## Text tippt sich ein (ein Klick zeigt ihn sofort ganz)
func _say(text: String, font_size: int, color: Color, seconds: float) -> void:
	_text.text = text
	_text.add_theme_font_size_override("font_size", font_size)
	_text.add_theme_color_override("font_color", color)
	_text.visible_ratio = 0.0
	_clicked = false
	var tween := create_tween()
	tween.tween_property(_text, "visible_ratio", 1.0, seconds)
	while tween.is_running():
		if _clicked:
			tween.kill()
			_text.visible_ratio = 1.0
			break
		await get_tree().process_frame
	_clicked = false

func _wait_read() -> void:
	_clicked = false
	var left := READ_SECONDS
	while left > 0.0 and not _clicked:
		await get_tree().process_frame
		left -= get_process_delta_time()
	_clicked = false

## Ein Blitz: weißes Aufleuchten, Zacken vom oberen Rand zum Boss, der Boss leuchtet auf, alles wackelt
func _strike() -> void:
	var target := _boss.get_global_rect().get_center() - global_position
	_bolts.strike(Vector2(randf_range(0.2, 0.8) * size.x, -20.0), target, BOLT_SECONDS)
	_flash.color.a = 0.9
	create_tween().tween_property(_flash, "color:a", 0.0, FLASH_SECONDS).set_ease(Tween.EASE_OUT)
	_boss.modulate = Color(2.2, 2.2, 2.6)
	create_tween().tween_property(_boss, "modulate", Color.WHITE, FLASH_SECONDS)
	_shake = SHAKE_STRENGTH
	await get_tree().create_timer(FLASH_SECONDS).timeout

## Gezackte Blitze über den ganzen Bildschirm, flackern bei jedem Bild neu
class Bolts extends Node2D:
	var _from: Vector2
	var _to: Vector2
	var _left := 0.0
	var _total := 1.0

	func strike(from: Vector2, to: Vector2, seconds: float) -> void:
		_from = from
		_to = to
		_left = seconds
		_total = seconds

	func _process(delta: float) -> void:
		if _left <= 0.0:
			return
		_left -= delta
		queue_redraw()

	func _draw() -> void:
		if _left <= 0.0:
			return
		var alpha := clampf(_left / _total, 0.0, 1.0)
		var main := _bolt(_from, _to, (_to - _from).length() * 0.18, 6)
		_draw_bolt(main, 7.0, alpha)
		# Äste
		for i in 3:
			var start := main[randi_range(main.size() / 5, main.size() * 3 / 4)]
			var dir := (_to - _from).normalized().rotated(randf_range(-0.9, 0.9))
			var branch := _bolt(start, start + dir * randf_range(120.0, 260.0), 40.0, 4)
			_draw_bolt(branch, 3.0, alpha * 0.8)
		draw_circle(_to, 90.0, Color(BOLT_COLOR, 0.35 * alpha))

	func _bolt(a: Vector2, b: Vector2, jag: float, depth: int) -> PackedVector2Array:
		var points := PackedVector2Array([a, b])
		var disp := jag
		for d in depth:
			var next := PackedVector2Array()
			for i in points.size() - 1:
				var p0 := points[i]
				var p1 := points[i + 1]
				next.append(p0)
				next.append((p0 + p1) / 2.0 + (p1 - p0).orthogonal().normalized() * randf_range(-disp, disp))
			next.append(points[points.size() - 1])
			points = next
			disp *= 0.5
		return points

	func _draw_bolt(points: PackedVector2Array, width: float, alpha: float) -> void:
		draw_polyline(points, Color(BOLT_COLOR, 0.25 * alpha), width * 4.0, true)
		draw_polyline(points, Color(BOLT_COLOR, 0.9 * alpha), width * 1.4, true)
		draw_polyline(points, Color(1, 1, 1, alpha), width * 0.5 + 1.0, true)
