class_name ModeDialog
extends InfoDialog

## Beschreibung der Schwierigkeitsstufen (Ei-Auswahl: Klick auf den Namen zwischen < und >).
## Eine Platte pro Stufe (Difficulty): Name in der Farbe der Stufe und was auf ihr dazukommt. Gesperrte Stufen
## sind ausgegraut und sagen, wie man sie freischaltet; ein Klick auf eine offene Stufe wählt sie (goldener Rand).
## Gewählt wird sofort (Spielstand), changed sagt der Ei-Auswahl Bescheid.

signal changed

const ROW_WIDTH := 720.0
const NAME_FONT_SIZE := 30
const EFFECT_FONT_SIZE := 22

var _rows: Array[Dictionary] = []

static func open(host: Node) -> ModeDialog:
	return InfoDialog.present(host, ModeDialog.new())

func _accent() -> Color:
	return Difficulty.color(Difficulty.selected())

func _build(content: VBoxContainer) -> void:
	content.add_child(_title(tr("MODE_DIFFICULTY"), SkillDetailPopup.GOLD))
	var list := _scroll_list(content)
	for level in Difficulty.MAX + 1:
		list.add_child(_stage_row(level))
	_refresh()

## Platte einer Stufe: Name und neue Effekte, Klick wählt sie (wenn offen)
func _stage_row(level: int) -> PanelContainer:
	var panel := PanelContainer.new()
	panel.custom_minimum_size.x = ROW_WIDTH
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 2)
	box.mouse_filter = MOUSE_FILTER_IGNORE
	var plate := IronPlate.frame(panel, box, 16, 8)
	var unlocked := Difficulty.is_unlocked(level)
	var name_label := _text(tr(Difficulty.name_key(level)), Difficulty.color(level), NAME_FONT_SIZE)
	name_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	box.add_child(name_label)
	var lines := []
	if level > 1:
		lines.append(tr("DIFFICULTY_EFFECT_PREVIOUS"))
	for key in Difficulty.EFFECTS[level]:
		lines.append("+ " + tr(key))
	if not unlocked:
		lines.append(tr("DIFFICULTY_LOCKED").format({"name": tr(Difficulty.name_key(level - 1))}))
	var effects := _text("\n".join(PackedStringArray(lines)), IronPlate.TEXT_COLOR, EFFECT_FONT_SIZE)
	effects.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	effects.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	effects.custom_minimum_size.x = ROW_WIDTH - 40
	box.add_child(effects)
	if unlocked:
		panel.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		panel.gui_input.connect(func(event: InputEvent):
			if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
				Difficulty.select(level)
				_refresh()
				changed.emit())
	else:
		panel.modulate = RewardDialog.LOCKED_COLOR
	_rows.append({"level": level, "plate": plate, "panel": panel})
	return panel

## Gewählte Stufe bekommt den goldenen Rand, der Dialog die Farbe der Stufe
func _refresh() -> void:
	var selected := Difficulty.selected()
	for row in _rows:
		row.plate.set_rim(SkillDetailPopup.GOLD if row.level == selected else IronPlate.RIM)
	if _panel:
		for child in _panel.get_children():
			if child is IronPlate:
				child.set_rim(_accent())
