class_name BattleDebugButtons
extends VBoxContainer

## Kampf-Cheats aus dem Debug-Menü (DebugSettings), als Spalte rechts neben den BattleControls im selben Stil:
##   Sofortsieg: ein Klick besiegt alle Gegner (battle.gd _debug_win)
##   Fang 100 %: schaltet die Fangchance auf 100 % und wieder zurück (DebugSettings.sure_catch, Helper.catch_chance)
## Jeder Knopf erscheint nur, wenn sein Schalter im Debug-Menü an ist.

##   Hand: Prototyp kompakte Kartenhand an/aus (DebugSettings.compact_hand_enabled, CardHand.set_compact)
##   Hintergrund: Linksklick nächster, Rechtsklick vorheriger Kampf-Hintergrund (battle.gd _apply_path_background)

signal win_pressed
signal compact_hand_toggled(on: bool)
## biome: Biom-Maske, deren Hintergrund gezeigt werden soll, -1 = der des aktuellen Bioms
signal background_selected(biome: int)

## Auswahl des Hintergrund-Knopfs: Beschriftung und Biom-Maske (-1 = aktuelles Biom)
const BACKGROUNDS := [
	["Biom", -1],
	["Erde", Enums.MON_TYPES.EARTH],
	["Feuer", Enums.MON_TYPES.FIRE],
	["Wasser", Enums.MON_TYPES.WATER],
	["Luft", Enums.MON_TYPES.AIR],
	["Eis", Enums.MON_TYPES.AIR | Enums.MON_TYPES.WATER],
	["Dampf", Enums.MON_TYPES.WATER | Enums.MON_TYPES.FIRE],
	["Blitz", Enums.MON_TYPES.FIRE | Enums.MON_TYPES.AIR],
	["Magma", Enums.MON_TYPES.EARTH | Enums.MON_TYPES.FIRE],
	["Schlamm", Enums.MON_TYPES.EARTH | Enums.MON_TYPES.WATER],
	["Staub", Enums.MON_TYPES.EARTH | Enums.MON_TYPES.AIR],
	["Sturm", Enums.MON_TYPES.AIR | Enums.MON_TYPES.WATER | Enums.MON_TYPES.FIRE],
	["Vulkan", Enums.MON_TYPES.EARTH | Enums.MON_TYPES.WATER | Enums.MON_TYPES.FIRE],
	["Asche", Enums.MON_TYPES.EARTH | Enums.MON_TYPES.AIR | Enums.MON_TYPES.FIRE],
	["Sumpf", Enums.MON_TYPES.EARTH | Enums.MON_TYPES.AIR | Enums.MON_TYPES.WATER],
	["Chaos", Enums.MON_TYPES.EARTH | Enums.MON_TYPES.FIRE | Enums.MON_TYPES.WATER | Enums.MON_TYPES.AIR],
]

const WIN_ICON := preload("res://assets/ui/icons/firework (1).svg")
const CATCH_ICON := preload("res://assets/ui/icons/battle/catch.svg")
const HAND_ICON := preload("res://assets/ui/icons/parchment.svg")
const SIZE := BattleControls.SIZE
const ICON_OFF := Color(0.55, 0.5, 0.4)

var _catch_style: StyleBoxFlat
var _catch_icon: TextureRect
var _catch_label: Label
var _hand_style: StyleBoxFlat
var _hand_icon: TextureRect
var _hand_label: Label
var _background_label: Label
var _background_index := 0

## Gibt es überhaupt einen Knopf?
static func wanted() -> bool:
	return DebugSettings.win_button_enabled() or DebugSettings.catch_button_enabled() \
		or DebugSettings.compact_hand_button_enabled() or DebugSettings.background_button_enabled()

func _ready() -> void:
	add_theme_constant_override("separation", 6)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	alignment = BoxContainer.ALIGNMENT_CENTER
	if DebugSettings.catch_button_enabled():
		var catch_slot := _slot(tr("BATTLE_DEBUG_CATCH_TOOLTIP"), CATCH_ICON, "100%", _on_catch_input)
		_catch_style = catch_slot.get_theme_stylebox("panel")
		_catch_icon = catch_slot.get_child(0).get_child(0)
		_catch_label = catch_slot.get_child(0).get_child(1)
		add_child(catch_slot)
		_apply_catch()
	if DebugSettings.win_button_enabled():
		add_child(_slot(tr("BATTLE_DEBUG_WIN_TOOLTIP"), WIN_ICON, "", func(button: int):
			if button == MOUSE_BUTTON_LEFT:
				win_pressed.emit()))
	if DebugSettings.compact_hand_button_enabled():
		var hand_slot := _slot("Prototyp: kompakte Kartenhand an/aus", HAND_ICON, "Hand", _on_hand_input)
		_hand_style = hand_slot.get_theme_stylebox("panel")
		_hand_icon = hand_slot.get_child(0).get_child(0)
		_hand_label = hand_slot.get_child(0).get_child(1)
		add_child(hand_slot)
		_apply_hand()
	if DebugSettings.background_button_enabled():
		var background_slot := _slot("Debug: Kampf-Hintergrund (Linksklick weiter, Rechtsklick zurück)", null,
			BACKGROUNDS[0][0], _on_background_input)
		_background_label = background_slot.get_child(0).get_child(1)
		_background_label.add_theme_font_size_override("font_size", 18)
		add_child(background_slot)

func _on_background_input(button: int) -> void:
	var step := 1 if button == MOUSE_BUTTON_LEFT else -1 if button == MOUSE_BUTTON_RIGHT else 0
	if step == 0:
		return
	_background_index = posmod(_background_index + step, BACKGROUNDS.size())
	_background_label.text = BACKGROUNDS[_background_index][0]
	background_selected.emit(BACKGROUNDS[_background_index][1])

func _on_hand_input(button: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	DebugSettings.set_compact_hand_enabled(not DebugSettings.compact_hand_enabled())
	_apply_hand()
	compact_hand_toggled.emit(DebugSettings.compact_hand_enabled())

func _apply_hand() -> void:
	var on := DebugSettings.compact_hand_enabled()
	_hand_style.bg_color = BattleControls.BACKGROUND_ON if on else BattleControls.BACKGROUND
	_hand_icon.modulate = Color.WHITE if on else ICON_OFF
	_hand_label.add_theme_color_override("font_color", BattleControls.TEXT_COLOR if on else BattleControls.TEXT_OFF)

## Feld wie in BattleControls, mit Symbol (und kurzem Text) statt nur Text
func _slot(tooltip: String, icon: Texture2D, text: String, on_input: Callable) -> PanelContainer:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = SIZE
	var style := StyleBoxFlat.new()
	style.bg_color = BattleControls.BACKGROUND
	style.border_color = BattleControls.BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(BattleControls.PADDING)
	slot.add_theme_stylebox_override("panel", style)
	slot.tooltip_text = tooltip
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot.mouse_entered.connect(func(): style.border_color = BattleControls.BORDER_HOVER)
	slot.mouse_exited.connect(func(): style.border_color = BattleControls.BORDER)
	slot.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed:
			on_input.call(event.button_index)
			slot.accept_event())
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 2)
	row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(row)
	var texture := TextureRect.new()
	texture.texture = icon
	texture.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	texture.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	texture.custom_minimum_size = Vector2(SIZE.y - BattleControls.PADDING * 2, SIZE.y - BattleControls.PADDING * 2)
	texture.mouse_filter = Control.MOUSE_FILTER_IGNORE
	texture.visible = icon != null
	row.add_child(texture)
	var label := Label.new()
	label.text = text
	label.visible = text != ""
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 24)
	label.add_theme_color_override("font_color", BattleControls.TEXT_COLOR)
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	row.add_child(label)
	return slot

func _on_catch_input(button: int) -> void:
	if button != MOUSE_BUTTON_LEFT:
		return
	DebugSettings.sure_catch = not DebugSettings.sure_catch
	_apply_catch()
	# die angezeigte Fangchance über den Gegnern neu berechnen
	for mon: Monster in State.enemy_mons:
		Events.monster_status_changed.emit(mon)

## Eingeschaltet hell auf goldenem Grund, sonst abgedunkelt wie AUTO in BattleControls
func _apply_catch() -> void:
	var on := DebugSettings.sure_catch
	_catch_style.bg_color = BattleControls.BACKGROUND_ON if on else BattleControls.BACKGROUND
	_catch_icon.modulate = Color.WHITE if on else ICON_OFF
	_catch_label.add_theme_color_override("font_color", BattleControls.TEXT_COLOR if on else BattleControls.TEXT_OFF)
