class_name MonsterInfoDialog
extends Control

## Details eines eigenen Monsters über der ganzen Kartenfläche (der Header der Karte bleibt sichtbar):
## oben links Name und Bild (unten links am Bild die Züge als Rune), daneben die Werte wie im Kampf (mit Trophäen)
## und darunter Element- und Seltenheits-Chip, rechts das Wachstum pro Stufe als Netzdiagramm und der Zurück-Knopf.
## Darunter alle Attacken als große Karten wie im Kampf in einer waagerechten Scrollview, per Drag & Drop sortierbar.
## Unter dem Zurück-Knopf das Questbuch: tauscht die Attacken gegen die noch gesperrten Ei-Attacken der Art aus
## (unter Ketten mit dem Hinweis, wie man sie freischaltet). Klick auf eine gesperrte Karte nimmt die Ketten weg,
## bis man woanders hinklickt (wie in der Sammlung).

const BATTLE_CARD := preload("res://script/scenes/battle/battle_card.tscn")
const ELEMENT_CHIP := preload("res://script/ui/element_chip/element_chip.tscn")
const PORTRAIT_SIZE := Vector2(160, 160)
const NAME_FONT_SIZE := 40
const CHIP_HEIGHT := 32.0
## Werte wie im Kampf: Schriftgröße und Breite der Platte im BattleInfoPanel (580 breit, je 12 Rand)
const STATS_FONT_SIZE := 24
const STATS_WIDTH := 556.0
const RADAR_MIN_SIZE := Vector2(190, 150)
## Mindestgröße der Karten; nach unten nehmen sie den restlichen Platz unter den Infos ein (_fit_cards)
const SKILL_CARD_SIZE := Vector2(210, 184)
## Ränder der Platte und Abstand zwischen Infos und Karten
const FRAME_MARGIN := Vector2i(24, 20)
const BOX_SEPARATION := 16
const BACK_ICON := preload("res://assets/ui/icons/icon_back.svg")
const QUEST_LOG_ICON := preload("res://assets/ui/icons/quest_log.svg")
const SIDE_BUTTON_SEPARATION := 8
## Sortieren per Drag & Drop: Platz der gezogenen Karte blass, Vorschau leicht größer und schräg
const DRAGGED_ALPHA := 0.3
const DRAG_PREVIEW_SCALE := 1.05
const DRAG_PREVIEW_TILT := -3.0
## so nah am linken / rechten Rand der Scrollview scrollt sie beim Ziehen mit (Pixel pro Sekunde)
const EDGE_SCROLL_ZONE := 80.0
const EDGE_SCROLL_SPEED := 700.0

var _mon: Monster
var _scroll: ScrollContainer
var _row: HBoxContainer
var _top: HBoxContainer
## aktuelle Kartengröße, wächst in der Höhe mit dem freien Platz
var _card_size := SKILL_CARD_SIZE
## Questbuch offen: in der Reihe stehen die gesperrten Ei-Attacken statt der eigenen Attacken
var _showing_locked := false
var _quest_button: Button
## Gerade aufgedeckte gesperrte Karte (null = keine)
var _revealed: EggSkillCard

func _init(mon: Monster) -> void:
	_mon = mon
	theme = RewardDialog.FONT_THEME
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	# Klicks gehen nicht auf die Karte darunter durch
	mouse_filter = MOUSE_FILTER_STOP
	# über offenen Belohnungen (Couvert): deren Monsterbilder auf den Skill-Karten liegen auf z_index 1
	# (RewardDialog, vor den Rand-Effekten der Karte) und schienen sonst durch die Details
	z_index = 2

func _ready() -> void:
	offset_top = RewardDialog.MAP_HEADER_HEIGHT
	var panel := PanelContainer.new()
	RewardDialog.fit_to_map_area(panel)
	add_child(panel)
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", BOX_SEPARATION)
	IronPlate.frame(panel, box, FRAME_MARGIN.x, FRAME_MARGIN.y)
	var top := HBoxContainer.new()
	_top = top
	top.add_theme_constant_override("separation", 24)
	box.add_child(top)
	top.add_child(_portrait_side())
	top.add_child(_facts())
	top.add_child(_radar())
	top.add_child(_side_buttons())
	box.add_child(_skill_cards())
	resized.connect(_fit_cards)
	_fit_cards.call_deferred()

## Karten so hoch wie der Platz unter den Infos erlaubt (samt Rand-Effekten), mindestens SKILL_CARD_SIZE.
## Gerechnet mit der eigenen Höhe (fest über die Anker), nicht mit der der Scrollview: die wächst mit den Karten.
func _fit_cards() -> void:
	var pad := SkillCardPaper.FLAME_PAD
	var free := size.y - RewardDialog.MAP_DIALOG_MARGIN - 2 * FRAME_MARGIN.y - BOX_SEPARATION \
			- _top.get_combined_minimum_size().y - pad.y - pad.w - _scroll.get_h_scroll_bar().get_combined_minimum_size().y
	var card_size := Vector2(SKILL_CARD_SIZE.x, maxf(floorf(free), SKILL_CARD_SIZE.y))
	if card_size == _card_size:
		return
	_card_size = card_size
	for slot in _row.get_children():
		if slot is SkillSlot:
			slot.resize(card_size)
		elif slot is EggSkillCard:
			slot.custom_minimum_size = card_size
		elif slot is Label:
			slot.custom_minimum_size.y = card_size.y

## Rechts oben: Zurück (zeigt nach rechts, der Dialog schließt zur Karte hin), darunter das Questbuch
func _side_buttons() -> Control:
	var box := VBoxContainer.new()
	box.size_flags_vertical = SIZE_SHRINK_BEGIN
	box.add_theme_constant_override("separation", SIDE_BUTTON_SEPARATION)
	var mirrored := BACK_ICON.get_image()
	mirrored.flip_x()
	var back := RewardDialog.icon_button(ImageTexture.create_from_image(mirrored))
	back.tooltip_text = tr("MONSTER_INFO_BACK")
	back.pressed.connect(queue_free)
	box.add_child(back)
	_quest_button = RewardDialog.icon_button(QUEST_LOG_ICON)
	# eigenes Material: der goldene Umriss (Questbuch offen) soll nur diesen Knopf treffen
	_quest_button.material = _quest_button.material.duplicate()
	_quest_button.tooltip_text = tr("MONSTER_INFO_LOCKED_SKILLS")
	_quest_button.pressed.connect(_toggle_locked)
	box.add_child(_quest_button)
	return box

## Questbuch: zwischen den eigenen Attacken und den gesperrten Ei-Attacken der Art wechseln
func _toggle_locked() -> void:
	_showing_locked = not _showing_locked
	_revealed = null
	RewardDialog.set_outline(_quest_button.material, _showing_locked)
	_quest_button.tooltip_text = tr("MONSTER_INFO_OWN_SKILLS" if _showing_locked else "MONSTER_INFO_LOCKED_SKILLS")
	for child in _row.get_children():
		_row.remove_child(child)
		child.queue_free()
	if _showing_locked:
		_fill_locked()
	else:
		for skill in _mon._skills:
			_row.add_child(SkillSlot.new(self, skill))
	_scroll.scroll_horizontal = 0

## Gesperrte Ei-Attacken der Art unter Ketten mit dem Freischalt-Hinweis (wie in der Sammlung)
func _fill_locked() -> void:
	var egg_skills := Skills.get_all_egg_skills(_mon._name)
	for skill_name in egg_skills.locked:
		var skill := Skills.get_skill(skill_name)
		if skill.is_empty():
			continue
		var hint: Array = egg_skills.hints[skill_name]
		var card := EggSkillCard.create(skill, _mon, hint[0], hint[1])
		card.custom_minimum_size = _card_size
		card.size_flags_horizontal = SIZE_SHRINK_BEGIN
		card.size_flags_vertical = SIZE_SHRINK_BEGIN
		card.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		_row.add_child(card)
		# on_click stellt die Karte auf PASS: Mausrad und Wischen gehen weiter an die Scrollview
		CollectionDialog.on_click(card, _reveal.bind(card))
	if _row.get_child_count() == 0:
		var label := Label.new()
		label.text = tr("MONSTER_INFO_NO_LOCKED")
		label.add_theme_font_size_override("font_size", STATS_FONT_SIZE)
		label.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
		label.custom_minimum_size.y = _card_size.y
		label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_row.add_child(label)

## Deckt die gesperrte Karte auf, eine vorher aufgedeckte geht wieder unter die Ketten
func _reveal(card: EggSkillCard) -> void:
	if _revealed == card:
		return
	if _revealed != null:
		_revealed.set_revealed(false)
	_revealed = card
	card.set_revealed(true)

## Klick neben die aufgedeckte Karte: Ketten und Hinweis kommen zurück
func _input(event: InputEvent) -> void:
	if _revealed == null or not (event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT):
		return
	if not is_instance_valid(_revealed) or not _revealed.get_global_rect().has_point(event.global_position):
		if is_instance_valid(_revealed):
			_revealed.set_revealed(false)
		_revealed = null

## Name über dem Bild, unten links am Bild die Züge
func _portrait_side() -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	var name_label := Label.new()
	name_label.text = Helper.mon_battle_name(_mon)
	name_label.add_theme_font_size_override("font_size", NAME_FONT_SIZE)
	name_label.add_theme_color_override("font_color", SkillCardPaper.readable_color(Helper.color_by_mon(_mon)))
	box.add_child(name_label)
	var portrait := RewardDialog.mon_icon(_mon)
	portrait.custom_minimum_size = PORTRAIT_SIZE
	box.add_child(MovesBadge.attach_to_portrait(portrait, _mon))
	return box

## Element und Seltenheit, darunter die Werte wie im Kampf; Trophäen stehen direkt unter ihrem Wert,
## ihr Anteil grün hinter der Zahl (wie im Trophäen-Feld)
func _facts() -> Control:
	var box := VBoxContainer.new()
	box.alignment = BoxContainer.ALIGNMENT_CENTER
	box.add_theme_constant_override("separation", 12)
	var chips := HBoxContainer.new()
	chips.add_theme_constant_override("separation", 12)
	chips.custom_minimum_size.y = CHIP_HEIGHT
	box.add_child(chips)
	var element_chip: Control = ELEMENT_CHIP.instantiate()
	element_chip.size_flags_horizontal = SIZE_SHRINK_BEGIN
	element_chip.size_flags_vertical = SIZE_FILL
	chips.add_child(element_chip)
	element_chip.set_element(_mon._type)
	var rarity := Monmap.rarity_of(_mon._name)
	var rarity_chip: Control = ELEMENT_CHIP.instantiate()
	rarity_chip.size_flags_horizontal = SIZE_SHRINK_BEGIN
	rarity_chip.size_flags_vertical = SIZE_FILL
	chips.add_child(rarity_chip)
	rarity_chip._init_with_element({"label": Monmap.RARITY_LABELS[rarity], "color": Monmap.RARITY_COLORS[rarity]})
	var stats_panel := PanelContainer.new()
	stats_panel.custom_minimum_size.x = STATS_WIDTH
	IronPlate.frame(stats_panel, StatsGrid.stacked_for(_mon, STATS_FONT_SIZE, true), 10, 8)
	box.add_child(stats_panel)
	# Werte oben, Element und Seltenheit darunter
	box.move_child(stats_panel, 0)
	return box

## Wachstum pro Stufe als Netzdiagramm (wie im Judgement) in der Farbe des Monsters
func _radar() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = SIZE_EXPAND_FILL
	panel.mouse_filter = MOUSE_FILTER_PASS
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 4)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	IronPlate.frame(panel, box, 10, 8)
	var heading := Label.new()
	heading.text = tr("JUDGEMENT_GROWTH")
	heading.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	heading.add_theme_font_size_override("font_size", 24)
	heading.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	box.add_child(heading)
	var radar := GrowthRadar.new()
	radar.custom_minimum_size = RADAR_MIN_SIZE
	radar.size_flags_vertical = SIZE_EXPAND_FILL
	box.add_child(radar)
	radar.show_mons([{"mon": _mon, "color": Helper.color_by_mon(_mon)}])
	return panel

## Alle Attacken als Kampfkarten nebeneinander, per Drag & Drop sortierbar (SkillSlot).
## Die neue Reihenfolge landet in _mon._skills: so stehen die Karten auch auf der Hand im Kampf und im Spielstand.
func _skill_cards() -> Control:
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = SIZE_EXPAND_FILL
	scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_scroll = scroll
	# Platz für die Rand-Effekte der Karten, sonst schneidet die Scrollview sie ab
	var margin := SkillCardPaper.flame_margin()
	scroll.add_child(margin)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", SkillCardPaper.FLAME_GAP_X)
	margin.add_child(row)
	_row = row
	# losgelassen in einer Lücke zwischen zwei Karten zählt auch als Ablegen
	row.set_drag_forwarding(Callable(),
		func(_at: Vector2, data: Variant) -> bool: return data is SkillSlot,
		func(_at: Vector2, _data: Variant) -> void: pass)
	for skill in _mon._skills:
		row.add_child(SkillSlot.new(self, skill))
	return scroll

## Am Rand der Scrollview beim Ziehen mitscrollen, damit auch weit entfernte Plätze erreichbar sind
func _process(delta: float) -> void:
	if _scroll == null or not get_viewport().gui_is_dragging() or not get_viewport().gui_get_drag_data() is SkillSlot:
		return
	var rect := _scroll.get_global_rect()
	var x := get_global_mouse_position().x
	var speed := 0.0
	if x < rect.position.x + EDGE_SCROLL_ZONE:
		speed = -EDGE_SCROLL_SPEED
	elif x > rect.end.x - EDGE_SCROLL_ZONE:
		speed = EDGE_SCROLL_SPEED
	if speed != 0.0:
		_scroll.scroll_horizontal += roundi(speed * delta)

## Reihenfolge der Plätze in die Attacken des Monsters übernehmen
func _apply_order() -> void:
	var ordered: Array = []
	for slot in _row.get_children():
		if slot is SkillSlot:
			ordered.append(slot.skill)
	# dasselbe Array behalten, andere halten evtl. eine Referenz darauf
	_mon._skills.clear()
	_mon._skills.append_array(ordered)

func _card_for(skill: Dictionary) -> Control:
	var card := BATTLE_CARD.instantiate()
	card.mon = _mon
	card.skill = skill
	card.custom_minimum_size = _card_size
	card.size = _card_size
	card.mouse_filter = MOUSE_FILTER_IGNORE
	return card

## Platz einer Karte in der Reihe: ziehen hebt die Karte an, über einem anderen Platz rückt sie sofort dorthin.
## Außerhalb der Reihe losgelassen springt sie zurück an ihren alten Platz.
class SkillSlot extends Control:
	var skill: Dictionary
	var _dialog: MonsterInfoDialog
	var _start_index := -1

	func _init(dialog: MonsterInfoDialog, skill_: Dictionary) -> void:
		_dialog = dialog
		skill = skill_
		custom_minimum_size = dialog._card_size
		size_flags_vertical = SIZE_SHRINK_BEGIN
		# PASS: Mausrad und Wischen gehen weiter an die Scrollview
		mouse_filter = MOUSE_FILTER_PASS
		mouse_default_cursor_shape = CURSOR_DRAG
		var card := dialog._card_for(skill)
		add_child(card)

	func resize(card_size: Vector2) -> void:
		custom_minimum_size = card_size
		var card: Control = get_child(0)
		card.custom_minimum_size = card_size
		card.size = card_size

	func _get_drag_data(_at: Vector2) -> Variant:
		_start_index = get_index()
		modulate.a = DRAGGED_ALPHA
		# Vorschau unter dem Finger zentriert, leicht vergrößert
		var holder := Control.new()
		var card := _dialog._card_for(skill)
		card.position = -_dialog._card_size / 2.0
		card.pivot_offset = _dialog._card_size / 2.0
		card.scale = Vector2.ONE * DRAG_PREVIEW_SCALE
		card.rotation_degrees = DRAG_PREVIEW_TILT
		holder.add_child(card)
		set_drag_preview(holder)
		return self

	## Über einem anderen Platz: gezogene Karte rückt an dessen Stelle, die übrigen weichen aus
	func _can_drop_data(_at: Vector2, data: Variant) -> bool:
		if not data is SkillSlot:
			return false
		if data != self:
			get_parent().move_child(data, get_index())
		return true

	func _drop_data(_at: Vector2, _data: Variant) -> void:
		pass

	func _notification(what: int) -> void:
		if what != NOTIFICATION_DRAG_END or _start_index < 0:
			return
		modulate.a = 1.0
		if get_viewport().gui_is_drag_successful():
			_dialog._apply_order()
		else:
			get_parent().move_child(self, _start_index)
		_start_index = -1
