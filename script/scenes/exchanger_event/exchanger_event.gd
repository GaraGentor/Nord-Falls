extends RewardDialog

## Ereignis Der Wechsler: kommt nur, wenn ein Monster Trophäen trägt (Monster._gems / _gem_counts).
## Links stehen die Monster nebeneinander mit ihren Trophäen, eine Zeile pro Wert. Eine Zeile anklicken wählt eine
## Trophäe davon. Rechts daneben stehen Würfeln und Umwidmen, alles ohne Scrollen auf einen Blick.
## - Neu würfeln: kostenlos, höchstens FREE_REROLLS Trophäen pro Besuch. Die Trophäe wird zu einer Trophäe eines
##   zufälligen anderen Werts mit gleich vielen Punkten.
## - Umwidmen: gezielt auf einen anderen Wert, kostet Monster Essenz (retarget_price), so oft man bezahlen kann.
## Punkte pro Trophäe: der Schnitt der Trophäen dieses Werts (Trophäen verschiedener Tiefen sind verschieden stark).

const ACCENT := Color(0.35, 0.7, 0.6)
const FREE_REROLLS := 3
const RETARGET_PRICE := 25
const RETARGET_PRICE_PER_DEPTH := 10
const GemField = preload("res://script/scenes/gems/gems.gd")
const SELECTED_COLOR := Color(1, 1, 1)
const ROW_COLOR := Color(0.75, 0.75, 0.75)
## Breite der rechten Spalte mit Würfeln, Umwidmen und Weitergehen (vier Trophäen-Knöpfe passen nebeneinander)
const ACTIONS_WIDTH := 380.0

var _rerolls_left := FREE_REROLLS
## {"mon": Monster, "stat": String} der gewählten Trophäe, leer = keine
var _selected := {}
var _list: HBoxContainer
var _info: Label
var _reroll_button: Button
var _retarget_row: HBoxContainer

static func retarget_price() -> int:
	return RETARGET_PRICE + State.map_level * RETARGET_PRICE_PER_DEPTH

## Punkte einer einzelnen Trophäe dieses Werts (gespeicherter Bonus ohne Relikt-Bonus)
static func trophy_bonus(mon: Monster, stat: String) -> int:
	var count := mon.gem_count(stat)
	return roundi(float(mon._gems.get(stat, 0)) / count) if count > 0 else 0

## Eine Trophäe von from nach to verschieben
static func move_trophy(mon: Monster, from: String, to: String) -> void:
	var bonus := trophy_bonus(mon, from)
	if bonus <= 0 or from == to:
		return
	mon._gems[from] = mon._gems.get(from, 0) - bonus
	mon._gem_counts[from] = mon.gem_count(from) - 1
	if mon._gem_counts[from] <= 0:
		mon._gems.erase(from)
		mon._gem_counts.erase(from)
	mon.add_gem(to, bonus)

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("EVENT_EXCHANGER_TITLE"))
	set_drag_hint(tr("EVENT_EXCHANGER_DESC").format({"rerolls": FREE_REROLLS, "price": Helper.me_text(retarget_price())}))
	_columns.visible = false

	# links die Monster nebeneinander (je eine Spalte mit ihren Trophäen), rechts Würfeln und Umwidmen
	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 30)
	add_footer(body)
	_list = HBoxContainer.new()
	_list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_list.add_theme_constant_override("separation", 24)
	body.add_child(_list)

	var actions := VBoxContainer.new()
	actions.custom_minimum_size.x = ACTIONS_WIDTH
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 14)
	body.add_child(actions)

	_info = Label.new()
	_info.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_info.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	actions.add_child(_info)

	_reroll_button = plate_button("")
	_reroll_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_reroll_button.pressed.connect(_reroll)
	actions.add_child(_reroll_button)

	_retarget_row = HBoxContainer.new()
	_retarget_row.alignment = BoxContainer.ALIGNMENT_CENTER
	_retarget_row.add_theme_constant_override("separation", 10)
	actions.add_child(_retarget_row)

	var leave := plate_button(tr("EVENT_LEAVE"))
	leave.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	actions.add_child(leave)
	leave.pressed.connect(close)
	_rebuild()

func _rebuild() -> void:
	for child in _list.get_children():
		_list.remove_child(child)
		child.queue_free()
	for mon: Monster in State.mons:
		var column := VBoxContainer.new()
		column.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		column.add_theme_constant_override("separation", 6)
		_list.add_child(column)
		var header := HBoxContainer.new()
		header.add_theme_constant_override("separation", 10)
		var portrait := mon_icon(mon)
		portrait.custom_minimum_size = PORTRAIT_SIZE
		header.add_child(portrait)
		var name_label := Label.new()
		name_label.theme = LABEL_THEME
		name_label.text = Helper.mon_battle_name(mon)
		name_label.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
		header.add_child(name_label)
		column.add_child(header)
		var any := false
		for stat in GemField.STATS:
			if mon.gem_count(stat) <= 0:
				continue
			any = true
			column.add_child(_trophy_row(mon, stat))
		if not any:
			var none := Label.new()
			none.text = tr("EVENT_EXCHANGER_NONE")
			none.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
			column.add_child(none)
	_refresh()

func _trophy_row(mon: Monster, stat: String) -> Control:
	var button := Button.new()
	button.theme = BUTTON_THEME
	button.alignment = HORIZONTAL_ALIGNMENT_LEFT
	button.icon = load(GemField.STATS[stat].icon)
	button.expand_icon = true
	button.custom_minimum_size = Vector2(0, 56)
	button.add_theme_constant_override("icon_max_width", 48)
	RewardDialog.clear_button_styles(button, StyleBoxEmpty.new())
	button.text = tr("EVENT_EXCHANGER_ROW").format({
		"trophy": tr(GemField.STATS[stat].name),
		"count": mon.gem_count(stat),
		"bonus": trophy_bonus(mon, stat),
	})
	var selected: bool = _selected.get("mon") == mon and _selected.get("stat") == stat
	button.add_theme_color_override("font_color", SkillDetailPopup.GOLD if selected else IronPlate.TEXT_COLOR)
	button.modulate = SELECTED_COLOR if selected else ROW_COLOR
	button.pressed.connect(_select.bind(mon, stat))
	return button

func _select(mon: Monster, stat: String) -> void:
	_selected = {"mon": mon, "stat": stat}
	_rebuild()

func _refresh() -> void:
	for child in _retarget_row.get_children():
		_retarget_row.remove_child(child)
		child.queue_free()
	var has_selection: bool = not _selected.is_empty() and _selected.mon.gem_count(_selected.stat) > 0
	if not has_selection:
		_selected = {}
	_reroll_button.text = tr("EVENT_EXCHANGER_REROLL").format({"left": _rerolls_left})
	_reroll_button.disabled = not has_selection or _rerolls_left <= 0
	if not has_selection:
		_info.text = tr("EVENT_EXCHANGER_PICK")
		return
	_info.text = tr("EVENT_EXCHANGER_SELECTED").format({
		"trophy": tr(GemField.STATS[_selected.stat].name),
		"mon": Helper.mon_battle_name(_selected.mon),
		"price": Helper.me_text(retarget_price()),
	})
	for stat in GemField.STATS:
		if stat == _selected.stat:
			continue
		var target := icon_button(load(GemField.STATS[stat].icon))
		target.tooltip_text = tr("EVENT_EXCHANGER_RETARGET").format({"trophy": tr(GemField.STATS[stat].name), "price": Helper.me_text(retarget_price())})
		target.disabled = State.ep < retarget_price()
		target.pressed.connect(_retarget.bind(stat))
		_retarget_row.add_child(target)

func _reroll() -> void:
	if _selected.is_empty() or _rerolls_left <= 0:
		return
	var options: Array = GemField.STATS.keys().filter(func(stat): return stat != _selected.stat)
	var to: String = options.pick_random()
	move_trophy(_selected.mon, _selected.stat, to)
	_rerolls_left -= 1
	Helper.show_unlock_message(tr("EVENT_EXCHANGER_REROLLED").format({"trophy": tr(GemField.STATS[to].name)}))
	_selected = {"mon": _selected.mon, "stat": to}
	_rebuild()

func _retarget(to: String) -> void:
	if _selected.is_empty() or State.ep < retarget_price():
		return
	State.ep -= retarget_price()
	move_trophy(_selected.mon, _selected.stat, to)
	_selected = {"mon": _selected.mon, "stat": to}
	_rebuild()
