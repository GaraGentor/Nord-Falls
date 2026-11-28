class_name SettingsDialog
extends InfoDialog

## Einstellungen (GameSettings, Tutorial starten) als Dialog, erreichbar über das Zahnrad im Startbildschirm und im Header der Karte.
## Fährt von unten herein. Neue Einstellungen kommen als weitere Abschnitte in _build.

const GEAR_ICON := preload("res://assets/ui/icons/gear.svg")
const CHECK_ON_ICON := preload("res://assets/ui/icons/check_go.svg")
const CHECK_OFF_ICON := preload("res://assets/ui/icons/check_empty.svg")
const OPTION_WIDTH := 170
const CAPTION_WIDTH := 200
const CHECK_SIZE := Vector2(40, 40)
const SLIDE_DISTANCE := 160.0
## nicht gewählte Option abgedunkelt, wie die Schalter im Debug-Menü
const UNPICKED_COLOR := Color(0.65, 0.65, 0.65)

## Wählbare Option -> Wert, den sie setzt (für das Hervorheben der aktiven)
var _window_buttons := {}

## Zahnrad-Button mit Eisenplatte, öffnet den Dialog über host.
## Das Zahnrad selbst hat "Lebende Pixel" wie die anderen Symbol-Knöpfe (RewardDialog.icon_button).
static func make_button(host: Node) -> Button:
	var button := Button.new()
	button.tooltip_text = "SETTINGS_TITLE"
	button.icon = GEAR_ICON
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.expand_icon = true
	button.focus_mode = Control.FOCUS_NONE
	button.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	button.material = RewardDialog.ICON_BUTTON_MATERIAL
	RewardDialog.clear_button_styles(button, StyleBoxEmpty.new())
	button.add_theme_color_override("icon_hover_color", RewardDialog.BUTTON_HOVER_COLOR)
	button.add_theme_color_override("icon_hover_pressed_color", RewardDialog.BUTTON_HOVER_COLOR)
	IronPlate.back(button)
	button.pressed.connect(func(): InfoDialog.present(host, SettingsDialog.new()))
	return button

## Checkbox im Pixel-Look: Eisenplatte, angehakt mit grünem Haken (wie der Los-Knopf im Konfigurator),
## mit "Lebenden Pixeln" wie die anderen Symbol-Knöpfe. Ein Klick auf die Beschriftung daneben schaltet mit.
static func make_check(text: String, on: bool, on_toggled: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 12)
	var check := RewardDialog.icon_button(CHECK_ON_ICON if on else CHECK_OFF_ICON)
	check.toggle_mode = true
	check.button_pressed = on
	check.custom_minimum_size = CHECK_SIZE
	check.size = CHECK_SIZE
	check.focus_mode = Control.FOCUS_NONE
	check.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	check.toggled.connect(func(pressed: bool):
		check.icon = CHECK_ON_ICON if pressed else CHECK_OFF_ICON
		on_toggled.call(pressed))
	row.add_child(check)
	var caption := Label.new()
	caption.text = text
	caption.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	caption.add_theme_font_size_override("font_size", ROW_FONT_SIZE)
	caption.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	caption.mouse_filter = Control.MOUSE_FILTER_STOP
	caption.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	caption.mouse_entered.connect(func(): caption.add_theme_color_override("font_color", SkillDetailPopup.GOLD))
	caption.mouse_exited.connect(func(): caption.add_theme_color_override("font_color", IronPlate.TEXT_COLOR))
	caption.gui_input.connect(func(event: InputEvent):
		if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
			check.button_pressed = not check.button_pressed)
	row.add_child(caption)
	return row

func _build(content: VBoxContainer) -> void:
	content.add_child(_title(tr("SETTINGS_TITLE"), SkillDetailPopup.GOLD))
	# Titel und Schließen-Button bleiben stehen, die Abschnitte dazwischen scrollen
	content = _scroll_list(content)
	content.add_child(_section(tr("SETTINGS_LANGUAGE")))
	content.add_child(language_row(_switch_language))
	content.add_child(_section(tr("SETTINGS_DISPLAY")))
	if GameSettings.has_window_mode():
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 10)
		var caption := _text(tr("SETTINGS_WINDOW_MODE"), IronPlate.TEXT_COLOR, ROW_FONT_SIZE)
		caption.custom_minimum_size.x = CAPTION_WIDTH
		caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_LEFT
		row.add_child(caption)
		row.add_child(_option_button(tr("SETTINGS_WINDOWED"), false))
		row.add_child(_option_button(tr("SETTINGS_FULLSCREEN"), true))
		content.add_child(row)
		content.add_child(_note(tr("SETTINGS_FULLSCREEN_HINT"), IronPlate.TEXT_COLOR))
		GameSettings.changed.connect(_refresh)
		_refresh()
	var effects_check := make_check(tr("SETTINGS_CARD_EFFECTS"), GameSettings.card_effects, GameSettings.set_card_effects)
	effects_check.size_flags_horizontal = SIZE_SHRINK_BEGIN
	content.add_child(effects_check)
	content.add_child(_note(tr("SETTINGS_CARD_EFFECTS_HINT"), IronPlate.TEXT_COLOR))
	var watermark_check := make_check(tr("SETTINGS_CARD_WATERMARK"), GameSettings.card_watermark, GameSettings.set_card_watermark)
	watermark_check.size_flags_horizontal = SIZE_SHRINK_BEGIN
	content.add_child(watermark_check)
	content.add_child(_note(tr("SETTINGS_CARD_WATERMARK_HINT"), IronPlate.TEXT_COLOR))
	content.add_child(_section(tr("SETTINGS_GAMEPLAY")))
	# Hard Mode: ohne die Relikte des Easy Mode, der sonst immer gilt (GameSettings.hard_mode)
	_add_check(content, "SETTINGS_HARD_MODE", GameSettings.hard_mode, GameSettings.set_hard_mode)
	# Test-Schalter nur in Debug-Builds, im fertigen Spiel bleiben sie aus (GameSettings.has_test_settings)
	if GameSettings.has_test_settings():
		_add_check(content, "SETTINGS_ENEMY_LOANS", GameSettings.enemy_loans, GameSettings.set_enemy_loans)
		_add_check(content, "SETTINGS_DORMANT_SKILLS", GameSettings.dormant_skills, GameSettings.set_dormant_skills)
		_add_check(content, "SETTINGS_FLYING_CARPET", GameSettings.flying_carpet, GameSettings.set_flying_carpet)
		_add_check(content, "SETTINGS_RETRY_BATTLE", GameSettings.retry_battle, GameSettings.set_retry_battle)
	content.add_child(_section(tr("SETTINGS_TUTORIAL")))
	# nur in der Ei-Auswahl, nie mitten in einem Lauf (Tutorial.can_start)
	var can_start := Tutorial.can_start()
	var tutorial_button := RewardDialog.plate_button(tr("SETTINGS_TUTORIAL_START"))
	tutorial_button.add_theme_font_size_override("font_size", ROW_FONT_SIZE)
	tutorial_button.size_flags_horizontal = SIZE_SHRINK_BEGIN
	tutorial_button.focus_mode = FOCUS_NONE
	tutorial_button.disabled = not can_start
	tutorial_button.modulate = Color.WHITE if can_start else UNPICKED_COLOR
	tutorial_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND if can_start else CURSOR_ARROW
	tutorial_button.pressed.connect(_on_tutorial_start_pressed)
	# daneben das Story-Intro vom ersten Spielstart nochmal ansehen, geht überall
	var buttons := HBoxContainer.new()
	buttons.add_theme_constant_override("separation", 10)
	buttons.add_child(tutorial_button)
	var intro_button := RewardDialog.plate_button(tr("SETTINGS_INTRO_WATCH"))
	intro_button.add_theme_font_size_override("font_size", ROW_FONT_SIZE)
	intro_button.focus_mode = FOCUS_NONE
	intro_button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	intro_button.pressed.connect(_on_intro_pressed)
	buttons.add_child(intro_button)
	content.add_child(buttons)
	var hint := "SETTINGS_TUTORIAL_HINT"
	if Tutorial.run_active:
		hint = "SETTINGS_TUTORIAL_RUNNING"
	elif not can_start:
		hint = "SETTINGS_TUTORIAL_LOCKED"
	content.add_child(_note(tr(hint), IronPlate.TEXT_COLOR))

## Sprache: je Sprache ein Knopf mit Flagge und ihrem Namen in der eigenen Sprache, die aktive hell mit goldener
## Schrift. on_pick bekommt die gewählte Sprache. Auch in der Startabfrage des Tutorials (ChoiceDialog with_language).
static func language_row(on_pick: Callable) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var buttons := {}
	for locale: String in GameSettings.LANGUAGES:
		var button := RewardDialog.plate_button(GameSettings.LANGUAGES[locale])
		button.add_theme_font_size_override("font_size", ROW_FONT_SIZE)
		button.custom_minimum_size.x = OPTION_WIDTH
		button.focus_mode = FOCUS_NONE
		button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
		button.icon = LanguageFlag.texture(locale)
		button.add_theme_constant_override("h_separation", 10)
		buttons[locale] = button
		row.add_child(button)
	var refresh := func():
		var current := TranslationServer.get_locale().substr(0, 2)
		for locale: String in buttons:
			var active := locale == current
			buttons[locale].modulate = Color.WHITE if active else UNPICKED_COLOR
			buttons[locale].add_theme_color_override("font_color", SkillDetailPopup.GOLD if active else IronPlate.TEXT_COLOR)
	for locale: String in buttons:
		buttons[locale].pressed.connect(func():
			on_pick.call(locale)
			refresh.call())
	refresh.call()
	return row

## Checkbox mit Erklärung darunter; key ist der Übersetzungsschlüssel, der Hinweis steht unter key + "_HINT"
func _add_check(content: VBoxContainer, key: String, on: bool, on_toggled: Callable) -> void:
	var check := make_check(tr(key), on, on_toggled)
	check.size_flags_horizontal = SIZE_SHRINK_BEGIN
	content.add_child(check)
	content.add_child(_note(tr(key + "_HINT"), IronPlate.TEXT_COLOR))

## Nach dem Umschalten lädt die Szene neu, damit alles in der neuen Sprache steht
func _switch_language(locale: String) -> void:
	if locale == TranslationServer.get_locale().substr(0, 2):
		return
	GameSettings.set_language(locale)
	# vieles ist beim Aufbau schon übersetzt: Szene neu laden (Startbildschirm bzw. Karte, wie nach jedem Kampf)
	get_tree().reload_current_scene.call_deferred()

func _option_button(text: String, fullscreen: bool) -> Button:
	var button := RewardDialog.plate_button(text)
	button.add_theme_font_size_override("font_size", ROW_FONT_SIZE)
	button.custom_minimum_size.x = OPTION_WIDTH
	button.focus_mode = FOCUS_NONE
	button.mouse_default_cursor_shape = CURSOR_POINTING_HAND
	button.pressed.connect(GameSettings.set_fullscreen.bind(fullscreen))
	_window_buttons[button] = fullscreen
	return button

## Aktive Option hell mit goldener Schrift, die andere abgedunkelt
func _refresh() -> void:
	for button: Button in _window_buttons:
		var active: bool = _window_buttons[button] == GameSettings.fullscreen
		button.modulate = Color.WHITE if active else UNPICKED_COLOR
		button.add_theme_color_override("font_color", SkillDetailPopup.GOLD if active else IronPlate.TEXT_COLOR)

## Es geht sofort los: der Dialog schließt sich, die Ei-Auswahl startet neu im Tutorial-Modus
func _on_tutorial_start_pressed() -> void:
	if not Tutorial.can_start():
		return
	close()
	Tutorial.start_run()

## Dialog zu, das Intro läuft als Ebene über der aktuellen Szene (StoryIntro.play_over)
func _on_intro_pressed() -> void:
	var host := get_tree().current_scene
	close()
	StoryIntro.play_over(host)

func _exit_tree() -> void:
	if GameSettings.changed.is_connected(_refresh):
		GameSettings.changed.disconnect(_refresh)

## Panel fährt von unten hoch
func _animate_in() -> void:
	# Ziel aus der Mindestgröße: die scrollbare Liste ist gerade erst auf Fensterhöhe geschrumpft (_fit_scroll),
	# der CenterContainer hat das Panel womöglich noch nicht neu ausgerichtet
	_fit_scroll()
	var target_y := (size.y - _panel.get_combined_minimum_size().y) / 2
	_panel.position.y = target_y + SLIDE_DISTANCE
	_panel.modulate.a = 0
	var tween := create_tween().set_parallel()
	tween.tween_property(_panel, "position:y", target_y, 0.35).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	tween.tween_property(_panel, "modulate:a", 1.0, 0.2)
