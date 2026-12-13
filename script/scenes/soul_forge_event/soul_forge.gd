class_name SoulForge
extends RewardDialog

## Ereignis Seelenschmied: zwei Skills im Team verschmelzen zu einem. Der Skill, der eingeschmolzen wird, geht verloren,
## der andere bekommt dessen Elemente als Effekt-Element dazu ("forged_nature"). Sein Element-Effekt löst ab jetzt
## sicher aus (ElementEffects.is_forged). Schaden, Element-Faktor, Kosten und welche Elemente das Monster braucht,
## bleiben wie sie sind: es kommen nur die Elemente und ihr Effekt dazu.
##
## Regeln (wie bei der Element-Leihgabe, ElementLoan):
##   > Passive und universelle Skills (Chaos) verschmelzen nicht.
##   > Das Ergebnis muss ein Kombi-Element mit Effekt sein (ElementLoan.gives_effect): höchstens Monster.MAX_ELEMENTS
##     Elemente, Chaos bleibt dem Endboss. Zwei Zweier-Skills gehen also nur, wenn sie sich ein Element teilen
##     (Dampf + Blitz = Gewitter), Dampf + Staub (alle vier) geht nicht.
##   > Der eingeschmolzene Skill muss ein neues Element mitbringen. Ein schon verschmolzener Skill zählt mit seinen
##     verschmolzenen Elementen und kann weiter wachsen (Dampf -> Gewitter).
##   > Skills beider Monster gehen, auch vom einen auf das andere (der Partner opfert einen Skill). Ein Monster gibt
##     nie seinen letzten Skill her.
##
## Ansicht: links und rechts je ein Monster mit seinen Skills als gut lesbare Knöpfe (Name in Elementfarbe).
## Erst den Skill anklicken, der eingeschmolzen wird, dann den, der ihn aufnimmt (auch beim Partner).
## In der Mitte stehen beide als große Karten: links der Skill, der verschwindet, rechts der aufnehmende Skill so,
## wie er danach aussieht (neues Element samt Effekt in der Beschreibung). Verschmelzen bestätigt. Einmal pro Ereignis.

const ACCENT := Color(0.85, 0.4, 0.15)
## große Karten in der Mitte
const SLOT_SIZE := Vector2(220, 214)
## Spalte eines Monsters mit seinen Skill-Knöpfen
const SIDE_WIDTH := 290.0
const SKILL_BUTTON_HEIGHT := 46.0
const SKILL_FONT_SIZE := 24
const ARROW_FONT_SIZE := 48
const PLACEHOLDER_FONT_SIZE := 64
const DIM := Color(0.4, 0.4, 0.4)
const SOURCE_RIM := Color(1.0, 0.45, 0.3)
const TARGET_RIM := SkillDetailPopup.GOLD

# ─────────────────────────
# Regeln

## Elemente, die der Skill für Effekte mitbringt: verschmolzene, sonst seine eigenen
static func skill_mask(skill: Dictionary) -> int:
	return int(skill.get("forged_nature", skill.get("nature", 0)))

static func can_take_part(skill: Dictionary) -> bool:
	return not Skills.is_passive(skill) and not Skills.is_universal(skill) and int(skill.get("nature", 0)) != 0

## Element-Maske nach dem Verschmelzen von source in target, 0 = geht nicht
static func fusion_result(target: Dictionary, source: Dictionary) -> int:
	if is_same(target, source) or not can_take_part(target) or not can_take_part(source):
		return 0
	var before := skill_mask(target)
	var combined := before | skill_mask(source)
	if combined == before or Map.count_elements(combined) > Monster.MAX_ELEMENTS:
		return 0
	return combined if ElementLoan.gives_effect(target, combined) else 0

## Darf source_mon diesen Skill hergeben? (nie den letzten, außer er bleibt beim selben Monster im Ziel)
static func can_give(source_mon: Monster, target_mon: Monster) -> bool:
	return source_mon == target_mon or source_mon._skills.size() > 1

## Gibt es im Team überhaupt ein Paar, das sich verschmelzen lässt? (Map.event_available)
static func has_any_fusion() -> bool:
	for target_mon: Monster in State.mons:
		for source_mon: Monster in State.mons:
			if not can_give(source_mon, target_mon):
				continue
			for target in target_mon._skills:
				for source in source_mon._skills:
					if fusion_result(target, source) != 0:
						return true
	return false

static func fuse(target: Dictionary, source_mon: Monster, source: Dictionary) -> void:
	var result := fusion_result(target, source)
	if result == 0:
		return
	target.forged_nature = result
	source_mon._skills.erase(source)

## Der Skill so, wie er nach dem Verschmelzen aussähe (für die Vorschau-Karte, das Original bleibt unberührt)
static func preview_skill(target: Dictionary, source: Dictionary) -> Dictionary:
	var preview := target.duplicate(true)
	preview.forged_nature = fusion_result(target, source)
	return preview

# ─────────────────────────
# Ansicht

## {"mon": Monster, "skill": Dictionary, "button": Button, "plate": IronPlate}
var _entries: Array = []
var _source: Dictionary = {}
var _target: Dictionary = {}
var _source_slot: VBoxContainer
var _result_slot: VBoxContainer
var _info: Label
var _buttons: HBoxContainer
var _forge_button: Button
var _reset_button: Button
var _leave_button: Button
var _done := false

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("EVENT_FORGE_TITLE"))
	set_drag_hint("EVENT_FORGE_DESC")
	_columns.visible = false

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 24)
	add_footer(body)
	var mons: Array = State.mons
	if not mons.is_empty():
		body.add_child(_mon_column(mons[0]))
	body.add_child(_forge_center())
	for i in range(1, mons.size()):
		body.add_child(_mon_column(mons[i]))
	_refresh()

## Mitte: links die Karte, die eingeschmolzen wird, Pfeil, rechts die aufnehmende Karte als Vorschau.
## Darunter der Hinweis, was als Nächstes zu tun ist, und die Knöpfe.
func _forge_center() -> Control:
	var center := VBoxContainer.new()
	center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	center.alignment = BoxContainer.ALIGNMENT_CENTER
	center.add_theme_constant_override("separation", 10)
	var slots := HBoxContainer.new()
	slots.alignment = BoxContainer.ALIGNMENT_CENTER
	slots.add_theme_constant_override("separation", 14)
	center.add_child(slots)
	_source_slot = _slot(tr("EVENT_FORGE_SLOT_SOURCE"))
	slots.add_child(_source_slot)
	var arrow := Label.new()
	arrow.theme = LABEL_THEME
	arrow.text = PREVIEW_ARROW
	arrow.add_theme_font_size_override("font_size", ARROW_FONT_SIZE)
	arrow.add_theme_color_override("font_color", ACCENT)
	slots.add_child(arrow)
	_result_slot = _slot(tr("EVENT_FORGE_SLOT_RESULT"))
	slots.add_child(_result_slot)

	_info = Label.new()
	_info.theme = LABEL_THEME
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.custom_minimum_size.x = SLOT_SIZE.x * 2
	_info.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	center.add_child(_info)

	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 24)
	_leave_button = plate_button(tr("EVENT_LEAVE"))
	_leave_button.pressed.connect(close)
	_buttons.add_child(_leave_button)
	_reset_button = plate_button(tr("EVENT_FORGE_RESET"))
	_reset_button.pressed.connect(_reset)
	_buttons.add_child(_reset_button)
	_forge_button = plate_button(tr("EVENT_FORGE_CONFIRM"))
	_forge_button.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	_forge_button.pressed.connect(_forge)
	_buttons.add_child(_forge_button)
	center.add_child(_buttons)
	return center

## Platz für eine große Karte mit Überschrift darüber
func _slot(caption: String) -> VBoxContainer:
	var slot := VBoxContainer.new()
	slot.add_theme_constant_override("separation", 4)
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	slot.add_child(label)
	return slot

## Karte (oder Fragezeichen, solange nichts gewählt ist) in einen Platz legen
func _fill_slot(slot: VBoxContainer, skill: Dictionary, mon: Monster) -> void:
	for i in range(1, slot.get_child_count()):
		var old := slot.get_child(i)
		slot.remove_child(old)
		old.queue_free()
	var content: Control
	if skill.is_empty():
		var empty := PanelContainer.new()
		IronPlate.back(empty)
		empty.add_theme_stylebox_override("panel", StyleBoxEmpty.new())
		var mark := Label.new()
		mark.theme = LABEL_THEME
		mark.text = "?"
		mark.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		mark.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		mark.add_theme_font_size_override("font_size", PLACEHOLDER_FONT_SIZE)
		mark.add_theme_color_override("font_color", DIM)
		empty.add_child(mark)
		content = empty
	else:
		content = EggSkillCard.create(skill, mon)
	content.custom_minimum_size = SLOT_SIZE
	content.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	slot.add_child(content)

## Spalte eines Monsters: Bild und Name, darunter jeder Skill als Knopf
func _mon_column(mon: Monster) -> Control:
	var column := VBoxContainer.new()
	column.custom_minimum_size.x = SIDE_WIDTH
	column.add_theme_constant_override("separation", 6)
	var header := HBoxContainer.new()
	header.add_theme_constant_override("separation", 8)
	var portrait := mon_icon(mon)
	portrait.custom_minimum_size = PORTRAIT_SIZE
	header.add_child(portrait)
	var name_label := Label.new()
	name_label.theme = LABEL_THEME
	name_label.text = Helper.mon_battle_name(mon)
	name_label.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	header.add_child(name_label)
	column.add_child(header)
	for skill in mon._skills:
		var entry := {"mon": mon, "skill": skill}
		_build_skill_button(entry)
		column.add_child(entry.button)
		_entries.append(entry)
	return column

func _build_skill_button(entry: Dictionary) -> void:
	var skill: Dictionary = entry.skill
	var button := Button.new()
	button.theme = BUTTON_THEME
	RewardDialog.clear_button_styles(button, _margins())
	button.custom_minimum_size = Vector2(SIDE_WIDTH, SKILL_BUTTON_HEIGHT)
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	button.clip_text = true
	button.add_theme_font_size_override("font_size", SKILL_FONT_SIZE)
	var color := SkillCardPaper.readable_color(Helper.color_by_type(skill_mask(skill)))
	for state in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color", "font_disabled_color"]:
		button.add_theme_color_override(state, color)
	button.text = _skill_label(skill)
	button.tooltip_text = Helper.skill_description(skill)
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	var plate := IronPlate.back(button)
	button.mouse_entered.connect(_on_hover.bind(entry, true))
	button.mouse_exited.connect(_on_hover.bind(entry, false))
	button.pressed.connect(_on_pick.bind(entry))
	entry.button = button
	entry.plate = plate

func _margins() -> StyleBoxEmpty:
	var margins := StyleBoxEmpty.new()
	margins.content_margin_left = 14
	margins.content_margin_right = 10
	return margins

## Name, bei schon verschmolzenen Skills mit ihrem Kombi-Element dahinter
func _skill_label(skill: Dictionary) -> String:
	if not skill.has("forged_nature"):
		return tr(skill.name)
	return "%s (%s)" % [tr(skill.name), tr(ColorMap.get_combo(int(skill.forged_nature)).label)]

func _on_hover(entry: Dictionary, over: bool) -> void:
	if over and not entry.button.disabled and not _is_marked(entry):
		entry.plate.set_rim(IronPlate.TEXT_COLOR)
	else:
		_paint_rim(entry)

func _on_pick(entry: Dictionary) -> void:
	if _done:
		return
	if is_same(entry, _source):
		_reset()
		return
	if _source.is_empty():
		if _can_be_source(entry):
			_source = entry
	elif _can_be_target(entry):
		_target = entry
	elif _can_be_source(entry):
		# anderer Skill passt nicht als Ziel: neu anfangen mit ihm als einzuschmelzendem Skill
		_source = entry
		_target = {}
	_refresh()

## Lässt sich dieser Skill in irgendeinen anderen einschmelzen?
func _can_be_source(entry: Dictionary) -> bool:
	return _entries.any(func(other): return _fits(other, entry))

func _can_be_target(entry: Dictionary) -> bool:
	return _fits(entry, _source)

func _fits(target: Dictionary, source: Dictionary) -> bool:
	return can_give(source.mon, target.mon) and fusion_result(target.skill, source.skill) != 0

func _is_marked(entry: Dictionary) -> bool:
	return is_same(entry, _source) or is_same(entry, _target)

func _paint_rim(entry: Dictionary) -> void:
	if is_same(entry, _source):
		entry.plate.set_rim(SOURCE_RIM)
	elif is_same(entry, _target):
		entry.plate.set_rim(TARGET_RIM)
	else:
		entry.plate.set_rim(IronPlate.RIM)

func _reset() -> void:
	_source = {}
	_target = {}
	_refresh()

func _refresh() -> void:
	for entry in _entries:
		var selectable: bool
		if _done:
			selectable = false
		elif _source.is_empty():
			selectable = _can_be_source(entry)
		else:
			# Ziele leuchten, andere mögliche Quellen bleiben anklickbar (Wechsel der Wahl)
			selectable = _is_marked(entry) or _can_be_target(entry) or _can_be_source(entry)
		var button: Button = entry.button
		button.disabled = not selectable and not _is_marked(entry)
		var lit := _is_marked(entry) or (selectable and (_source.is_empty() or _can_be_target(entry)))
		button.modulate = Color.WHITE if lit or (_done and is_same(entry, _target)) else DIM
		_paint_rim(entry)
	_leave_button.visible = not _done
	_reset_button.visible = not _done and not _source.is_empty()
	_forge_button.visible = not _done and not _target.is_empty()
	if _done:
		return
	_fill_slot(_source_slot, _source.get("skill", {}), _source.get("mon"))
	if _target.is_empty():
		_fill_slot(_result_slot, {}, null)
	else:
		_fill_slot(_result_slot, preview_skill(_target.skill, _source.skill), _target.mon)
	if _source.is_empty():
		_info.text = tr("EVENT_FORGE_PICK_SOURCE")
	elif _target.is_empty():
		_info.text = tr("EVENT_FORGE_PICK_TARGET").format({"skill": tr(_source.skill.name)})
	else:
		_info.text = tr("EVENT_FORGE_PREVIEW").format({
			"source": tr(_source.skill.name),
			"from": Helper.mon_battle_name(_source.mon),
			"target": tr(_target.skill.name),
			"mon": Helper.mon_battle_name(_target.mon),
			"element": tr(ColorMap.get_combo(fusion_result(_target.skill, _source.skill)).label),
		})

func _forge() -> void:
	if _source.is_empty() or _target.is_empty() or _done:
		return
	var result := fusion_result(_target.skill, _source.skill)
	fuse(_target.skill, _source.mon, _source.skill)
	_done = true
	# der eingeschmolzene Skill verglüht (Knopf und Karte), der aufnehmende zeigt seinen neuen Effekt
	var source_card := _source_slot.get_child(_source_slot.get_child_count() - 1)
	var tween := create_tween().set_parallel()
	tween.tween_property(source_card, "modulate", Color(1.5, 0.6, 0.2, 0.0), 0.6)
	tween.tween_property(_source.button, "modulate", Color(1.5, 0.6, 0.2, 0.0), 0.6)
	_entries.erase(_source)
	_fill_slot(_result_slot, _target.skill, _target.mon)
	_target.button.text = _skill_label(_target.skill)
	_target.button.tooltip_text = Helper.skill_description(_target.skill)
	_info.text = tr("EVENT_FORGE_DONE").format({"skill": tr(_target.skill.name), "element": tr(ColorMap.get_combo(result).label)})
	_refresh()
	_reset_button.visible = false
	_forge_button.visible = false
	var ok := plate_button(tr("COMMON_OK"))
	ok.pressed.connect(close)
	_buttons.add_child(ok)
