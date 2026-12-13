extends RewardDialog

## Ereignis OP-Tisch: ein Monster legt sich unters Messer und verschiebt sein Wachstum (Growth, das Netzdiagramm).
## Man nimmt Punkte von einem Wert ("-") und gibt sie einem anderen ("+"), höchstens MAX_STEPS Punkte zu je STEP
## Anteil. Die Summe bleibt gleich, kein Anteil fällt unter MIN_SHARE. Das Netz zeigt die Änderung sofort, auch die
## Werte an den Achsen. Die Operation kostet OP_HP_COST der max. KP (nie tödlich).
## Jedes Monster im Team darf einmal unters Messer, danach geht es mit dem nächsten weiter.
## Das Wachstum gehört sonst der ganzen Art (State.rolled_mon_stats): das operierte Monster bekommt eine eigene Kopie.
## Tragbarer OP-Tisch (Relics "portable_op", portable = true): Relics.PORTABLE_OP_STEPS Punkte, keine Wunde, nur ein Monster.

const ACCENT := Color(0.75, 0.85, 0.9)
## Anteil am Wachstum, den ein Punkt verschiebt (Anteile summieren sich zu 1)
const STEP := 0.01
const MAX_STEPS := 5
const MIN_SHARE := 0.03
## Wunde der Operation: so viel der max. KP gehen verloren, mindestens 1 KP bleibt
const OP_HP_COST := 0.1
const RADAR_SIZE := Vector2(320, 280)
const SELECTED_COLOR := Color(1, 1, 1)
const UNSELECTED_COLOR := Color(0.5, 0.5, 0.5)

var _mon: Monster
## Monster -> sein Growth vor dem Ereignis (zurück beim Weitergehen)
var _original := {}
## Stat -> verschobene Punkte (+ bekommt, - gibt)
var _delta := {}
var _radar: GrowthRadar
var _rows := {}
var _points_label: Label
var _confirm: Button
var _mon_buttons := {}
## Schon operierte Monster (behalten ihre Kopie, lassen sich nicht mehr wählen)
var _operated := {}
## Tragbarer OP-Tisch (vor add_child setzen, world_map.gd _next_pending_reward)
var portable := false

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("RELIC_PORTABLE_OP" if portable else "EVENT_OP_TITLE"))
	if portable:
		set_drag_hint(tr("EVENT_OP_PORTABLE_DESC").format({"steps": _max_steps()}))
	else:
		set_drag_hint(tr("EVENT_OP_DESC").format({"steps": MAX_STEPS, "hp": roundi(OP_HP_COST * 100)}))
	_columns.visible = false

	var body := HBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_theme_constant_override("separation", 30)
	add_footer(body)

	var left := VBoxContainer.new()
	left.add_theme_constant_override("separation", 10)
	body.add_child(left)
	var picker := HBoxContainer.new()
	picker.alignment = BoxContainer.ALIGNMENT_CENTER
	picker.add_theme_constant_override("separation", 12)
	left.add_child(picker)
	for mon: Monster in State.mons:
		var button := Button.new()
		button.theme = BUTTON_THEME
		RewardDialog.clear_button_styles(button, StyleBoxEmpty.new())
		button.icon = Monmap.texture(mon._name, Monmap.SMALL)
		button.expand_icon = true
		button.custom_minimum_size = PORTRAIT_SIZE * 1.4
		button.tooltip_text = Helper.mon_battle_name(mon)
		button.pressed.connect(_pick.bind(mon))
		picker.add_child(button)
		_mon_buttons[mon] = button
	_radar = GrowthRadar.new()
	_radar.custom_minimum_size = RADAR_SIZE
	left.add_child(_radar)

	var right := VBoxContainer.new()
	right.alignment = BoxContainer.ALIGNMENT_CENTER
	right.add_theme_constant_override("separation", 8)
	body.add_child(right)
	for stat in Growth.ATTRS:
		right.add_child(_stat_row(stat))
	_points_label = Label.new()
	_points_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_points_label.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	right.add_child(_points_label)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 24)
	var leave := plate_button(tr("EVENT_LEAVE"))
	leave.pressed.connect(_leave)
	buttons.add_child(leave)
	_confirm = plate_button(tr("EVENT_OP_CONFIRM"))
	_confirm.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	_confirm.pressed.connect(_operate)
	buttons.add_child(_confirm)
	add_footer(buttons)
	_pick(State.mons[0])

func _stat_row(stat: String) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var icon := TextureRect.new()
	icon.texture = StatsGrid.ICONS[stat]
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = Vector2(32, 32)
	row.add_child(icon)
	var label := Label.new()
	label.custom_minimum_size.x = 220
	label.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	row.add_child(label)
	var minus := plate_button("-")
	minus.pressed.connect(_shift.bind(stat, -1))
	row.add_child(minus)
	var plus := plate_button("+")
	plus.pressed.connect(_shift.bind(stat, 1))
	row.add_child(plus)
	_rows[stat] = {"label": label, "minus": minus, "plus": plus}
	return row

## Monster wählen: angefangene Verschiebungen am anderen Monster verfallen
func _pick(mon: Monster) -> void:
	if _operated.has(mon):
		return
	if _mon and _mon != mon and not _operated.has(_mon):
		_mon._growth = _original[_mon]
	_mon = mon
	if not _original.has(mon):
		_original[mon] = mon._growth
	mon._growth = _copy(_original[mon])
	_delta = {}
	for other in _mon_buttons:
		_mon_buttons[other].modulate = SELECTED_COLOR if other == mon else UNSELECTED_COLOR
		_mon_buttons[other].disabled = _operated.has(other)
	_radar.show_mons([{"mon": mon, "color": Helper.color_by_mon(mon)}])
	_radar.show_values(mon)
	_refresh()

static func _copy(growth: Growth) -> Growth:
	var preferred := {}
	for attr in Growth.ATTRS:
		preferred[attr] = growth[attr]
	var copy := Growth.new(preferred)
	# Growth.new würfelt die Anteile neu, die Kopie soll genau gleich sein
	for attr in Growth.ATTRS:
		copy[attr] = growth[attr]
	return copy

func _max_steps() -> int:
	return Relics.PORTABLE_OP_STEPS if portable else MAX_STEPS

func _points_given() -> int:
	var total := 0
	for stat in _delta:
		total += maxi(-_delta[stat], 0)
	return total

func _points_taken() -> int:
	var total := 0
	for stat in _delta:
		total += maxi(_delta[stat], 0)
	return total

func _can_shift(stat: String, direction: int) -> bool:
	if _operated.has(_mon):
		return false
	var current: int = _delta.get(stat, 0)
	if direction < 0:
		# Punkt zurücknehmen geht immer, neu abgeben nur bis MAX_STEPS und nicht unter MIN_SHARE
		if current > 0:
			return true
		return _points_given() < _max_steps() and _mon._growth[stat] - STEP >= MIN_SHARE - 0.0001
	# Punkt vergeben: nur so viele, wie anderswo abgegeben wurden
	if current < 0:
		return true
	return _points_taken() < _points_given()

func _shift(stat: String, direction: int) -> void:
	if not _can_shift(stat, direction):
		return
	_delta[stat] = _delta.get(stat, 0) + direction
	_mon._growth[stat] += STEP * direction
	_radar.queue_redraw()
	_refresh()

func _refresh() -> void:
	for stat in _rows:
		var row: Dictionary = _rows[stat]
		var change: int = _delta.get(stat, 0)
		var text := "%s %d %%" % [tr(GrowthRadar.STAT_LABELS[stat]).trim_suffix(":"), roundi(_mon._growth[stat] * 100)]
		if change != 0:
			text += "  (%+d)" % change
		row.label.text = text
		row.minus.disabled = not _can_shift(stat, -1)
		row.plus.disabled = not _can_shift(stat, 1)
	var open := _points_given() - _points_taken()
	_points_label.text = tr("EVENT_OP_POINTS").format({"left": _max_steps() - _points_given(), "open": open})
	_confirm.disabled = _operated.has(_mon) or _points_given() == 0 or open != 0

func _operate() -> void:
	if _confirm.disabled:
		return
	# die Kopie bleibt beim Monster, die Art behält ihr Wachstum
	_operated[_mon] = true
	_original.erase(_mon)
	# der Tragbare OP-Tisch operiert ohne Wunde
	var wound := 0.0 if portable else minf(_mon.hp() * OP_HP_COST, _mon.hp() - _mon._lost_hp - 1.0)
	if wound > 0:
		_mon._lost_hp += wound
		# der Setter wartet auf dieses Signal, ohne Kampf käme es nie (wie Monster.revive)
		Events.damage_animation_done.emit.call_deferred(_mon)
	Helper.show_unlock_message(tr("EVENT_OP_DONE").format({"mon": Helper.mon_battle_name(_mon)}))
	# Tragbarer OP-Tisch: nur ein Monster
	if portable:
		close()
		return
	# weiter mit dem nächsten Monster, das noch nicht operiert wurde
	for mon: Monster in State.mons:
		if not _operated.has(mon):
			_pick(mon)
			return
	close()

func _leave() -> void:
	for mon in _original:
		mon._growth = _original[mon]
	close()
