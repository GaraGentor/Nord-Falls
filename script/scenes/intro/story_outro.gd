class_name StoryOutro
extends StoryIntro

## Story-Outro: läuft nur einmal im ganzen Spiel, nach dem ersten Sieg über den Endboss (WorldEater, SaveManager
## "world_eater_outro_seen"), wenn seine Boss-Relikte zerbrochen sind. Gleicher Stil wie das Story-Intro (Bausteine
## von StoryIntro), als Ebene über dem Kampf. Am Ende blendet es aus und finished kommt.
##
## Szenen:
##  1. Der Weltenfresser wankt, Lichtrisse brechen aus ihm heraus, er bläht sich auf und explodiert
##     (Schockwellen, Splitter, ein einziger großer Lichtblitz)
##  2. Sonnenaufgang im Norden, die Dunkelheit weicht
##  3. Die unterworfenen Monster aus dem Intro werden befreit (bekommen ihre Farben zurück und hüpfen)
##  4. Burg: der Bund der Macht feiert mit Feuerwerk
##  5. Titel "Frieden", danach pulsiert im Dunkeln das mythische Ei (leitet zum Hinweis WorldEaterDialog über)
##
## Überspringen: Knopf unten rechts, Esc, Leertaste oder Enter.

signal finished

const GOLD := Color(1.0, 0.82, 0.35)
const PURPLE := Color(0.75, 0.35, 1.0)
const FIREWORK_COLORS := [Color(1.0, 0.82, 0.35), Color(0.55, 0.85, 1.0), Color(0.6, 0.95, 0.6), Color(1.0, 0.5, 0.6),
	Color(0.85, 0.6, 1.0)]
const EGG_SIZE := 190.0

var _pop: AudioStreamPlayer
## zitternder Weltenfresser (_process)
var _tremble_node: Control
var _tremble_base := Vector2.ZERO
var _tremble := 0.0
## Lichtrisse, verschwinden mit der Explosion
var _rays: Array[Node2D] = []

## Spielt das Outro als Ebene über host ab. await outro.finished
static func present(host: Node) -> StoryOutro:
	var layer := CanvasLayer.new()
	layer.layer = OVERLAY_LAYER
	var outro := StoryOutro.new()
	outro.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(outro)
	host.add_child(layer)
	return outro

func _build() -> void:
	super()
	# Feuerwerk: kurzer, heller Knall
	_pop = AudioStreamPlayer.new()
	_pop.stream = _make_thunder_stream(0.9, false)
	_pop.volume_db = -14.0
	_pop.max_polyphony = 4
	add_child(_pop)

#region Ablauf

func _play() -> void:
	Music.play_intro()
	_rumble.play()
	if not await _scene_collapse(): return
	if not await _scene_dawn(): return
	if not await _scene_freed(): return
	if not await _scene_celebration(): return
	if not await _scene_peace(): return
	_finish()

## 1. Der Weltenfresser zerbricht
func _scene_collapse() -> bool:
	_set_background(BG_WASTE, Color(0.45, 0.22, 0.3), 1.12, 1.0, 9.0)
	var center := Vector2(_screen.x / 2.0, 250)
	var creature := _mon(CREATURE, 440.0, center)
	creature.modulate = Color(0.85, 0.4, 0.45, 0.0)
	create_tween().tween_property(creature, "modulate:a", 1.0, 0.8)
	_start_tremble(creature, 1.5)
	if not await _beat(0.9): return false
	_say("STORY_END_1", Vector2.LEFT)
	if not await _beat(0.6): return false
	# Lichtrisse brechen nacheinander heraus, das Zittern wird stärker
	var angles := [-0.4, 2.6, 1.2, -2.2, 0.5, 3.6, -1.3]
	for i in angles.size():
		_ray(center + Vector2(randf_range(-40, 40), randf_range(-30, 50)), angles[i] + randf_range(-0.2, 0.2))
		_tremble = 2.0 + i * 1.6
		_shake = maxf(_shake, 5.0 + i)
		create_tween().tween_property(creature, "modulate", Color(0.85, 0.4, 0.45).lerp(Color(1.5, 1.2, 1.3), (i + 1.0) / angles.size()), 0.3)
		if not await _beat(0.38): return false
	# zwei Blitze schlagen in ihn ein (Abstand >= 0,4 s wie im Intro, Epilepsie)
	_lightning(center + Vector2(-30, 0), 0.9, PURPLE)
	if not await _beat(0.55): return false
	_lightning(center + Vector2(40, -20), 1.0, Color(1.0, 0.7, 0.4))
	if not await _beat(0.55): return false
	await _clear_text()
	# er bläht sich auf und glüht weiß
	var swell := create_tween().set_parallel()
	swell.tween_property(creature, "scale", Vector2.ONE * 1.3, 1.1).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_IN)
	swell.tween_property(creature, "modulate", Color(3.0, 2.6, 2.6, 1.0), 1.1)
	_tremble = 16.0
	create_tween().tween_property(_rumble, "volume_db", -2.0, 1.0)
	if not await _beat(1.1): return false
	_tremble_node = null
	creature.visible = false
	_explode(center)
	if not await _beat(1.5): return false
	_say("STORY_END_2", Vector2.ZERO)
	if not await _beat(2.6): return false
	await _clear_text()
	return await _fade_cut()

## 2. Sonnenaufgang, die Dunkelheit weicht
func _scene_dawn() -> bool:
	_clear_actors()
	_clear_fx()
	create_tween().tween_property(_rumble, "volume_db", -40.0, 2.5)
	_set_background(BG_NORTH, Color(1.0, 0.78, 0.62), 1.2, 1.04, 9.0)
	_snow.emitting = true
	_snow.gravity = Vector2(10, 12)
	_snow.speed_scale = 0.6
	_set_motes(true)
	var sun := _make_glow(Color(1.0, 0.85, 0.5))
	sun.position = Vector2(_screen.x / 2.0, _screen.y * 0.8)
	sun.scale = Vector2.ONE * 3.0
	sun.modulate.a = 0.0
	_fx.add_child(sun)
	var t := create_tween().set_parallel().set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	t.tween_property(sun, "position:y", 260.0, 6.0)
	t.tween_property(sun, "scale", Vector2.ONE * 8.0, 6.0)
	t.tween_property(sun, "modulate:a", 0.75, 2.5)
	if not await _beat(1.0): return false
	_say("STORY_END_3", Vector2.RIGHT, 110.0)
	if not await _beat(3.6): return false
	await _clear_text()
	return await _fade_cut()

## 3. Die Monster werden befreit
func _scene_freed() -> bool:
	_clear_actors()
	_clear_fx()
	_snow.emitting = false
	_set_background(BG_WASTE, Color(1.0, 0.88, 0.78), 1.0, 1.08, 9.0)
	var freed := _random_mons([Enums.MON_RARITY.COMMON, Enums.MON_RARITY.UNCOMMON], 4)
	var spots := [Vector2(220, 520), Vector2(480, 545), Vector2(800, 545), Vector2(1060, 520)]
	var sprites: Array[TextureRect] = []
	# wie am Ende der Unterwerfung im Intro: dunkel und geduckt
	for i in freed.size():
		var mon := _mon(freed[i], 170.0, spots[i])
		mon.modulate = Color(0.32, 0.18, 0.42, 0.0)
		mon.scale = Vector2(1.05, 0.85)
		mon.position.y += 14.0
		var t := create_tween()
		t.tween_interval(0.15 * i)
		t.tween_property(mon, "modulate:a", 1.0, 0.4)
		sprites.append(mon)
	if not await _beat(0.8): return false
	_say("STORY_END_4", Vector2.LEFT, 150.0)
	if not await _beat(0.9): return false
	var order := range(sprites.size())
	order.shuffle()
	for i in order:
		var mon: TextureRect = sprites[i]
		var mon_center := mon.position + mon.size * Vector2(0.5, 0.55)
		var glow := _make_glow(GOLD)
		glow.position = mon_center
		glow.scale = Vector2.ONE * 0.6
		_fx.add_child(glow)
		var g := create_tween().set_parallel()
		g.tween_property(glow, "scale", Vector2.ONE * 3.2, 0.7).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		g.tween_property(glow, "modulate:a", 0.0, 0.7)
		g.chain().tween_callback(glow.queue_free)
		_burst(mon_center, 26, GOLD, 220.0, 1.1, Vector2(0, -60))
		var t := create_tween().set_parallel()
		t.tween_property(mon, "modulate", Color.WHITE, 0.35)
		t.tween_property(mon, "scale", Vector2.ONE, 0.35).set_trans(Tween.TRANS_BACK)
		var hop := create_tween()
		hop.tween_property(mon, "position:y", mon.position.y - 64.0, 0.25).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		hop.tween_property(mon, "position:y", mon.position.y - 14.0, 0.3).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)
		if not await _beat(0.6): return false
	# alle hüpfen vor Freude
	for i in sprites.size():
		_hop(sprites[i], 26.0, 0.55, 0.12 * i)
	if not await _beat(2.0): return false
	await _clear_text()
	return await _fade_cut()

## 4. Burg: der Bund der Macht feiert
func _scene_celebration() -> bool:
	_clear_actors()
	_clear_fx()
	_set_motes(false)
	_set_background(BG_CASTLE, Color(1.0, 0.9, 0.8), 1.0, 1.08, 10.0)
	_embers.emitting = true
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
	var members: Array[TextureRect] = []
	for i in team.size():
		var spot: Vector2 = spots[i]
		var from_left := spot.x < _screen.x / 2.0
		var mon := _mon(team[i], 200.0, spot + Vector2(-700 if from_left else 700, 0))
		mon.flip_h = not from_left
		var mt := create_tween()
		mt.tween_interval(0.35 + 0.2 * i)
		mt.tween_property(mon, "position:x", spot.x - mon.size.x / 2.0, 0.55).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
		members.append(mon)
	if not await _beat(1.4): return false
	for i in members.size():
		_hop(members[i], 30.0, 0.5, 0.1 * i)
	_hop(trainer, 16.0, 0.6, 0.25)
	_say("STORY_END_5", Vector2.LEFT)
	for i in 8:
		_firework(Vector2(randf_range(160, _screen.x - 160), randf_range(110, 280)), FIREWORK_COLORS[i % FIREWORK_COLORS.size()])
		if not await _beat(0.5): return false
	if not await _beat(0.8): return false
	await _clear_text()
	return await _fade_cut()

## 5. Frieden, und doch pulsiert da noch etwas
func _scene_peace() -> bool:
	_clear_actors()
	_clear_fx()
	_embers.emitting = false
	_bg.modulate.a = 0.0
	var title := _make_label(tr("STORY_END_TITLE"), TITLE_FONT, 120, GOLD)
	title.position = Vector2((_screen.x - TEXT_WIDTH) / 2.0, 200)
	title.pivot_offset = Vector2(TEXT_WIDTH / 2.0, 60)
	title.scale = Vector2.ONE * 1.6
	title.modulate.a = 0.0
	_text_layer.add_child(title)
	var t := create_tween().set_parallel()
	t.tween_property(title, "scale", Vector2.ONE, 0.7).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	t.tween_property(title, "modulate:a", 1.0, 0.4)
	var halo := _make_glow(GOLD)
	halo.position = Vector2(_screen.x / 2.0, 260)
	halo.scale = Vector2.ONE * 6.0
	halo.modulate.a = 0.0
	_fx.add_child(halo)
	create_tween().tween_property(halo, "modulate:a", 0.35, 1.2)
	_shake = 10.0
	if not await _beat(1.3): return false
	_say("STORY_END_6", Vector2.ZERO, 60.0)
	if not await _beat(3.2): return false
	await _clear_text()
	create_tween().tween_property(halo, "modulate:a", 0.0, 0.8)
	if not await _beat(0.6): return false
	# das mythische Ei schimmert im Dunkeln (Bild wie das Item, lebende Pixel)
	var egg := Items.icon(Items.make(WorldEater.EGG_ITEM))
	egg.size = Vector2.ONE * EGG_SIZE
	egg.pivot_offset = egg.size / 2.0
	egg.position = Vector2(_screen.x / 2.0, 250) - egg.size / 2.0
	egg.modulate.a = 0.0
	_actors.add_child(egg)
	create_tween().tween_property(egg, "modulate:a", 1.0, 1.4)
	_float(egg, 10.0, 2.4)
	_pulse(egg, 1.06, 1.6)
	var aura := _make_glow(PURPLE)
	aura.position = Vector2(_screen.x / 2.0, 250)
	aura.scale = Vector2.ONE * 3.0
	aura.modulate.a = 0.0
	_fx.add_child(aura)
	var a := create_tween().set_loops()
	a.tween_property(aura, "modulate:a", 0.55, 0.8).set_trans(Tween.TRANS_SINE)
	a.tween_property(aura, "modulate:a", 0.2, 0.8).set_trans(Tween.TRANS_SINE)
	_rumble.volume_db = -14.0
	if not await _beat(1.0): return false
	_say("STORY_END_7", Vector2.ZERO, 30.0)
	if not await _beat(3.4): return false
	return true

## Blendet aus und meldet finished (auch beim Überspringen), die Ebene verschwindet mit
func _finish() -> void:
	if _done:
		return
	_done = true
	_skip.disabled = true
	Music.end_intro()
	var t := create_tween().set_parallel()
	t.tween_property(_rumble, "volume_db", -60.0, 0.6)
	t.tween_property(self, "modulate:a", 0.0, 0.6)
	await t.finished
	finished.emit()
	get_parent().queue_free()

#endregion

#region Bausteine

func _start_tremble(node: Control, amount: float) -> void:
	_tremble_node = node
	_tremble_base = node.position
	_tremble = amount

func _process(delta: float) -> void:
	super(delta)
	if _tremble_node != null and is_instance_valid(_tremble_node):
		_tremble_node.position = _tremble_base + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _tremble

func _clear_fx() -> void:
	for child in _fx.get_children():
		child.queue_free()
	_rays.clear()

## Goldene Lichtpunkte steigen langsam auf (Sonnenaufgang), sonst wieder Glut
func _set_motes(on: bool) -> void:
	var ramp := Gradient.new()
	if on:
		ramp.set_color(0, Color(1.0, 0.95, 0.7, 0.9))
		ramp.set_color(1, Color(1.0, 0.8, 0.4, 0.0))
		_embers.speed_scale = 0.5
	else:
		ramp.set_color(0, Color(1.0, 0.8, 0.35, 1.0))
		ramp.set_color(1, Color(1.0, 0.3, 0.05, 0.0))
		_embers.speed_scale = 1.0
	_embers.color_ramp = ramp
	_embers.emitting = on

## Lichtriss aus dem Weltenfresser: schießt in Richtung angle heraus und flackert nicht (Epilepsie)
func _ray(from: Vector2, angle: float) -> void:
	var ray := Node2D.new()
	ray.position = from
	ray.rotation = angle
	ray.scale = Vector2(0.0, 1.0)
	_fx.add_child(ray)
	var points := PackedVector2Array([Vector2.ZERO, Vector2(260, randf_range(-12, 12)), Vector2(900, randf_range(-40, 40))])
	_add_bolt_line(ray, points, 30.0, Color(1.0, 0.75, 0.45, 0.35))
	_add_bolt_line(ray, points, 12.0, Color(1.0, 0.85, 0.6, 0.7))
	_add_bolt_line(ray, points, 4.0, Color.WHITE)
	create_tween().tween_property(ray, "scale:x", 1.0, 0.3).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	_rays.append(ray)
	_play_thunder(0.35)

## Explosion: ein großer Lichtblitz, zwei Schockwellen, Splitter in Lila, Gold und Schwarz
func _explode(center: Vector2) -> void:
	for ray in _rays:
		if is_instance_valid(ray):
			ray.queue_free()
	_rays.clear()
	_flash_screen(Color.WHITE, 1.0, 1.8)
	_shake = 36.0
	_play_thunder(1.0)
	var core := _make_glow(Color(1.0, 0.75, 0.95))
	core.position = center
	core.scale = Vector2.ONE * 2.0
	_fx.add_child(core)
	var c := create_tween().set_parallel()
	c.tween_property(core, "scale", Vector2.ONE * 16.0, 1.4).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	c.tween_property(core, "modulate:a", 0.0, 1.4)
	for i in 2:
		var ring := Ring.new()
		ring.position = center
		ring.color = GOLD if i == 0 else PURPLE
		ring.width = 18.0 - i * 6.0
		var add := CanvasItemMaterial.new()
		add.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
		ring.material = add
		_fx.add_child(ring)
		var r := create_tween().set_parallel()
		r.tween_interval(0.18 * i)
		r.tween_property(ring, "radius", 1000.0, 1.3).from(30.0).set_delay(0.18 * i).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		r.tween_property(ring, "modulate:a", 0.0, 1.3).set_delay(0.18 * i)
		r.chain().tween_callback(ring.queue_free)
	_burst(center, 110, PURPLE, 560.0, 1.9)
	_burst(center, 80, GOLD, 680.0, 1.5)
	_burst(center, 50, Color(0.12, 0.04, 0.16), 360.0, 2.4, Vector2(0, -30))
	# der Himmel klart auf
	create_tween().tween_property(_bg, "modulate", Color(0.75, 0.6, 0.65, 1.0), 2.0)
	create_tween().tween_property(_rumble, "volume_db", -18.0, 2.0)

## Partikel-Explosion an pos, die nach lifetime Sekunden verschwindet
func _burst(pos: Vector2, amount: int, color: Color, speed: float, lifetime: float, gravity := Vector2(0, 160)) -> void:
	var p := CPUParticles2D.new()
	p.position = pos
	p.one_shot = true
	p.explosiveness = 1.0
	p.amount = amount
	p.lifetime = lifetime
	p.direction = Vector2.UP
	p.spread = 180.0
	p.initial_velocity_min = speed * 0.3
	p.initial_velocity_max = speed
	p.damping_min = speed * 0.35
	p.damping_max = speed * 0.7
	p.gravity = gravity
	p.scale_amount_min = 3.0
	p.scale_amount_max = 7.0
	var ramp := Gradient.new()
	ramp.set_color(0, Color(color.lerp(Color.WHITE, 0.3), 1.0))
	ramp.set_color(1, Color(color, 0.0))
	p.color_ramp = ramp
	_fx.add_child(p)
	p.emitting = true
	var timer := Timer.new()
	timer.one_shot = true
	timer.wait_time = lifetime + 0.3
	timer.autostart = true
	timer.timeout.connect(p.queue_free)
	p.add_child(timer)

## Rakete steigt auf und zerplatzt bei pos
func _firework(pos: Vector2, color: Color) -> void:
	var rocket := _make_glow(color)
	rocket.scale = Vector2.ONE * 0.22
	rocket.position = Vector2(pos.x + randf_range(-80, 80), _screen.y + 10)
	_fx.add_child(rocket)
	var t := create_tween()
	t.tween_property(rocket, "position", pos, 0.6).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_callback(func():
		rocket.queue_free()
		_burst(pos, 70, color, 320.0, 1.6, Vector2(0, 80))
		var bloom := _make_glow(color)
		bloom.position = pos
		bloom.scale = Vector2.ONE * 1.2
		_fx.add_child(bloom)
		var b := create_tween().set_parallel()
		b.tween_property(bloom, "scale", Vector2.ONE * 3.0, 0.5)
		b.tween_property(bloom, "modulate:a", 0.0, 0.5)
		b.chain().tween_callback(bloom.queue_free)
		_pop.pitch_scale = randf_range(1.5, 2.1)
		_pop.play())

## Hüpft endlos auf und ab
func _hop(node: Control, height: float, period: float, delay: float) -> void:
	var base := node.position.y
	var t := node.create_tween().set_loops()
	t.tween_interval(delay)
	t.tween_property(node, "position:y", base - height, period * 0.45).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	t.tween_property(node, "position:y", base, period * 0.55).set_trans(Tween.TRANS_BOUNCE).set_ease(Tween.EASE_OUT)

## Schockwelle: Ring mit wachsendem Radius
class Ring extends Node2D:
	var color := Color.WHITE
	var width := 12.0
	var radius := 30.0:
		set(value):
			radius = value
			queue_redraw()

	func _draw() -> void:
		draw_arc(Vector2.ZERO, radius, 0.0, TAU, 96, color, width, true)

#endregion
