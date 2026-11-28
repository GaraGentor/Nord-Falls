class_name StartSetupDialog
extends InfoDialog

## Allererster Spielstart, nach dem Lade-Intro und vor dem Story-Intro: Sprache und Ton an/aus wählen,
## damit schon die Geschichte in der richtigen Sprache (und ggf. ohne Ton) läuft. Weiter geht es nur über den Knopf.
## Titel und Knopf bekommen Übersetzungsschlüssel und übersetzen sich beim Umschalten selbst neu.

signal confirmed

const BUTTON_MIN_WIDTH := 260.0

var _done := false

## Hängt den Dialog an host und liefert ihn zurück: await dialog.confirmed
static func show_on(host: Node) -> StartSetupDialog:
	return InfoDialog.present(host, StartSetupDialog.new())

func _has_close_button() -> bool:
	return false

func _build(content: VBoxContainer) -> void:
	content.add_child(_title("START_SETUP_TITLE", SkillDetailPopup.GOLD))
	var row := SettingsDialog.language_row(GameSettings.set_language)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	# daneben gleich Ton an/aus, so hoch wie die Sprachknöpfe
	var sound := SoundButton.make()
	sound.custom_minimum_size = Vector2(56, 56)
	sound.size_flags_vertical = SIZE_SHRINK_CENTER
	row.add_child(sound)
	content.add_child(row)
	var go := RewardDialog.plate_button("START_SETUP_GO")
	go.custom_minimum_size.x = BUTTON_MIN_WIDTH
	go.size_flags_horizontal = SIZE_SHRINK_CENTER
	go.focus_mode = FOCUS_NONE
	go.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	go.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	go.pressed.connect(_confirm)
	content.add_child(go)

func _confirm() -> void:
	if _done:
		return
	_done = true
	confirmed.emit()
	super.close()

## Klick daneben oder Esc schließen hier nicht, man muss bestätigen
func close() -> void:
	pass
