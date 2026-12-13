class_name CreditsDialog
extends InfoDialog

## Startbildschirm: Credits (Musik und Engine), geöffnet über den Stern-Knopf über dem Feedback-Formular.
## Die Godot-Lizenz (MIT) muss mit Copyright-Vermerk im Spiel stehen, deshalb der volle Text.

const NAME_COLOR := Color(0.95, 0.92, 0.82)
const LICENSE_FONT_SIZE := 18

## Urheber, Werk(e), Lizenz, Link
const MUSIC := [
	["Benjamin Burnes", "Music Loop Bundle (Sketchbook)", "CC0", "tallbeard.itch.io/music-loop-bundle"],
	["LUShvalleySound", "Cursed Forest", "Royalty free", "lushvalleysound.itch.io/cursed-forest"],
]

func _build(content: VBoxContainer) -> void:
	content.add_child(_title(tr("CREDITS_TITLE"), SkillDetailPopup.GOLD))
	var list := _scroll_list(content)

	list.add_child(_section(tr("CREDITS_MUSIC")))
	for entry in MUSIC:
		list.add_child(_text(entry[0], NAME_COLOR, SECTION_FONT_SIZE - 4))
		list.add_child(_note("%s  ·  %s\n%s" % [entry[1], entry[2], entry[3]], NEUTRAL_COLOR))

	list.add_child(_section(tr("CREDITS_ENGINE")))
	list.add_child(_text("Godot Engine", NAME_COLOR, SECTION_FONT_SIZE - 4))
	list.add_child(_note(tr("CREDITS_GODOT_NOTE"), NEUTRAL_COLOR))
	var license := _note(Engine.get_license_text(), NEUTRAL_COLOR)
	license.add_theme_font_size_override("font_size", LICENSE_FONT_SIZE)
	license.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
	list.add_child(license)
