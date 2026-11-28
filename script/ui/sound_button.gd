class_name SoundButton
extends RefCounted

## Ton an/aus (GameSettings.sound_muted): Kopfhörer, beim Ausschalten durchgestrichen.
## make(): Symbol-Knopf auf Eisenplatte wie das Zahnrad (Ei-Auswahl, Karte, Startabfrage).
## make_battle_slot(): Feld im Stil von BattleControls für die untere Leiste im Kampf.
## Alle Knöpfe folgen GameSettings.changed, so stimmen sie überall, egal wo umgeschaltet wurde.

const ON_ICON := preload("res://assets/ui/icons/headphones.svg")
const OFF_ICON := preload("res://assets/ui/icons/headphones_off.svg")
const BATTLE_ICON_SIZE := Vector2(36, 36)

static func icon() -> Texture2D:
	return OFF_ICON if GameSettings.sound_muted else ON_ICON

static func tooltip() -> String:
	return "SOUND_ON_TOOLTIP" if GameSettings.sound_muted else "SOUND_OFF_TOOLTIP"

static func make() -> Button:
	var button := Button.new()
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.material = RewardDialog.ICON_BUTTON_MATERIAL
	RewardDialog.clear_button_styles(button, StyleBoxEmpty.new())
	button.add_theme_color_override("icon_hover_color", RewardDialog.BUTTON_HOVER_COLOR)
	button.add_theme_color_override("icon_hover_pressed_color", RewardDialog.BUTTON_HOVER_COLOR)
	IronPlate.back(button)
	button.pressed.connect(GameSettings.toggle_sound)
	var refresh := func():
		button.icon = icon()
		button.tooltip_text = tooltip()
	_follow(button, refresh)
	return button

static func make_battle_slot() -> PanelContainer:
	var slot := PanelContainer.new()
	slot.custom_minimum_size = Vector2(BattleControls.SIZE.y + 10, BattleControls.SIZE.y * 2 + 6)
	var style := StyleBoxFlat.new()
	style.bg_color = BattleControls.BACKGROUND
	style.border_color = BattleControls.BORDER
	style.set_border_width_all(2)
	style.set_corner_radius_all(6)
	style.set_content_margin_all(BattleControls.PADDING)
	slot.add_theme_stylebox_override("panel", style)
	slot.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	slot.mouse_entered.connect(func(): style.border_color = BattleControls.BORDER_HOVER)
	slot.mouse_exited.connect(func(): style.border_color = BattleControls.BORDER)
	slot.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT and event.pressed:
			slot.accept_event()
			GameSettings.toggle_sound())
	var art := TextureRect.new()
	art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	art.custom_minimum_size = BATTLE_ICON_SIZE
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	slot.add_child(art)
	var refresh := func():
		art.texture = icon()
		slot.tooltip_text = tooltip()
	_follow(slot, refresh)
	return slot

## refresh jetzt und bei jeder Änderung der Einstellungen, solange control lebt
static func _follow(control: Control, refresh: Callable) -> void:
	refresh.call()
	GameSettings.changed.connect(refresh)
	control.tree_exiting.connect(func():
		if GameSettings.changed.is_connected(refresh):
			GameSettings.changed.disconnect(refresh))
	control.tree_entered.connect(func():
		if not GameSettings.changed.is_connected(refresh):
			GameSettings.changed.connect(refresh))
