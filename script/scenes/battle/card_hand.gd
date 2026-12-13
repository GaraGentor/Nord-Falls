extends ScrollContainer

## Horizontale Kartenhand: per Mausrad, Wischen oder Ziehen scrollbar (auch zwischen den Karten),
## nach dem Loslassen gleitet sie mit Schwung aus. Gescrollt werden kann immer, auch im Zug der Gegner
## (die Hand liegt über dem Eingabe-Blocker), ausspielen nur, wenn can_play es erlaubt.

const CARD_SCENE = preload("res://script/scenes/battle/battle_card.tscn")
const WHEEL_STEP := 60.0
const SCROLL_SMOOTH := 14.0
## ab so vielen Pixeln wird ein Druck zwischen den Karten zum Wischen
const SWIPE_THRESHOLD := 8.0
## Schwung nach dem Loslassen: Abbremsen pro Sekunde, darunter steht die Hand
const FRICTION := 5.0
const MIN_FLING_SPEED := 40.0
const MAX_FLING_SPEED := 4000.0

## Prototyp kompakte Hand (DebugSettings.compact_hand_enabled, Knopf im Kampf): Karten ohne Beschreibung, alle
## passen in die Breite (überlappen, wenn nötig), kein Scrollen. Mouse-over bzw. Antippen hebt eine Karte an und
## zeigt sie darüber in voller Größe mit ganzer Beschreibung (_detail). Wischen über die Hand wechselt die Karte.
const COMPACT_GAP := 12.0
## höchstens so viel einer Karte darf unter der nächsten liegen
const COMPACT_MAX_OVERLAP := 0.6
const FOCUS_SCALE := 1.1
const FOCUS_TIME := 0.08
const DETAIL_SIZE := Vector2(250, 330)
## Abstand der großen Karte über der Hand
const DETAIL_GAP := 6.0

## Rand-Effekte der Karten (Flammen, Effekt um die Kosten-Raute, beim Ziehen bis DRAG_INTENSITY groß) ragen über die
## Karten hinaus. Ein ScrollContainer schneidet aber alles an seinem Rand ab. Daher ist die Hand oben und unten um so
## viel größer als ihr Platz in der Szene (nur zum Zeichnen): Eingaben nimmt sie nur im alten Bereich an (_has_point),
## darüber gehen Klicks und Drops durch, z. B. auf die Monster.
const OVERDRAW_TOP := 64.0
const OVERDRAW_BOTTOM := 24.0

@export var card_container: HBoxContainer

var compact := false
var _focused: Control
var _detail: Control

## Dürfen Karten gerade ausgespielt (gezogen) werden? Setzt der Kampf (nicht im Zug der Gegner).
var can_play: Callable = func() -> bool: return true

var _target_scroll := 0.0
var _mon: Monster
## Wischgeschwindigkeit in Pixel pro Sekunde, geglättet
var _velocity := 0.0
var _last_swipe_usec := 0
var _flinging := false
## Druck auf eine freie Stelle der Hand (zwischen den Karten)
var _gap_pressed := false
var _gap_swiping := false
var _gap_press_x := 0.0

func _ready() -> void:
	_extend_draw_area()
	Events.call_skill_card.connect(func(_skill): refresh_playable.call_deferred())
	# Element-Leihgabe: Karten zeigen das geliehene Element bzw. beim Ziehen einer Kugel die Vorschau
	Events.element_loans_changed.connect(refresh_playable)
	resized.connect(_relayout)
	set_compact(DebugSettings.compact_hand_enabled())

## Siehe OVERDRAW_TOP: Hand vergrößern, die Karten bleiben durch den größeren Rand an ihrer alten Stelle
func _extend_draw_area() -> void:
	offset_top -= OVERDRAW_TOP
	offset_bottom += OVERDRAW_BOTTOM
	var margin := card_container.get_parent() as MarginContainer
	margin.add_theme_constant_override("margin_top", margin.get_theme_constant("margin_top") + int(OVERDRAW_TOP))
	margin.add_theme_constant_override("margin_bottom", margin.get_theme_constant("margin_bottom") + int(OVERDRAW_BOTTOM))
	# Rand und Kartenreihe nehmen keine Eingaben: sonst schluckten sie Drops im erweiterten Bereich. Freie Stellen
	# zwischen den Karten landen so direkt bei der Hand (_gui_input, Wischen)
	margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
	card_container.mouse_filter = Control.MOUSE_FILTER_IGNORE

## Nur der eigentliche Platz der Hand zählt für Maus und Touch (clip_contents: auch für die Karten darin)
func _has_point(point: Vector2) -> bool:
	return Rect2(0.0, OVERDRAW_TOP, size.x, size.y - OVERDRAW_TOP - OVERDRAW_BOTTOM).has_point(point)

func show_mon(mon: Monster) -> void:
	_mon = mon
	focus_card(null)
	for c in card_container.get_children():
		c.queue_free()
	for skill in mon._skills:
		var card = CARD_SCENE.instantiate()
		card.mon = mon
		card.skill = skill
		card.hand = self
		card.compact = compact
		card_container.add_child(card)
	stop_fling()
	_target_scroll = 0.0
	scroll_horizontal = 0
	refresh_playable()
	_relayout.call_deferred()

## Kompakte Hand an/aus (Knopf im Kampf)
func set_compact(on: bool) -> void:
	compact = on
	focus_card(null)
	# Scroll-Modus bleibt (abgeschaltet würde die Hand so breit wie die Karten), gescrollt wird nur nicht mehr
	stop_fling()
	_target_scroll = 0.0
	scroll_horizontal = 0
	for card in card_container.get_children():
		card.compact = on
	_relayout.call_deferred()

## Kompakt: Abstand so, dass alle Karten in die Breite passen (negativ = überlappen), sonst wie in der Szene
func _relayout() -> void:
	if not compact:
		card_container.remove_theme_constant_override("separation")
		return
	var cards := card_container.get_children().filter(func(c): return not c.is_queued_for_deletion())
	if cards.size() < 2:
		card_container.add_theme_constant_override("separation", int(COMPACT_GAP))
		return
	var margin := card_container.get_parent() as MarginContainer
	var available := size.x - margin.get_theme_constant("margin_left") - margin.get_theme_constant("margin_right")
	var total := 0.0
	var widest := 0.0
	for card in cards:
		var width: float = card.get_combined_minimum_size().x
		total += width
		widest = maxf(widest, width)
	var gap := clampf((available - total) / (cards.size() - 1), -widest * COMPACT_MAX_OVERLAP, COMPACT_GAP)
	card_container.add_theme_constant_override("separation", floori(gap))

## Karte anheben und groß darüber zeigen (null = keine). Nur in der kompakten Hand.
func focus_card(card: Control) -> void:
	if not compact:
		card = null
	if card == _focused:
		return
	if is_instance_valid(_focused):
		_set_lifted(_focused, false)
	_focused = card
	if card == null:
		if is_instance_valid(_detail):
			_detail.queue_free()
		_detail = null
		return
	_set_lifted(card, true)
	_show_detail(card)

## Karte an dieser Stelle (oberste zuerst, sie liegen von links nach rechts übereinander) anheben
func focus_at(global_point: Vector2) -> void:
	var cards := card_container.get_children()
	for i in range(cards.size() - 1, -1, -1):
		var card: Control = cards[i]
		if not card.is_queued_for_deletion() and card.get_global_rect().has_point(global_point):
			focus_card(card)
			return

## Die Maus hat card verlassen: nur loslassen, wenn sie nicht schon auf der nächsten Karte ist
func unfocus_card(card: Control) -> void:
	if card == _focused:
		focus_card(null)

func _set_lifted(card: Control, lifted: bool) -> void:
	card.pivot_offset = Vector2(card.size.x / 2.0, card.size.y)
	card.z_index = 1 if lifted else 0
	var tween := card.create_tween()
	tween.tween_property(card, "scale", Vector2.ONE * (FOCUS_SCALE if lifted else 1.0), FOCUS_TIME)

## Ganze Karte (alte Darstellung mit Beschreibung) über der Hand, zentriert über card, im Bild gehalten
func _show_detail(card: Control) -> void:
	if is_instance_valid(_detail):
		_detail.queue_free()
	var detail = CARD_SCENE.instantiate()
	detail.mon = _mon
	detail.skill = card.skill
	detail.hand = null
	detail.custom_minimum_size = DETAIL_SIZE
	detail.size_flags_vertical = Control.SIZE_SHRINK_END
	detail.z_index = 10
	_detail = detail
	# neben der Hand (die Hand schneidet ihren Inhalt ab)
	get_parent().add_child(detail)
	_ignore_mouse(detail)
	detail.show_state(_mon)
	detail.playable = card.playable
	detail.size = DETAIL_SIZE
	var screen := get_viewport_rect().size
	var x := clampf(card.global_position.x + card.size.x / 2.0 - DETAIL_SIZE.x / 2.0, 8.0, screen.x - DETAIL_SIZE.x - 8.0)
	detail.global_position = Vector2(x, global_position.y + OVERDRAW_TOP - DETAIL_SIZE.y - DETAIL_GAP)

func _ignore_mouse(node: Node) -> void:
	if node is Control:
		node.mouse_filter = Control.MOUSE_FILTER_IGNORE
	for child in node.get_children():
		_ignore_mouse(child)

## Karten ausgrauen, deren Kosten das Monster gerade nicht zahlen kann, deren Element ihm fehlt,
## deren Abklingzeit noch läuft oder die passiv sind
func refresh_playable() -> void:
	if _mon == null:
		return
	for card in card_container.get_children():
		if not card.is_queued_for_deletion():
			card.show_state(_mon)
			card.playable = _mon._computed_moves >= Skills.skill_cost(_mon, card.skill) and Skills.is_playable(_mon, card.skill)
			card.loan_dim = ElementLoan.preview_dims(_mon, card.skill)
	# große Karte mitziehen (Leihgabe, Abklingzeit, Kosten)
	if is_instance_valid(_detail) and is_instance_valid(_focused):
		_show_detail(_focused)

## Wischen um amount Pixel (von einer Karte oder einer freien Stelle der Hand)
func swipe_by(amount: float) -> void:
	# kompakt passt alles: Wischen wechselt nur die angehobene Karte (battle_card / _gui_input)
	if compact:
		return
	_flinging = false
	var now := Time.get_ticks_usec()
	var seconds := maxf((now - _last_swipe_usec) / 1_000_000.0, 0.001)
	_last_swipe_usec = now
	_velocity = lerpf(_velocity, amount / seconds, 0.4)
	_target_scroll = clampf(_target_scroll + amount, 0.0, _max_scroll())
	scroll_horizontal = int(_target_scroll)

## Finger losgelassen: mit dem Schwung des Wischens weitergleiten
func end_swipe() -> void:
	# lag die letzte Bewegung schon eine Weile zurück, hat der Finger angehalten: kein Schwung
	if Time.get_ticks_usec() - _last_swipe_usec > 100_000:
		_velocity = 0.0
	_velocity = clampf(_velocity, -MAX_FLING_SPEED, MAX_FLING_SPEED)
	_flinging = absf(_velocity) > MIN_FLING_SPEED

func stop_fling() -> void:
	_flinging = false
	_velocity = 0.0

func _max_scroll() -> float:
	return maxf(0.0, card_container.get_parent().size.x - size.x)

func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index != MOUSE_BUTTON_LEFT and compact:
		accept_event()
	elif event is InputEventMouseButton and event.pressed and event.button_index != MOUSE_BUTTON_LEFT:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP, MOUSE_BUTTON_WHEEL_LEFT:
				stop_fling()
				_target_scroll = clampf(_target_scroll - WHEEL_STEP, 0.0, _max_scroll())
				accept_event()
			MOUSE_BUTTON_WHEEL_DOWN, MOUSE_BUTTON_WHEEL_RIGHT:
				stop_fling()
				_target_scroll = clampf(_target_scroll + WHEEL_STEP, 0.0, _max_scroll())
				accept_event()
	elif event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
		# freie Stelle zwischen den Karten: Ziehen scrollt die Hand
		if event.pressed:
			stop_fling()
			_gap_pressed = true
			_gap_swiping = false
			_gap_press_x = event.global_position.x
		else:
			if _gap_swiping:
				end_swipe()
			_gap_pressed = false
			_gap_swiping = false
		accept_event()
	elif event is InputEventMouseMotion and _gap_pressed and compact:
		focus_at(event.global_position)
		accept_event()
	elif event is InputEventMouseMotion and _gap_pressed:
		if not _gap_swiping and absf(event.global_position.x - _gap_press_x) > SWIPE_THRESHOLD:
			_gap_swiping = true
			_last_swipe_usec = Time.get_ticks_usec()
		if _gap_swiping:
			swipe_by(-event.relative.x)
		accept_event()
	elif event is InputEventPanGesture:
		# kompakt: swipe_by macht nichts
		swipe_by(event.delta.x * 10.0)
		accept_event()
	elif event is InputEventScreenDrag or event is InputEventScreenTouch:
		# Touch wird als Maus emuliert, sonst würde der eingebaute Touch-Scroll doppelt scrollen
		accept_event()

func _process(scaled_delta: float) -> void:
	# die Kampfgeschwindigkeit (Engine.time_scale) soll das Scrollen nicht beschleunigen
	var delta := scaled_delta / maxf(Engine.time_scale, 0.001)
	if _flinging:
		_target_scroll = clampf(_target_scroll + _velocity * delta, 0.0, _max_scroll())
		_velocity *= maxf(1.0 - FRICTION * delta, 0.0)
		if absf(_velocity) < MIN_FLING_SPEED or _target_scroll <= 0.0 or _target_scroll >= _max_scroll():
			stop_fling()
	var current := float(scroll_horizontal)
	if absf(current - _target_scroll) > 0.5:
		var step := maxf(absf(_target_scroll - current) * delta * SCROLL_SMOOTH, 2.0)
		scroll_horizontal = roundi(move_toward(current, _target_scroll, step))
