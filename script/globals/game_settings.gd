extends Node

## Einstellungen des Spielers, gespeichert in user://settings.cfg (getrennt vom Spielstand, siehe SaveManager).
## Fenstermodus gibt es nur auf dem PC, auf dem Handy läuft das Spiel immer im Vollbild.
## Außerdem: F11 und Alt+Enter schalten das Vollbild um, und pixel_scale hält die Pixel-Shader bei jeder
## Fenstergröße so grob wie in der Grundauflösung (Stretch-Modus canvas_items, siehe living_pixels.gdshader).

signal changed

const PATH := "user://settings.cfg"

var fullscreen := false
## Rand-Effekte der Skill-Karten (Flammen, Wellen, Funken, Tropfen; SkillCardPaper)
var card_effects := true
## großes Art-Symbol als Wasserzeichen auf den Skill-Karten (SkillCardPaper)
var card_watermark := true
## Hard Mode aus (Standard) = Easy Mode: die Relikte aus Relics.EASY_MODE_RELICS (alle Werte, Fähigkeiten und HP der Gegner)
## gelten in jedem Run als gesammelt und werden deshalb nirgends mehr angeboten. Im Hard Mode muss man sie finden.
var hard_mode := false
var easy_mode: bool:
	get:
		return not hard_mode
## Das Relikt Relics.CARPET_RELIC (jede Lane der nächsten Reihe) gilt in jedem Run als gesammelt. Es ist für normale
## Runs zu stark und kommt deshalb nur noch über diese Einstellung ins Spiel (Relics.SETTINGS_ONLY_RELICS).
var flying_carpet := false
## Kampf wiederholen: nach einer Niederlage bietet der End-Screen an, den letzten Kampf neu zu starten (BattleRetry)
var retry_battle := false
## Schlummernde Skills: jeder Skill ist schon mit einem seiner Elemente abgeschwächt einsetzbar (Skills.may_slumber).
## Aus: nur mitgenommene Ei-Attacken schlummern, alle anderen brauchen alle ihre Elemente.
var dormant_skills := false
## Zum Testen: Gegner nutzen die Element-Leihgabe (ElementLoan, battle.gd _plan_loans). Aus: nur der Spieler leiht.
var enemy_loans := false
## Kampf-Geschwindigkeit (Index in BattleControls.SPEEDS) und Auto-Zugende, bleiben über Neustarts erhalten
var battle_speed_index := 0
var battle_auto_end := false
## Ton aus: schaltet den Master-Bus stumm, also Musik und alle Geräusche (Music, SoundButton)
var sound_muted := false
## Sprache ("de", "en"); leer = Sprache des Systems (Godot wählt sie beim Start selbst)
var language := ""
## Wählbare Sprachen -> ihr Name in der eigenen Sprache (Einstellungen, LanguageFlag)
const LANGUAGES := {"de": "Deutsch", "en": "English"}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	_load()
	_apply_language()
	_apply_sound()
	_apply_window_mode()
	get_tree().root.size_changed.connect(_update_pixel_scale)
	_update_pixel_scale()

## Fenster/Vollbild nur auf dem PC (Windows, Linux, macOS), nicht auf Handy oder im Browser
func has_window_mode() -> bool:
	return OS.has_feature("pc")

## Test-Schalter (Fliegender Teppich, Kampf wiederholen, Schlummernde Skills, Gegner leihen Elemente) gibt es nur in
## Debug-Builds: im fertigen Spiel stehen sie nicht in den Einstellungen und bleiben aus
func has_test_settings() -> bool:
	return OS.is_debug_build()

func set_fullscreen(on: bool) -> void:
	if fullscreen == on:
		return
	fullscreen = on
	_apply_window_mode()
	_save()
	changed.emit()

func set_card_effects(on: bool) -> void:
	if card_effects == on:
		return
	card_effects = on
	_save()
	changed.emit()

func set_card_watermark(on: bool) -> void:
	if card_watermark == on:
		return
	card_watermark = on
	_save()
	changed.emit()

func set_hard_mode(on: bool) -> void:
	if hard_mode == on:
		return
	hard_mode = on
	_save()
	changed.emit()
	Relics.relics_changed.emit()

func set_flying_carpet(on: bool) -> void:
	if flying_carpet == on:
		return
	flying_carpet = on
	_save()
	changed.emit()
	Relics.relics_changed.emit()

func set_retry_battle(on: bool) -> void:
	if retry_battle == on:
		return
	retry_battle = on
	_save()
	changed.emit()

func set_dormant_skills(on: bool) -> void:
	if dormant_skills == on:
		return
	dormant_skills = on
	_save()
	changed.emit()

func set_enemy_loans(on: bool) -> void:
	if enemy_loans == on:
		return
	enemy_loans = on
	_save()
	changed.emit()

func set_battle_speed_index(index: int) -> void:
	if battle_speed_index == index:
		return
	battle_speed_index = index
	_save()

func set_battle_auto_end(on: bool) -> void:
	if battle_auto_end == on:
		return
	battle_auto_end = on
	_save()

func set_sound_muted(on: bool) -> void:
	if sound_muted == on:
		return
	sound_muted = on
	_apply_sound()
	_save()
	changed.emit()

func toggle_sound() -> void:
	set_sound_muted(not sound_muted)

func _apply_sound() -> void:
	AudioServer.set_bus_mute(0, sound_muted)

func set_language(locale: String) -> void:
	if language == locale:
		return
	language = locale
	_apply_language()
	_save()
	changed.emit()

func _apply_language() -> void:
	if language != "":
		TranslationServer.set_locale(language)

func toggle_fullscreen() -> void:
	set_fullscreen(not fullscreen)

func _input(event: InputEvent) -> void:
	if not has_window_mode() or not event is InputEventKey or not event.pressed or event.echo:
		return
	if event.keycode == KEY_F11 or (event.keycode == KEY_ENTER and event.alt_pressed):
		toggle_fullscreen()
		get_viewport().set_input_as_handled()

func _apply_window_mode() -> void:
	if not has_window_mode():
		return
	var mode := DisplayServer.WINDOW_MODE_FULLSCREEN if fullscreen else DisplayServer.WINDOW_MODE_WINDOWED
	if DisplayServer.window_get_mode() != mode:
		DisplayServer.window_set_mode(mode)

## Bildschirmpixel pro Spielpixel: wie stark das 1280x720-Layout gerade vergrößert ist
func _update_pixel_scale() -> void:
	var base := Vector2(ProjectSettings.get_setting("display/window/size/viewport_width"),
		ProjectSettings.get_setting("display/window/size/viewport_height"))
	var window := Vector2(get_tree().root.size)
	var scale := minf(window.x / base.x, window.y / base.y)
	RenderingServer.global_shader_parameter_set(&"pixel_scale", maxf(scale, 0.01))

func _load() -> void:
	var config := ConfigFile.new()
	if config.load(PATH) != OK:
		return
	fullscreen = config.get_value("display", "fullscreen", false)
	card_effects = config.get_value("display", "card_effects", true)
	card_watermark = config.get_value("display", "card_watermark", true)
	hard_mode = config.get_value("gameplay", "hard_mode", false)
	# Test-Schalter: fertige Builds ignorieren sie und lassen sie aus (has_test_settings)
	if has_test_settings():
		flying_carpet = config.get_value("gameplay", "flying_carpet", false)
		retry_battle = config.get_value("gameplay", "retry_battle", false)
		dormant_skills = config.get_value("gameplay", "dormant_skills", false)
		enemy_loans = config.get_value("gameplay", "enemy_loans", false)
	battle_speed_index = config.get_value("battle", "speed_index", 0)
	battle_auto_end = config.get_value("battle", "auto_end", false)
	language = config.get_value("display", "language", "")
	sound_muted = config.get_value("audio", "muted", false)

func _save() -> void:
	var config := ConfigFile.new()
	config.set_value("display", "fullscreen", fullscreen)
	config.set_value("display", "card_effects", card_effects)
	config.set_value("display", "card_watermark", card_watermark)
	config.set_value("gameplay", "hard_mode", hard_mode)
	config.set_value("gameplay", "flying_carpet", flying_carpet)
	config.set_value("gameplay", "retry_battle", retry_battle)
	config.set_value("gameplay", "dormant_skills", dormant_skills)
	config.set_value("gameplay", "enemy_loans", enemy_loans)
	config.set_value("battle", "speed_index", battle_speed_index)
	config.set_value("battle", "auto_end", battle_auto_end)
	config.set_value("display", "language", language)
	config.set_value("audio", "muted", sound_muted)
	config.save(PATH)
