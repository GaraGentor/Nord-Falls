extends RewardDialog

## Ereignis Würfelspieler: ein Spiel um eine Boss Träne. Man setzt Monster Essenz (STAKE_SHARE des Vorrats,
## mindestens Map.GAMBLER_MIN_STAKE) und würfelt dann, so oft man will: jeder Wurf zählt zur Summe.
## Über BUST_ABOVE ist alles weg. Aufhören geht jederzeit, ausgezahlt wird nach der Summe (PAYOUTS):
##   21     -> Boss Träne und der Einsatz zurück
##   19-20  -> Boss Träne
##   16-18  -> doppelter Einsatz in Essenz
##   bis 15 -> der Einsatz ist weg
## Anders als beim Glücksrad entscheidet man selbst, wie weit man es treibt.

const ACCENT := Color(0.6, 0.3, 0.7)
const STAKE_SHARE := 0.3
const BUST_ABOVE := 21
const TEAR_FROM := 19
const GOLD_FROM := 16
const DIE_SIZE := Vector2(110, 110)
const ROLL_TIME := 0.5
const WIN_COLOR := Color(0.5, 0.9, 0.5)
const LOSE_COLOR := Color(0.95, 0.4, 0.35)

var _stake: int
var _sum := 0
var _rolls: Array[int] = []
var _playing := false
var _die: Label
var _sum_label: Label
var _history: Label
var _result: Label
var _buttons: HBoxContainer

static func stake() -> int:
	return maxi(Map.GAMBLER_MIN_STAKE, int(State.ep * STAKE_SHARE))

func _ready() -> void:
	use_map_layout()
	set_accent(ACCENT)
	set_title(tr("EVENT_GAMBLER_TITLE"))
	_stake = stake()
	set_drag_hint(tr("EVENT_GAMBLER_DESC").format({"stake": Helper.me_text(_stake), "max": BUST_ABOVE,
		"tear": TEAR_FROM, "gold": GOLD_FROM}))
	_columns.visible = false

	var table := VBoxContainer.new()
	table.alignment = BoxContainer.ALIGNMENT_CENTER
	table.size_flags_vertical = Control.SIZE_EXPAND_FILL
	table.add_theme_constant_override("separation", 12)
	add_footer(table)
	var die_panel := PanelContainer.new()
	die_panel.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	die_panel.custom_minimum_size = DIE_SIZE
	_die = Label.new()
	_die.theme = LABEL_THEME
	_die.add_theme_font_size_override("font_size", 64)
	_die.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_die.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_die.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	_die.text = "?"
	IronPlate.frame(die_panel, _die, 10, 10)
	table.add_child(die_panel)
	_sum_label = Label.new()
	_sum_label.theme = LABEL_THEME
	_sum_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sum_label.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	table.add_child(_sum_label)
	_history = Label.new()
	_history.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_history.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	table.add_child(_history)

	_result = Label.new()
	_result.theme = LABEL_THEME
	_result.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_result.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_result.visible = false
	add_footer(_result)

	_buttons = HBoxContainer.new()
	_buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	_buttons.add_theme_constant_override("separation", 24)
	add_footer(_buttons)
	_refresh()
	_show_start_buttons()

func _show_start_buttons() -> void:
	_clear_buttons()
	var leave := plate_button(tr("EVENT_LEAVE"))
	leave.pressed.connect(close)
	_buttons.add_child(leave)
	var play := plate_button(tr("EVENT_GAMBLER_PLAY").format({"stake": Helper.me_text(_stake)}))
	play.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	play.disabled = State.ep < _stake
	play.pressed.connect(_start)
	_buttons.add_child(play)

func _start() -> void:
	if State.ep < _stake:
		return
	State.ep -= _stake
	_playing = true
	_show_game_buttons()
	_roll()

func _show_game_buttons() -> void:
	_clear_buttons()
	var stop := plate_button(tr("EVENT_GAMBLER_STOP"))
	stop.pressed.connect(_stop)
	_buttons.add_child(stop)
	var roll := plate_button(tr("EVENT_GAMBLER_ROLL"))
	roll.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	roll.pressed.connect(_roll)
	_buttons.add_child(roll)

func _roll() -> void:
	if not _playing:
		return
	for button: Button in _buttons.get_children():
		button.disabled = true
	# der Würfel rattert kurz durch, dann steht die Zahl
	var tween := create_tween()
	for i in 6:
		tween.tween_callback(func(): _die.text = str(randi_range(1, 6)))
		tween.tween_interval(ROLL_TIME / 6.0)
	await tween.finished
	var value := randi_range(1, 6)
	_die.text = str(value)
	_rolls.append(value)
	_sum += value
	_refresh()
	if _sum > BUST_ABOVE:
		_finish()
		return
	for button: Button in _buttons.get_children():
		button.disabled = false

func _stop() -> void:
	if _playing:
		_finish()

## Auszahlung nach der Summe (siehe oben)
func _finish() -> void:
	_playing = false
	_clear_buttons()
	var text: String
	var won := true
	if _sum > BUST_ABOVE:
		text = tr("EVENT_GAMBLER_BUST").format({"sum": _sum})
		won = false
	elif _sum >= TEAR_FROM:
		SaveManager.add_boss_shard(1)
		State.boss_shards += 1
		if _sum == BUST_ABOVE:
			State.ep += _stake
			text = tr("EVENT_GAMBLER_JACKPOT").format({"stake": Helper.me_text(_stake)})
		else:
			text = tr("EVENT_GAMBLER_TEAR")
	elif _sum >= GOLD_FROM:
		State.ep += _stake * 2
		text = tr("EVENT_GAMBLER_GOLD").format({"amount": Helper.me_text(_stake * 2)})
	else:
		text = tr("EVENT_GAMBLER_LOW").format({"sum": _sum})
		won = false
	_result.text = text
	_result.add_theme_color_override("font_color", WIN_COLOR if won else LOSE_COLOR)
	_result.visible = true
	var ok := plate_button(tr("COMMON_OK"))
	ok.pressed.connect(close)
	_buttons.add_child(ok)

func _refresh() -> void:
	_sum_label.text = tr("EVENT_GAMBLER_SUM").format({"sum": _sum, "max": BUST_ABOVE})
	_sum_label.add_theme_color_override("font_color", LOSE_COLOR if _sum > BUST_ABOVE else (WIN_COLOR if _sum >= TEAR_FROM else IronPlate.TEXT_COLOR))
	_history.text = " + ".join(PackedStringArray(_rolls.map(func(v): return str(v))))

func _clear_buttons() -> void:
	for child in _buttons.get_children():
		_buttons.remove_child(child)
		child.queue_free()
