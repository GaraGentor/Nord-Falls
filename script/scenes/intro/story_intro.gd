class_name StoryIntro
extends Control

## Story-Intro: läuft nur beim allerersten Spielstart (SaveManager "story_intro_seen"), nach dem Lade-Intro (intro.gd)
## und vor der Ei-Auswahl, wo dann die Tutorial-Frage kommt. Ein paar Szenen aus vorhandenen Bildern, Text fliegt
## herein, dazu Blitze, Donner, Wackeln, Schnee und Funken. Alles in Code, keine Videodatei.
##
## Szenen:
##  1. Norden bei Nacht, Blitze, das Lebewesen erscheint am Himmel
##  2. Ödland: das Lebewesen thront darüber, Monster werden nacheinander unterworfen (verfärben sich dunkel)
##  3. Burg: "Der Bund der Macht" knallt herein, Trainer und Monster stellen sich auf
##  4. Flug Richtung Norden, Schneesturm
##  5. Dreifachblitz, Titel und die Frage an den Spieler
##
## Überspringen: Knopf unten rechts, Esc, Leertaste oder Enter.
## Nochmal ansehen über die Einstellungen (play_over): dann als Ebene über der aktuellen Szene, am Ende blendet es
## sich einfach aus und man ist wieder, wo man war.

const NEXT_SCENE := "res://script/scenes/selection/selection.tscn"
const SAVE_KEY := "story_intro_seen"
const SCENE := "res://script/scenes/intro/story_intro.tscn"
## über allem anderen (Dialoge, Tutorial-Overlay)
const OVERLAY_LAYER := 120

const PIXEL_FONT := preload("res://script/ui/fonts/m5x7/m5x7.ttf")
const TITLE_FONT := preload("res://script/ui/fonts/upheaval/upheavtt.ttf")
const BG_MATERIAL := preload("res://script/ui/shader/background_living_material.tres")

const BG_NORTH := "res://assets/sczene_backgrounds/judgement.jpg"
const BG_WASTE := "res://assets/sczene_backgrounds/letzter wille.jpg"
const BG_CASTLE := "res://assets/sczene_backgrounds/kerkermeister.jpg"
const TRAINER_TEXTURE := "res://assets/npcs/trainer_cutout.png"
const TRAINER_MATERIAL := "res://script/scenes/trainer/trainer_npc_material.tres"
## das Lebewesen aus dem Norden: Schattenwesen mit roten Augen (mythisch)
const CREATURE := "84"

const TEXT_SIZE := 58
const TEXT_WIDTH := 1100.0
const TEXT_Y := 540.0
const BAR_HEIGHT := 56.0
const CHARS_PER_SECOND := 38.0
## Farben für hervorgehobene Wörter in den Texten ([color=...] in den Übersetzungen)
const COLOR_TEXT := Color(0.93, 0.93, 0.97)

var _stage: Control
var _bg: TextureRect
var _actors: Control
var _fx: Control
var _text_layer: Control
var _flash: ColorRect
var _fade: ColorRect
var _snow: CPUParticles2D
var _embers: CPUParticles2D
var _skip: Button
var _thunder: AudioStreamPlayer
var _rumble: AudioStreamPlayer

var _screen := Vector2(1280, 720)
var _shake := 0.0
## true: als Ebene über einer Szene abgespielt (play_over), am Ende kein Szenenwechsel
var replay := false
var _done := false
var _textures := {}

## Spielt das Intro als Ebene über der aktuellen Szene ab (Einstellungen). Verschwindet mit der Szene.
static func play_over(host: Node) -> StoryIntro:
	var layer := CanvasLayer.new()
	layer.layer = OVERLAY_LAYER
	var intro: StoryIntro = load(SCENE).instantiate()
	intro.replay = true
	layer.add_child(intro)
	host.add_child(layer)
	return intro

func _ready() -> void:
	_screen = get_viewport_rect().size
	_preload_textures()
	_build()
	_play()

func _preload_textures() -> void:
	for path in [BG_NORTH, BG_WASTE, BG_CASTLE, TRAINER_TEXTURE]:
		_textures[path] = load(path)

#region Aufbau

func _build() -> void:
	var black := ColorRect.new()
	black.color = Color.BLACK
	black.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	add_child(black)

	# alles, was wackelt, hängt an _stage
	_stage = Control.new()
	_stage.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_stage.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_stage)

	_bg = TextureRect.new()
	_bg.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_bg.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_bg.material = BG_MATERIAL
	# etwas größer als der Bildschirm, damit beim Wackeln und Zoomen kein Rand zu sehen ist
	_bg.position = Vector2(-40, -40)
	_bg.size = _screen + Vector2(80, 80)
	_bg.pivot_offset = _bg.size / 2.0
	_bg.modulate.a = 0.0
	_stage.add_child(_bg)

	_actors = Control.new()
	_actors.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_actors.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(_actors)

	_snow = _make_snow()
	_stage.add_child(_snow)
	_embers = _make_embers()
	_stage.add_child(_embers)

	_fx = Control.new()
	_fx.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_fx.mouse_filter = MOUSE_FILTER_IGNORE
	_stage.add_child(_fx)

	add_child(_make_vignette())

	# Kino-Balken oben und unten
	for top in [true, false]:
		var bar := ColorRect.new()
		bar.color = Color.BLACK
		bar.mouse_filter = MOUSE_FILTER_IGNORE
		bar.size = Vector2(_screen.x, BAR_HEIGHT)
		bar.position = Vector2(0, -BAR_HEIGHT if top else _screen.y)
		add_child(bar)
		create_tween().tween_property(bar, "position:y", 0.0 if top else _screen.y - BAR_HEIGHT, 1.2) \
			.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)

	_text_layer = Control.new()
	_text_layer.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_text_layer.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_text_layer)

	_flash = ColorRect.new()
	_flash.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_flash.color = Color(1, 1, 1, 0)
	_flash.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_flash)

	_fade = ColorRect.new()
	_fade.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_fade.color = Color(0, 0, 0, 0)
	_fade.mouse_filter = MOUSE_FILTER_IGNORE
	add_child(_fade)

	_skip = Button.new()
	_skip.text = tr("STORY_SKIP") + "  >>"
	_skip.flat = true
	_skip.focus_mode = FOCUS_NONE
	_skip.add_theme_font_override("font", PIXEL_FONT)
	_skip.add_theme_font_size_override("font_size", 32)
	_skip.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
	_skip.add_theme_color_override("font_hover_color", Color.WHITE)
	_skip.set_anchors_and_offsets_preset(PRESET_BOTTOM_RIGHT, PRESET_MODE_MINSIZE)
	_skip.grow_horizontal = GROW_DIRECTION_BEGIN
	_skip.grow_vertical = GROW_DIRECTION_BEGIN
	_skip.offset_right = -24
	_skip.offset_bottom = -8
	_skip.modulate.a = 0.0
	_skip.pressed.connect(_finish)
	add_child(_skip)
	create_tween().tween_property(_skip, "modulate:a", 1.0, 0.6).set_delay(1.5)

	_thunder = AudioStreamPlayer.new()
	_thunder.stream = _make_thunder_stream(2.6, false)
	_thunder.volume_db = -3.0
	_thunder.max_polyphony = 3
	add_child(_thunder)
	_rumble = AudioStreamPlayer.new()
	_rumble.stream = _make_thunder_stream(4.0, true)
	_rumble.volume_db = -10.0
	add_child(_rumble)

func _make_snow() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 180
	p.lifetime = 9.0
	p.preprocess = 9.0
	p.position = Vector2(_screen.x / 2.0, -20)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(_screen.x * 0.75, 10)
	p.direction = Vector2(0.3, 1)
	p.spread = 15.0
	p.initial_velocity_min = 40.0
	p.initial_velocity_max = 90.0
	p.gravity = Vector2(25, 20)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 4.0
	p.color = Color(1, 1, 1, 0.75)
	p.emitting = false
	return p

func _make_embers() -> CPUParticles2D:
	var p := CPUParticles2D.new()
	p.amount = 60
	p.lifetime = 5.0
	p.preprocess = 5.0
	p.position = Vector2(_screen.x / 2.0, _screen.y + 10)
	p.emission_shape = CPUParticles2D.EMISSION_SHAPE_RECTANGLE
	p.emission_rect_extents = Vector2(_screen.x * 0.6, 10)
	p.direction = Vector2(0, -1)
	p.spread = 25.0
	p.initial_velocity_min = 50.0
	p.initial_velocity_max = 120.0
	p.gravity = Vector2(10, -10)
	p.scale_amount_min = 2.0
	p.scale_amount_max = 5.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1.0, 0.8, 0.35, 1.0))
	ramp.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
	p.color_ramp = ramp
	p.emitting = false
	return p

func _make_vignette() -> TextureRect:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(0, 0, 0, 0))
	gradient.set_color(1, Color(0, 0, 0, 0.85))
	gradient.add_point(0.55, Color(0, 0, 0, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.05, 0.5)
	tex.width = 256
	tex.height = 256
	var rect := TextureRect.new()
	rect.texture = tex
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_SCALE
	rect.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	return rect

## Donner als selbst erzeugtes Rauschen: kurzer heller Knall, danach tiefes Grollen, das ausklingt.
## rumble_only: nur leises, langes Grollen ohne Knall (Hintergrund am Anfang)
func _make_thunder_stream(seconds: float, rumble_only: bool) -> AudioStreamWAV:
	var rate := 22050
	var count := int(seconds * rate)
	var data := PackedByteArray()
	data.resize(count * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7 if rumble_only else 13
	var brown := 0.0
	var wobble := 0.0
	var samples := PackedFloat32Array()
	samples.resize(count)
	var peak := 0.0001
	for i in count:
		var t := float(i) / rate
		var white := rng.randf_range(-1.0, 1.0)
		brown = (brown + 0.03 * white) / 1.03
		# langsam schwankende Lautstärke, damit das Grollen "rollt"
		if i % 900 == 0:
			wobble = rng.randf_range(0.45, 1.0)
		var value: float
		if rumble_only:
			var env := minf(t / 1.2, 1.0) * minf((seconds - t) / 1.5, 1.0)
			value = brown * env * wobble
		else:
			var crack := white * exp(-t * 28.0) * 0.6
			var rumble := brown * exp(-t * 1.4) * minf(t / 0.05, 1.0) * wobble
			value = crack + rumble
		samples[i] = value
		peak = maxf(peak, absf(value))
	for i in count:
		data.encode_s16(i * 2, int(clampf(samples[i] / peak * 0.9, -1.0, 1.0) * 32767.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = rate
	stream.stereo = false
	stream.data = data
	return stream

#endregion

#region Ablauf

func _play() -> void:
	# eigenes Lied fürs Intro (Music.INTRO_TRACK), danach geht die Musik von vorher weiter
	Music.play_intro()
	_rumble.play()
	if not await _scene_north(): return
	if not await _scene_subjugation(): return
	if not await _scene_alliance(): return
	if not await _scene_journey(): return
	if not await _scene_title(): return
	_finish()

## 1. Norden bei Nacht, das Lebewesen erscheint
func _scene_north() -> bool:
	_set_background(BG_NORTH, Color(0.32, 0.38, 0.6), 1.18, 1.05, 9.0)
	_snow.emitting = true
	if not await _beat(1.0): return false
	_lightning(Vector2(880, 250), 1.0)
	if not await _beat(0.5): return false
	_say("STORY_1", Vector2.LEFT)
	if not await _beat(2.6): return false
	# das Lebewesen am Himmel, im Licht des zweiten Blitzes
	var creature := _mon(CREATURE, 460.0, Vector2(_screen.x / 2.0, 250))
	creature.modulate = Color(0.5, 0.15, 0.2, 0.0)
	creature.scale = Vector2.ONE * 0.8
	_lightning(Vector2(440, 260), 1.2)
	_lightning(Vector2(820, 300), 0.8)
	var t := create_tween().set_parallel()
	t.tween_property(creature, "modulate", Color(0.75, 0.3, 0.35, 0.9), 0.9)
	t.tween_property(creature, "scale", Vector2.ONE, 2.5).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	_float(creature, 10.0, 2.2)
	if not await _beat(3.2): return false
	await _clear_text()
	return await _flash_cut()

## 2. Ödland: Monster werden unterworfen
func _scene_subjugation() -> bool:
	_clear_actors()
	_set_background(BG_WASTE, Color(0.55, 0.32, 0.38), 1.0, 1.1, 9.0)
	_snow.emitting = false
	var creature := _mon(CREATURE, 560.0, Vector2(_screen.x / 2.0, 230))
	creature.modulate = Color(0.85, 0.4, 0.45, 0.0)
	create_tween().tween_property(creature, "modulate:a", 0.95, 1.0)
	_pulse(creature, 1.06, 1.4)
	var victims := _random_mons([Enums.MON_RARITY.COMMON, Enums.MON_RARITY.UNCOMMON], 4)
	var spots := [Vector2(220, 520), Vector2(480, 545), Vector2(800, 545), Vector2(1060, 520)]
	var sprites: Array[TextureRect] = []
	for i in victims.size():
		var mon := _mon(victims[i], 170.0, spots[i])
		mon.modulate.a = 0.0
		var t := create_tween()
		t.tween_interval(0.15 * i)
		t.tween_property(mon, "modulate:a", 1.0, 0.4)
		sprites.append(mon)
	if not await _beat(0.8): return false
	_say("STORY_2", Vector2.RIGHT, 150.0)
	if not await _beat(0.8): return false
	# einer nach dem anderen: Blitz, dann wird er dunkel und duckt sich
	var order := range(sprites.size())
	order.shuffle()
	for i in order:
		var mon: TextureRect = sprites[i]
		_lightning(mon.position + mon.size * Vector2(0.5, 0.3), 0.7, Color(0.85, 0.5, 1.0))
		var t := create_tween().set_parallel()
		t.tween_property(mon, "modulate", Color(0.32, 0.18, 0.42), 0.35)
		t.tween_property(mon, "scale", Vector2(1.05, 0.85), 0.35).set_trans(Tween.TRANS_BACK)
		t.tween_property(mon, "position:y", mon.position.y + 14.0, 0.35)
		if not await _beat(0.65): return false
	if not await _beat(1.4): return false
	await _clear_text()
	return await _fade_cut()

## 3. Burg: der Bund der Macht
func _scene_alliance() -> bool:
	_clear_actors()
	_set_background(BG_CASTLE, Color(1.0, 0.85, 0.7), 1.08, 1.0, 10.0)
	_embers.emitting = true
	if not await _beat(0.6): return false
	# Banner knallt herein
	var banner := _make_label(tr("STORY_ALLIANCE"), TITLE_FONT, 76, Color(1.0, 0.82, 0.35))
	banner.position = Vector2((_screen.x - TEXT_WIDTH) / 2.0, 90)
	banner.pivot_offset = Vector2(TEXT_WIDTH / 2.0, 40)
	banner.scale = Vector2.ONE * 3.0
	banner.modulate.a = 0.0
	_text_layer.add_child(banner)
	var t := create_tween().set_parallel()
	t.tween_property(banner, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	t.tween_property(banner, "modulate:a", 1.0, 0.25)
	if not await _beat(0.35): return false
	# Aufprall nur als Wackeln, ohne Blitz und Donner (die gehören zum Lebewesen)
	_shake = 18.0
	if not await _beat(0.4): return false
	# Trainer in der Mitte, Monster springen von beiden Seiten dazu
	var trainer := TextureRect.new()
	trainer.texture = _textures[TRAINER_TEXTURE]
	trainer.material = load(TRAINER_MATERIAL)
	trainer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	trainer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	trainer.size = Vector2(240, 360)
	trainer.position = Vector2((_screen.x - trainer.size.x) / 2.0, 640)
	trainer.modulate.a = 0.0
	_actors.add_child(trainer)
	var tt := create_tween().set_parallel()
	tt.tween_property(trainer, "position:y", 190.0, 0.6).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tt.tween_property(trainer, "modulate:a", 1.0, 0.3)
	var team := _random_mons([Enums.MON_RARITY.RARE, Enums.MON_RARITY.EPIC, Enums.MON_RARITY.LEGENDARY], 4)
	var spots := [Vector2(330, 380), Vector2(150, 430), Vector2(950, 380), Vector2(1130, 430)]
	for i in team.size():
		var spot: Vector2 = spots[i]
		var from_left := spot.x < _screen.x / 2.0
		var mon := _mon(team[i], 200.0, spot + Vector2(-700 if from_left else 700, 0))
		mon.flip_h = not from_left
		var target_x := spot.x - mon.size.x / 2.0
		var mt := create_tween()
		mt.tween_interval(0.35 + 0.2 * i)
		mt.tween_property(mon, "position:x", target_x, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		mt.tween_callback(func(): _shake = maxf(_shake, 6.0))
	if not await _beat(1.4): return false
	_say("STORY_3", Vector2.LEFT)
	if not await _beat(3.6): return false
	await _clear_text()
	return await _fade_cut()

## 4. Aufbruch nach Norden: Kamera fährt auf die Berge zu, Schneesturm
func _scene_journey() -> bool:
	_clear_actors()
	_embers.emitting = false
	_set_background(BG_NORTH, Color(0.55, 0.62, 0.8), 1.0, 1.45, 8.0)
	_snow.emitting = true
	_snow.gravity = Vector2(160, 40)
	_snow.speed_scale = 1.8
	var creature := _mon(CREATURE, 300.0, Vector2(_screen.x / 2.0, 200))
	creature.modulate = Color(0.4, 0.1, 0.15, 0.0)
	create_tween().tween_property(creature, "modulate:a", 0.5, 2.0)
	_pulse(creature, 1.08, 1.0)
	if not await _beat(0.6): return false
	_say("STORY_4", Vector2.RIGHT, 110.0)
	if not await _beat(3.0): return false
	_say("STORY_5", Vector2.LEFT, 0.0)
	if not await _beat(2.6): return false
	await _clear_text()
	return true

## 5. Dreifachblitz, Titel, Frage an den Spieler
func _scene_title() -> bool:
	# Abstand der Blitze bewusst >= 0,4 s: höchstens ~2 Lichtblitze pro Sekunde (Epilepsie, WCAG max. 3/s)
	for i in 3:
		_lightning(Vector2(randf_range(250, 1030), randf_range(250, 450)), 1.0)
		if not await _beat(0.45): return false
	_flash_screen(Color.WHITE, 0.6, 1.2)
	_clear_actors()
	_snow.emitting = false
	_bg.modulate.a = 0.0
	var title := _make_label("To the North", PIXEL_FONT, 140, Color.WHITE)
	title.position = Vector2((_screen.x - TEXT_WIDTH) / 2.0, 230)
	title.pivot_offset = Vector2(TEXT_WIDTH / 2.0, 60)
	title.scale = Vector2.ONE * 1.6
	_text_layer.add_child(title)
	var t := create_tween()
	t.tween_property(title, "scale", Vector2.ONE, 0.5).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_shake = 14.0
	if not await _beat(1.2): return false
	_say("STORY_6", Vector2.ZERO, 30.0)
	if not await _beat(2.8): return false
	return true

## Speichert, dass das Intro gesehen wurde, blendet aus und geht zur Ei-Auswahl (auch beim Überspringen).
## Beim Nochmal-Ansehen (replay) blendet es nur aus und verschwindet.
func _finish() -> void:
	if _done:
		return
	_done = true
	_skip.disabled = true
	Music.end_intro()
	var t := create_tween().set_parallel()
	t.tween_property(_rumble, "volume_db", -60.0, 0.5)
	if replay:
		# zurück zur Szene darunter: alles blendet aus
		t.tween_property(self, "modulate:a", 0.0, 0.5)
		await t.finished
		get_parent().queue_free()
		return
	SaveManager.save_data[SAVE_KEY] = true
	SaveManager.save_game()
	t.tween_property(_fade, "color:a", 1.0, 0.5)
	await t.finished
	SceneLoader.change_scene(NEXT_SCENE)

## verschwindet das Intro vorzeitig (Szenenwechsel unter dem Overlay), läuft die Musik trotzdem normal weiter
func _exit_tree() -> void:
	if not _done:
		Music.end_intro()

func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("ui_cancel") or event.is_action_pressed("ui_accept"):
		get_viewport().set_input_as_handled()
		_finish()

## Wartet und meldet, ob das Intro noch läuft. Eigener Timer als Kind: wird die Szene gewechselt, verschwindet er mit
## und die wartende Funktion läuft nie weiter (statt auf einem gelöschten Node).
func _beat(seconds: float) -> bool:
	if _done:
		return false
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = seconds
	add_child(timer)
	timer.start()
	await timer.timeout
	timer.queue_free()
	return not _done

#endregion

#region Bausteine

## Hintergrund wechseln: Farbe (dunkel getönt), langsamer Zoom von zoom_from nach zoom_to
func _set_background(path: String, tint: Color, zoom_from: float, zoom_to: float, seconds: float) -> void:
	_bg.texture = _textures[path]
	_bg.modulate = Color(tint, 0.0)
	_bg.scale = Vector2.ONE * zoom_from
	var t := create_tween().set_parallel()
	t.tween_property(_bg, "modulate:a", 1.0, 0.8)
	t.tween_property(_bg, "scale", Vector2.ONE * zoom_to, seconds).set_trans(Tween.TRANS_SINE)

## Monsterbild mit Mittelpunkt center
func _mon(mon_name: String, display_size: float, center: Vector2) -> TextureRect:
	var rect := TextureRect.new()
	rect.texture = Monmap.texture(mon_name, display_size)
	rect.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	rect.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	rect.material = Monmap.MONSTER_MATERIAL
	rect.mouse_filter = MOUSE_FILTER_IGNORE
	rect.size = Vector2.ONE * display_size
	rect.pivot_offset = rect.size / 2.0
	rect.position = center - rect.size / 2.0
	_actors.add_child(rect)
	return rect

func _random_mons(rarities: Array, count: int) -> Array:
	var names: Array = Monmap.mons.filter(func(m): return m.rarity in rarities).map(func(m): return m.name)
	names.shuffle()
	return names.slice(0, count)

func _clear_actors() -> void:
	for child in _actors.get_children():
		child.queue_free()

## sanftes Auf und Ab
func _float(node: Control, distance: float, period: float) -> void:
	var base := node.position.y
	var t := node.create_tween().set_loops()
	t.tween_property(node, "position:y", base - distance, period / 2.0).set_trans(Tween.TRANS_SINE)
	t.tween_property(node, "position:y", base, period / 2.0).set_trans(Tween.TRANS_SINE)

## bedrohliches Pulsieren
func _pulse(node: Control, amount: float, period: float) -> void:
	var t := node.create_tween().set_loops()
	t.tween_property(node, "scale", Vector2.ONE * amount, period / 2.0).set_trans(Tween.TRANS_SINE)
	t.tween_property(node, "scale", Vector2.ONE, period / 2.0).set_trans(Tween.TRANS_SINE)

func _make_label(text: String, font: Font, font_size: int, color: Color) -> Label:
	var label := Label.new()
	label.text = text
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.size = Vector2(TEXT_WIDTH, 0)
	label.add_theme_font_override("font", font)
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_color", color)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.9))
	label.add_theme_constant_override("outline_size", 12)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.6))
	label.add_theme_constant_override("shadow_offset_x", 4)
	label.add_theme_constant_override("shadow_offset_y", 4)
	label.mouse_filter = MOUSE_FILTER_IGNORE
	return label

## Text fliegt aus Richtung from herein (Vector2.ZERO: zoomt nur auf) und schreibt sich dabei Buchstabe für Buchstabe.
## lift: so viel höher als die Standardzeile
func _say(key: String, from: Vector2, lift := 0.0) -> RichTextLabel:
	var label := RichTextLabel.new()
	label.bbcode_enabled = true
	label.fit_content = true
	label.scroll_active = false
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.mouse_filter = MOUSE_FILTER_IGNORE
	label.text = "[center]%s[/center]" % tr(key)
	label.add_theme_font_override("normal_font", PIXEL_FONT)
	label.add_theme_font_size_override("normal_font_size", TEXT_SIZE)
	label.add_theme_color_override("default_color", COLOR_TEXT)
	label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	label.add_theme_constant_override("outline_size", 10)
	label.add_theme_color_override("font_shadow_color", Color(0, 0, 0, 0.5))
	label.add_theme_constant_override("shadow_offset_x", 3)
	label.add_theme_constant_override("shadow_offset_y", 3)
	label.size = Vector2(TEXT_WIDTH, 0)
	var rest := Vector2((_screen.x - TEXT_WIDTH) / 2.0, TEXT_Y - lift)
	label.position = rest + from * 260.0
	label.pivot_offset = Vector2(TEXT_WIDTH / 2.0, 30)
	label.scale = Vector2.ONE * (1.4 if from == Vector2.ZERO else 1.0)
	label.modulate.a = 0.0
	label.visible_ratio = 0.0
	_text_layer.add_child(label)
	var chars := label.get_total_character_count()
	var t := create_tween().set_parallel()
	t.tween_property(label, "position", rest, 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_property(label, "scale", Vector2.ONE, 0.55).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_property(label, "modulate:a", 1.0, 0.3)
	t.tween_property(label, "visible_ratio", 1.0, maxf(chars / CHARS_PER_SECOND, 0.3))
	return label

## alle Texte fliegen nach oben weg und verblassen
func _clear_text() -> void:
	var labels := _text_layer.get_children()
	if labels.is_empty():
		return
	var t := create_tween().set_parallel()
	for label in labels:
		t.tween_property(label, "modulate:a", 0.0, 0.4)
		t.tween_property(label, "position:y", label.position.y - 30.0, 0.4).set_trans(Tween.TRANS_SINE)
	await t.finished
	for label in labels:
		label.queue_free()

## Blitz von oben nach target: gezackte Linie mit Leuchten und Ästen, Bildschirmblitz, Wackeln, Donner
func _lightning(target: Vector2, strength: float, color := Color(0.8, 0.9, 1.0)) -> void:
	var start := Vector2(target.x + randf_range(-160, 160), -BAR_HEIGHT)
	var points := _bolt_points(start, target, 14, 46.0)
	var bolt := Node2D.new()
	_fx.add_child(bolt)
	_add_bolt_line(bolt, points, 22.0 * strength, Color(color, 0.25))
	_add_bolt_line(bolt, points, 9.0 * strength, Color(color, 0.6))
	_add_bolt_line(bolt, points, 3.5 * strength, Color.WHITE)
	# Äste
	for i in randi_range(1, 3):
		var from_index := randi_range(3, points.size() - 4)
		var branch_start := points[from_index]
		var branch_end := branch_start + Vector2(randf_range(-170, 170), randf_range(60, 170))
		var branch := _bolt_points(branch_start, branch_end, 6, 22.0)
		_add_bolt_line(bolt, branch, 8.0 * strength, Color(color, 0.35))
		_add_bolt_line(bolt, branch, 2.0 * strength, Color(1, 1, 1, 0.9))
	# Aufschlag
	var glow := _make_glow(color)
	glow.position = target
	glow.scale = Vector2.ONE * 1.5 * strength
	bolt.add_child(glow)
	var t := create_tween()
	# nur einmal aufleuchten und ausblenden, kein Flackern (Epilepsie)
	bolt.modulate.a = 0.0
	t.tween_property(bolt, "modulate:a", 1.0, 0.06)
	t.tween_property(bolt, "modulate:a", 0.0, 0.4)
	t.tween_callback(bolt.queue_free)
	# Vollbild-Aufhellung bewusst sanft gehalten (Epilepsie)
	_flash_screen(color.lerp(Color.WHITE, 0.5), 0.35 * strength, 0.45)
	# Hintergrund kurz aufhellen
	var lit := create_tween()
	lit.tween_property(_bg, "self_modulate", Color(1.5, 1.5, 1.65), 0.06)
	lit.tween_property(_bg, "self_modulate", Color.WHITE, 0.45)
	_shake = maxf(_shake, 16.0 * strength)
	_play_thunder(strength)

func _bolt_points(from: Vector2, to: Vector2, segments: int, jitter: float) -> PackedVector2Array:
	var points := PackedVector2Array()
	var normal := (to - from).orthogonal().normalized()
	for i in segments + 1:
		var f := float(i) / segments
		var p := from.lerp(to, f)
		if i > 0 and i < segments:
			p += normal * randf_range(-jitter, jitter) * sin(f * PI)
		points.append(p)
	return points

func _add_bolt_line(parent: Node2D, points: PackedVector2Array, width: float, color: Color) -> void:
	var line := Line2D.new()
	line.points = points
	line.width = width
	line.default_color = color
	line.joint_mode = Line2D.LINE_JOINT_ROUND
	line.begin_cap_mode = Line2D.LINE_CAP_ROUND
	line.end_cap_mode = Line2D.LINE_CAP_ROUND
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	line.material = add
	parent.add_child(line)

func _make_glow(color: Color) -> Sprite2D:
	var gradient := Gradient.new()
	gradient.set_color(0, Color(1, 1, 1, 1))
	gradient.set_color(1, Color(color, 0))
	var tex := GradientTexture2D.new()
	tex.gradient = gradient
	tex.fill = GradientTexture2D.FILL_RADIAL
	tex.fill_from = Vector2(0.5, 0.5)
	tex.fill_to = Vector2(1.0, 0.5)
	tex.width = 128
	tex.height = 128
	var sprite := Sprite2D.new()
	sprite.texture = tex
	var add := CanvasItemMaterial.new()
	add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	sprite.material = add
	return sprite

func _flash_screen(color: Color, alpha: float, seconds := 0.35) -> void:
	_flash.color = Color(color, alpha)
	create_tween().tween_property(_flash, "color:a", 0.0, seconds).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)

func _play_thunder(strength: float) -> void:
	_thunder.pitch_scale = randf_range(0.75, 1.1)
	_thunder.volume_db = linear_to_db(clampf(0.4 + 0.6 * strength, 0.1, 1.0)) - 7.0
	_thunder.play()

## Szenenwechsel per Blitz: weiß aufblenden, dahinter wird umgebaut
func _flash_cut() -> bool:
	_flash.color = Color(1, 1, 1, 0)
	var t := create_tween()
	t.tween_property(_flash, "color:a", 1.0, 0.15)
	await t.finished
	_bg.modulate.a = 0.0
	create_tween().tween_property(_flash, "color:a", 0.0, 0.6)
	return not _done

## Szenenwechsel über Schwarz
func _fade_cut() -> bool:
	var t := create_tween().set_parallel()
	t.tween_property(_bg, "modulate:a", 0.0, 0.6)
	t.tween_property(_actors, "modulate:a", 0.0, 0.6)
	await t.finished
	_actors.modulate.a = 1.0
	return not _done

func _process(delta: float) -> void:
	if _shake > 0.1:
		_stage.position = Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
		_shake = lerpf(_shake, 0.0, minf(delta * 7.0, 1.0))
	else:
		_stage.position = Vector2.ZERO

#endregion
