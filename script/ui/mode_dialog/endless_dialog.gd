class_name EndlessDialog
extends InfoDialog

## Was ein Endlos-Run bringt (Ei-Auswahl: runder "?"-Knopf hinter dem Endlos-Haken). Statt Tooltip, damit es auch
## auf dem Handy lesbar ist. Abschnitte: Ablauf, Skins, was es nicht gibt, darunter der Bestwert.

const ACCENT := Color(0.55, 0.75, 0.95)
## Abschnitt -> Text (Übersetzungs-Keys)
const SECTIONS := [
	["ENDLESS_INFO_FLOW_TITLE", "ENDLESS_INFO_FLOW"],
	["ENDLESS_INFO_SKINS_TITLE", "ENDLESS_INFO_SKINS"],
	["ENDLESS_INFO_RULES_TITLE", "ENDLESS_INFO_RULES"],
]

static func open(host: Node) -> EndlessDialog:
	return InfoDialog.present(host, EndlessDialog.new())

func _accent() -> Color:
	return ACCENT

func _build(content: VBoxContainer) -> void:
	content.add_child(_title(tr("MODE_ENDLESS"), ACCENT))
	var list := _scroll_list(content)
	for section in SECTIONS:
		list.add_child(_section(tr(section[0])))
		var text := _note(tr(section[1]), IronPlate.TEXT_COLOR)
		text.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		text.modulate.a = 1.0
		list.add_child(text)
	if Endless.best() > 0:
		list.add_child(_note(tr("MODE_ENDLESS_BEST").format({"best": Endless.best()}), SkillDetailPopup.GOLD))

const HELP_ICON := preload("res://assets/ui/icons/help_round.svg")

## Runder Knopf mit Messing-"?" (Ei-Auswahl hinter dem Endlos-Haken), öffnet den Dialog.
## Aufgebaut wie die Checkbox davor (SettingsDialog.make_check): Pixel-Material, gleiche Größe.
static func make_button(host: Node, button_size: Vector2) -> Button:
	var button := RewardDialog.icon_button(HELP_ICON)
	button.custom_minimum_size = button_size
	button.size = button_size
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.add_theme_color_override("icon_hover_color", RewardDialog.BUTTON_HOVER_COLOR)
	button.add_theme_color_override("icon_hover_pressed_color", RewardDialog.BUTTON_HOVER_COLOR)
	button.pressed.connect(func(): EndlessDialog.open(host))
	return button
