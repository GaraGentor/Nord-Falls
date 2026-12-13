extends RewardDialog

## Debug-Menü der Karte (nur in Debug-Builds, siehe world_map.gd add_debug_button): öffnet mit dem
## aktuellen Team jeden Ort des Spiels, unabhängig von der Position auf der Karte. Die Orte laufen über
## ihre normalen Abläufe, Fortschritt zählt also wie im echten Spiel. Texte nur auf Deutsch, Spieler sehen sie nie.

const ACCENT := Color(0.85, 0.3, 0.3)
const COLUMNS := 6
const BUTTON_SIZE := Vector2(170, 44)
const BUTTON_FONT_SIZE := 24
const HEADER_FONT_SIZE := 24
const MON_COLUMNS := 8
const MON_BUTTON_SIZE := Vector2(130, 120)
const MON_ICON_SIZE := 72
## Höhe der Monster-Liste im Judgement (drei Reihen), passt samt Titel, Haken und Buttons in die 720 px hohe Ansicht
const PICKER_LIST_HEIGHT := 400
## Höhe der Monster-Liste bei den Ei-Attacken (zwei Reihen), darunter brauchen die Attacken der Art Platz
const EGG_LIST_HEIGHT := 260
const PREVIEW_COLUMNS := 5
const PREVIEW_IMAGE_SIZE := Vector2(210, 210)
## Höhe der Vorschau-Liste, zeigt zwei Reihen und passt samt Titel und Buttons in die 720 px hohe Ansicht
const PREVIEW_LIST_HEIGHT := 480
## Höhe der scrollbaren Liste im Hauptmenü, passt samt Titel und Schließen-Button in die 720 px hohe Ansicht
const MAIN_LIST_HEIGHT := 480
const UNPICKED_COLOR := Color(0.65, 0.65, 0.65)
const EGG_LABEL_WIDTH := 170
const EGG_BUTTON_SIZE := Vector2(300, 44)
const STAT_NAMES := {"hp": "LP", "atk": "Angriff", "def": "Verteidigung", "s_atk": "Sp. Angriff", "speed": "Initiative"}
const STAT_VALUE_WIDTH := 70
const STAT_STEP_SIZE := Vector2(60, 40)
const STATS_EXAMPLE_BST := 200
const RELIC_ICON_SIZE := Vector2(44, 44)
const RELIC_NAME_WIDTH := 200
const RELIC_DESC_WIDTH := 420
## Höhe der Relikt-Liste, passt samt Titel und Buttons in die 720 px hohe Ansicht
const RELIC_LIST_HEIGHT := 480
const DEBUG_ESSENCE := 500
const DEBUG_SHARDS := 5
const DEBUG_KEYS := 5
## So viel Edelstein-Bonus trägt das gefallene Test-Monster, damit Edelsteine vererbt werden können
const FALLEN_GEM_BONUS := 20
## Mit so vielen K.O.s startet der Level-Up-Bildschirm (2 K.O.s = +1 Stufe)
const LEVEL_UP_KILLS := 2
## So viele Gegner-Slots hat der Kampf (battle.tscn)
const MAX_ENEMIES := 3
## Trophäen-Zähler der Boss-Ausstattung
const TROPHY_COLUMNS := 3
const TROPHY_LABEL_WIDTH := 170
const TROPHY_VALUE_WIDTH := 50
const TROPHY_STEP_SIZE := Vector2(50, 40)
## Endboss-Test: Teamgröße, Startstufe (Ende des letzten Bioms) und kompakte Trophäen-Zähler
const FINAL_TEST_TEAM := 2
const FINAL_TEST_DEFAULT_LEVEL := 35
const FINAL_TEST_LIST_HEIGHT := 250
const FINAL_STAT_SHORT := {"hp": "LP", "atk": "ANG", "def": "VER", "s_atk": "SP.ANG", "speed": "INI"}
const FINAL_STAT_LABEL_WIDTH := 64
const FINAL_STEP_SIZE := Vector2(40, 36)
## Endboss-Test: Höhe der ganzen Seite zum Scrollen (die Buttons bleiben darunter stehen) und der Fähigkeiten-Liste
const FINAL_PAGE_HEIGHT := 480
const FINAL_SKILL_LIST_HEIGHT := 220
const FINAL_SKILL_BUTTON_SIZE := Vector2(200, 40)
## Gegnerzahl-Seite: Höhe des scrollbaren Bereichs (Gegnerzahl und Boss-Ausstattung), ZURÜCK bleibt darunter
const FIGHT_LIST_HEIGHT := 480

const BATTLE_PATH := "res://script/scenes/battle/battle.tscn"
const JUDGEMENT_PATH := "res://script/scenes/judgment/judgement.tscn"
const LEVEL_UP_PATH := "res://script/scenes/level_up/level_up.tscn"
const RUN_END_PATH := "res://script/scenes/run_end/run_end.tscn"
const WORLD_MAP_PATH := "res://script/scenes/world_map/world_map.tscn"
const SELECTION_PATH := "res://script/scenes/selection/selection.tscn"
const RELIC_REWARD_SCENE := preload("res://script/scenes/relic_reward/relic_reward.tscn")

## Die Karte (world_map.gd), über die die Felder geöffnet werden
var map: Control

var _main: VBoxContainer
var _fight_page: VBoxContainer
## Startet den Kampf, für den gerade die Gegnerzahl gewählt wird
var _fight_start: Callable
## Boss-Ausstattung auf der Gegnerzahl-Seite, nur bei Boss-Kämpfen sichtbar
var _boss_options: VBoxContainer
var _boss_relic_picks: Array = []
var _trophy_mode_button: Button
var _trophy_custom := false
## Stat-Key -> Anzahl Trophäen dieser Art pro Boss
var _trophy_counts := {}
var _trophy_labels := {}
var _picker: VBoxContainer
## Arten, die im Judgement als Fänge bereitliegen
var _picked: Array[String] = []
var _fallen_check: CheckBox
var _start_button: Button
var _rotten_eggs_button: Button
var _egg_page: VBoxContainer
var _egg_rows: VBoxContainer
## Art, deren Ei-Attacken gerade angezeigt werden
var _egg_species: String
var _stats_page: VBoxContainer
var _stats_summary: Label
## Wert -> Label mit dem reservierten Anteil
var _stat_values := {}
## Wert -> Label mit dem Wachstum pro Stufe ("all" = Zeile für alle Werte)
var _growth_value: Label
var _damage_page: VBoxContainer
## Einstellungs-Key -> Label mit dem Wert
var _damage_values := {}
var _damage_summary: Label
## Tabellen der Live-Simulation
var _damage_sim: Label
var _trophy_page: VBoxContainer
## Biom-Tiefe -> Label mit dem Trophäen-Bonus
var _trophy_bonus_values := {}
var _relic_page: VBoxContainer
var _relic_rows: VBoxContainer
var _preview_page: VBoxContainer
## Art -> Bild in der Vorschau
var _preview_images := {}
var _preview_back := false
var _preview_view_button: Button
## Vorschau im Skin statt im Original (SKINS: AN/AUS)
var _preview_skin := false
var _preview_skin_view_button: Button
## Art -> Knopf "SKIN: BESITZT / GESPERRT" (nur Arten mit Skin)
var _preview_skin_buttons := {}
const PREVIEW_SKIN_FONT_SIZE := 18
var _vfx_page: VBoxContainer
## Monster auf der VFX-Seite, an dem die Effekte abgespielt werden
var _vfx_target: TextureRect
var _vfx_back := false
var _vfx_view_button: Button
## Sicherheitsabfrage vor dem Löschen des Spielstands
var _reset_page: VBoxContainer
## Endboss-Test: eigenes Zweier-Team gegen den Endboss
var _final_test_page: VBoxContainer
## gewählte Arten, höchstens FINAL_TEST_TEAM, die älteste fliegt beim Wählen einer weiteren raus
var _final_picks: Array[String] = []
var _final_buttons := {}
var _final_level := FINAL_TEST_DEFAULT_LEVEL
var _final_level_label: Label
var _final_chaos: Button
## pro Team-Platz: Stat-Key -> Anzahl Trophäen
var _final_trophies: Array = []
## pro Team-Platz: Stat-Key -> Label, dazu die Überschrift mit dem Namen der Art
var _final_trophy_labels: Array = []
var _final_slot_labels: Array[Label] = []
var _final_start: Button
## Boss-Relikte des Endboss-Kampfs (leer = wie im Spiel, zufällig aus dem Endboss-Pool)
var _final_boss_relic_picks: Array = []
## eigene Relikte für den Test, ersetzen beim Start die gesammelten (vorbelegt mit den aktuellen)
var _final_relic_picks: Array = []
## pro Team-Platz: Namen der gewählten Fähigkeiten, höchstens Skills.MAX_SKILLS (leer = zufälliges Deck)
var _final_skill_picks: Array = []
## Team-Platz, dessen Fähigkeiten gerade gewählt werden
var _final_skill_slot := 0
var _final_skill_slot_buttons: Array[Button] = []
## Skill-Name -> Schalter
var _final_skill_buttons := {}

func _ready() -> void:
	set_accent(ACCENT)
	set_title("DEBUG")
	# keine Preise und Ziele, nur Buttons
	_columns.visible = false
	_build_main()
	_build_fight_page()
	_build_picker()
	_build_egg_page()
	_build_stats_page()
	_build_damage_page()
	_build_trophy_page()
	_build_relic_page()
	_build_preview_page()
	_build_vfx_page()
	_build_reset_page()
	_build_final_test_page()
	_build_last_will_page()
	_show_page(_main)

func _build_main() -> void:
	_main = VBoxContainer.new()
	_main.add_theme_constant_override("separation", 8)
	add_footer(_main)

	# alle Bereiche in einer Liste zum Scrollen, der Schließen-Button bleibt darunter stehen
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = MAIN_LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_main.add_child(scroll)
	DragScroll.attach(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	var is_last_biome: bool = Map.is_last_biome()
	_add_section(list, "Kämpfe", [
		[tr(Map.type_label(Map.PATH_TYPE.COMBAT)) + " ...", _open_fight_page.bind(_change_scene.bind(BATTLE_PATH))],
		["BOSS-FELD ...", _open_fight_page.bind(_start_map_boss, true)],
		["ENDBOSS ..." if is_last_biome else "BIOM-BOSS ...", _open_fight_page.bind(map.start_biome_boss, true)],
		["ENDBOSS-TEST ...", func(): _show_page(_final_test_page)],
	])
	# Knöpfe oben rechts im Kampf (BattleDebugButtons), gespeichert wie die Balancing-Werte
	var cheats := _add_section(list, "Kampf-Cheats (Knöpfe oben rechts im Kampf)", [])
	cheats.add_child(_make_setting_toggle("SOFORTSIEG", DebugSettings.win_button_enabled(),
		DebugSettings.set_win_button_enabled, "Knopf im Kampf: ein Klick besiegt alle Gegner"))
	cheats.add_child(_make_setting_toggle("FANG 100 %", DebugSettings.catch_button_enabled(),
		DebugSettings.set_catch_button_enabled, "Knopf im Kampf: schaltet die Fangchance auf 100 % und wieder zurück"))
	cheats.add_child(_make_setting_toggle("KOMPAKTE HAND", DebugSettings.compact_hand_button_enabled(),
		DebugSettings.set_compact_hand_button_enabled,
		"Prototyp: Knopf im Kampf schaltet die Kartenhand um (kompakte Karten im Fächer, Mouse-over/Antippen hebt an und zeigt die ganze Karte)"))
	cheats.add_child(_make_setting_toggle("HINTERGRUND", DebugSettings.background_button_enabled(),
		DebugSettings.set_background_button_enabled,
		"Knopf im Kampf: Linksklick schaltet den Hintergrund weiter (Biom und alle 15 Biom-Hintergründe), Rechtsklick zurück"))
	var walk := _add_section(list, "Karte", [])
	walk.add_child(_make_setting_toggle("JEDES FELD", DebugSettings.free_walk_enabled(),
		func(on: bool):
			DebugSettings.set_free_walk_enabled(on)
			map.refresh_walkable_nodes(),
		"Jedes Feld der Karte (und der Biom-Boss) lässt sich betreten, egal ob ein Weg dorthin führt"))
	walk.add_child(_make_setting_toggle("KÄMPFE ZEIGEN", DebugSettings.fight_preview_enabled(),
		func(on: bool):
			DebugSettings.set_fight_preview_enabled(on)
			map.refresh_debug_fight_info(),
		"Unter jedem Kampf- und Boss-Feld stehen die gewürfelten Gegner (Art, Stufe, Seltenheit). Klick auf einen Gegner zeigt seine Attacken"))
	walk.add_child(_make_setting_toggle("KARTE NEU", DebugSettings.reroll_button_enabled(),
		func(on: bool):
			DebugSettings.set_reroll_button_enabled(on)
			map.refresh_reroll_button(),
		"Knopf neben DEBUG: jeder Klick würfelt die Karte dieses Bioms samt Gegnern neu (Position zurück auf den Start)"))

	var fields := []
	for type in [Map.PATH_TYPE.CAMP, Map.PATH_TYPE.HUB, Map.PATH_TYPE.SHOP, Map.PATH_TYPE.TRAINER, Map.PATH_TYPE.JAILER, Map.PATH_TYPE.GEM, Map.PATH_TYPE.TREASURE]:
		fields.append([tr(Map.type_label(type)), _open_field.bind(type)])
	fields.append(["SCHATZ AUTOMATISCH", _collect_treasure])
	fields.append(["GLÜCKSRAD", _open_wheel])
	fields.append(["VOID", _open_void])
	fields.append(["AUSEINANDERSETZUNG", _open_confrontation])
	fields.append(["OP-TISCH", _open_event.bind(Map.EVENT_TYPE.OP_TABLE)])
	fields.append(["TELEPORTER", _open_event.bind(Map.EVENT_TYPE.TELEPORTER)])
	fields.append(["BUND DER MACHT", _open_event.bind(Map.EVENT_TYPE.ALLIANCE)])
	fields.append(["DER WECHSLER", _open_event.bind(Map.EVENT_TYPE.EXCHANGER)])
	fields.append(["SEELENSCHMIED", _open_event.bind(Map.EVENT_TYPE.SOUL_FORGE)])
	fields.append(["DREI TRUHEN", _open_event.bind(Map.EVENT_TYPE.THREE_CHESTS)])
	fields.append(["GEISTERFRIEDHOF", _open_event.bind(Map.EVENT_TYPE.GRAVEYARD)])
	fields.append(["WÜRFELSPIELER", _open_event.bind(Map.EVENT_TYPE.GAMBLER)])
	_add_section(list, "Felder", fields)

	_add_section(list, "Nach dem Kampf", [
		["JUDGEMENT ...", func(): _show_page(_picker)],
		["LETZTER WILLE ...", func(): _show_page(_last_will_page)],
		["LEVEL-UP", _open_level_up],
		["RELIC-AUSWAHL", _open_relic_reward],
		["FÄHIGKEITEN-AUSWAHL", _open_skill_reward],
		["RUN-ENDE SIEG", _end_run.bind(true)],
		["RUN-ENDE NIEDERL.", _end_run.bind(false)],
	])

	var biomes := []
	for depth in State.biome_path.size():
		biomes.append(["%d %s" % [depth + 1, tr(ColorMap.get_combo(State.biome_path[depth]).label)], _switch_biome.bind(depth)])
	_add_section(list, "Biom wechseln (neue Karte)", biomes)

	var extras := _add_section(list, "Ressourcen und nächster Run", [
		["+%d ESSENZ" % DEBUG_ESSENCE, _add_essence],
		["+%d BOSS TRÄNEN" % DEBUG_SHARDS, _add_shards],
		["+%d SCHLÜSSEL" % DEBUG_KEYS, _add_keys],
		["+1 GUTSCHEIN", _add_coupon],
	])
	_rotten_eggs_button = _make_button(_rotten_eggs_text(), _toggle_rotten_eggs)
	extras.add_child(_rotten_eggs_button)
	extras.add_child(_make_button("EI-ATTACKEN ...", func(): _show_page(_egg_page)))
	extras.add_child(_make_button("RELIKTE ...", func(): _show_page(_relic_page)))
	extras.add_child(_make_button("SPIELSTAND LÖSCHEN ...", func(): _show_page(_reset_page)))

	# ein Klick legt das Item direkt in die Tasche, Schriftfarbe = Seltenheit
	var item_grid := _add_section(list, "Items (Klick legt es in die Tasche)", [])
	for id in Items.ITEMS:
		var item := Items.make(id)
		var item_button := _make_button(Items.title(item).to_upper(), _add_item.bind(id))
		item_button.add_theme_color_override("font_color", Items.rarity_color(item))
		item_button.tooltip_text = Items.description(item)
		item_grid.add_child(item_button)

	var balancing := _add_section(list, "Optimierung & Balancing", [
		["WERTE-VERTEILUNG ...", func(): _show_page(_stats_page)],
		["SCHADENSFORMEL ...", func(): _show_page(_damage_page)],
		["TROPHÄEN-WERTE ...", func(): _show_page(_trophy_page)],
		["MONSTER-VORSCHAU ...", func(): _show_page(_preview_page)],
		["VFX-VORSCHAU ...", func(): _show_page(_vfx_page)],
		["KARTEN-TYPEN ...", _open_card_types_page],
	])
	# Bosse mit oder ohne Trophäen, gespeichert wie die anderen Balancing-Werte
	var boss_trophies_button := _make_toggle_button("")
	boss_trophies_button.custom_minimum_size = BUTTON_SIZE
	boss_trophies_button.toggled.connect(func(on: bool):
		DebugSettings.set_boss_trophies_enabled(on)
		boss_trophies_button.text = "BOSS-TROPHÄEN: " + ("AN" if on else "AUS"))
	boss_trophies_button.button_pressed = DebugSettings.boss_trophies_enabled()
	boss_trophies_button.text = "BOSS-TROPHÄEN: " + ("AN" if boss_trophies_button.button_pressed else "AUS")
	boss_trophies_button.modulate = Color.WHITE if boss_trophies_button.button_pressed else UNPICKED_COLOR
	boss_trophies_button.tooltip_text = "Bosse (Boss-Felder und Biom-Bosse) tragen zusätzlich Trophäen"
	balancing.add_child(boss_trophies_button)

	var close_button := _make_button("SCHLIESSEN", close)
	close_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_main.add_child(close_button)

## Gegnerzahl vor dem Kampfstart. WIE IM SPIEL lässt das Biom bzw. den Boss entscheiden.
func _build_fight_page() -> void:
	_fight_page = VBoxContainer.new()
	_fight_page.add_theme_constant_override("separation", 12)
	add_footer(_fight_page)

	# Gegnerzahl und Boss-Ausstattung scrollen, damit nichts aus dem Fenster ragt
	var list := _make_scroll_list(_fight_page, FIGHT_LIST_HEIGHT)
	var entries := [["WIE IM SPIEL", _start_fight.bind(0)]]
	for count in range(1, MAX_ENEMIES + 1):
		entries.append([str(count), _start_fight.bind(count)])
	_add_section(list, "Gegen wie viele Monster?", entries)
	_build_boss_options(list)

	var back_button := _make_button("ZURÜCK", _show_page.bind(_main))
	back_button.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_fight_page.add_child(back_button)

## Judgement-Auswahl: beliebig viele Arten als Fänge, die dort bereitliegen
func _build_picker() -> void:
	_picker = VBoxContainer.new()
	_picker.add_theme_constant_override("separation", 12)
	add_footer(_picker)

	_picker.add_child(_make_header("Judgement: Welche Monster liegen als neue Fänge bereit?"))
	var grid := _make_mon_grid(_picker, PICKER_LIST_HEIGHT)
	for meta in Monmap.mons:
		var button := _make_mon_button(meta.name)
		button.toggled.connect(func(on: bool):
			if on:
				_picked.append(meta.name)
			else:
				_picked.erase(meta.name)
			_refresh_start())
		grid.add_child(button)

	_fallen_check = CheckBox.new()
	_fallen_check.text = "Zusätzlich ein gefallenes Monster (Wiederbelebung und Letzter Wille)"
	_fallen_check.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	_fallen_check.toggled.connect(func(_on): _refresh_start())
	_picker.add_child(_fallen_check)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	_start_button = _make_button("JUDGEMENT STARTEN", _start_judgement)
	row.add_child(_start_button)
	_picker.add_child(row)
	_refresh_start()

## Ei-Attacken: oben die Art, darunter ihre freischaltbaren Attacken als Schalter
func _build_egg_page() -> void:
	_egg_page = VBoxContainer.new()
	_egg_page.add_theme_constant_override("separation", 12)
	add_footer(_egg_page)

	_egg_page.add_child(_make_header("Ei-Attacken (dauerhaft im Spielstand, Gold = freigeschaltet)"))
	var grid := _make_mon_grid(_egg_page, EGG_LIST_HEIGHT)
	_egg_rows = VBoxContainer.new()
	_egg_rows.add_theme_constant_override("separation", 8)
	var species_group := ButtonGroup.new()
	var first: Button
	for meta in Monmap.mons:
		var button := _make_mon_button(meta.name)
		button.button_group = species_group
		button.toggled.connect(func(on: bool):
			if on:
				_show_egg_skills(meta.name))
		grid.add_child(button)
		if first == null:
			first = button
	_egg_page.add_child(_egg_rows)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	row.add_child(_make_button("ALLE DIESER ART", func(): _set_species_unlocked(true)))
	row.add_child(_make_button("KEINE DIESER ART", func(): _set_species_unlocked(false)))
	row.add_child(_make_button("ALLE ARTEN", _unlock_all_species))
	_egg_page.add_child(row)
	first.button_pressed = true

## Alle Monster auf einen Blick, mit demselben Material wie im Spiel
func _build_preview_page() -> void:
	_preview_page = VBoxContainer.new()
	_preview_page.add_theme_constant_override("separation", 12)
	add_footer(_preview_page)

	_preview_page.add_child(_make_header("Monster-Vorschau"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = PREVIEW_LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_preview_page.add_child(scroll)
	DragScroll.attach(scroll)
	var grid := GridContainer.new()
	grid.columns = PREVIEW_COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	for meta in Monmap.mons:
		var entry := VBoxContainer.new()
		var image := TextureRect.new()
		_preview_images[meta.name] = image
		image.custom_minimum_size = PREVIEW_IMAGE_SIZE
		image.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		image.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		entry.add_child(image)
		var label := Label.new()
		label.text = Helper.mon_display_name(meta.name)
		label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		label.custom_minimum_size.x = PREVIEW_IMAGE_SIZE.x
		label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
		label.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
		entry.add_child(label)
		# Skin der Art im Spielstand freischalten / wieder wegnehmen (nur Arten mit Skin)
		if MonSkins.count(meta.name) > 0:
			var own := _make_toggle_button("")
			own.add_theme_font_size_override("font_size", PREVIEW_SKIN_FONT_SIZE)
			own.custom_minimum_size = Vector2(PREVIEW_IMAGE_SIZE.x, 0)
			own.toggled.connect(_toggle_preview_skin_owned.bind(meta.name))
			_preview_skin_buttons[meta.name] = own
			entry.add_child(own)
		grid.add_child(entry)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	_preview_view_button = _make_button("", _toggle_preview_view)
	row.add_child(_preview_view_button)
	_preview_skin_view_button = _make_button("", _toggle_preview_skin_view)
	row.add_child(_preview_skin_view_button)
	row.add_child(_make_button("ALLE SKINS GEBEN", _set_all_preview_skins.bind(true)))
	row.add_child(_make_button("ALLE SKINS WEG", _set_all_preview_skins.bind(false)))
	_preview_page.add_child(row)
	_refresh_preview()

func _toggle_preview_view() -> void:
	_preview_back = not _preview_back
	_refresh_preview()

## Alle Bilder im Skin zeigen bzw. im Original (Arten ohne Skin bleiben im Original)
func _toggle_preview_skin_view() -> void:
	_preview_skin = not _preview_skin
	_refresh_preview()

func _toggle_preview_skin_owned(on: bool, species: String) -> void:
	if on:
		MonSkins.unlock(species, 1)
	else:
		MonSkins.lock(species, 1)
	_refresh_preview()

func _set_all_preview_skins(on: bool) -> void:
	for species in _preview_skin_buttons:
		_toggle_preview_skin_owned(on, species)

func _refresh_preview() -> void:
	_preview_view_button.text = "ANSICHT: HINTEN" if _preview_back else "ANSICHT: VORNE"
	_preview_skin_view_button.text = "SKINS: AN" if _preview_skin else "SKINS: AUS"
	for species in _preview_images:
		Monmap.show_on(_preview_images[species], species, PREVIEW_IMAGE_SIZE.x, _preview_back, 1 if _preview_skin else 0)
	for species in _preview_skin_buttons:
		var own: Button = _preview_skin_buttons[species]
		var owned := MonSkins.is_unlocked(species, 1)
		own.set_pressed_no_signal(owned)
		own.text = "SKIN: BESITZT" if owned else "SKIN: GESPERRT"
		own.modulate = Color.WHITE if owned else UNPICKED_COLOR

## Kampf-Effekte (BattleVfx) an einem Monster ansehen, ohne einen Kampf zu starten.
## Größe wie im Kampf: Radius = 40 % des Monsterbilds (siehe MonsterScene._spawn_vfx).
const BATTLE_VFX := preload("res://script/scenes/battle/battle_vfx.gd")
const BATTLE_VFX_LAYER := preload("res://script/scenes/battle/battle_vfx_layer.gd")
const VFX_TARGET_SIZE := Vector2(256, 256)
## Platz um das Monster, damit überstehende Effekte (Brocken von oben, Funken) nicht in die Buttons ragen
const VFX_STAGE_SIZE := Vector2(420, 420)
## Buttons pro Reihe in der scrollbaren Liste links
const VFX_COLUMNS := 3
## Höhe der Liste, passt samt Titel und Steuerung oben in die 720 px hohe Ansicht
const VFX_LIST_HEIGHT := 480
## Pause zwischen zwei Effekten bei ALLE NACHEINANDER
const VFX_SEQUENCE_PAUSE := 1.0

## Oben die Steuerung, darunter links die Kategorien zum Scrollen, rechts das Monster als Bühne
func _build_vfx_page() -> void:
	_vfx_page = VBoxContainer.new()
	_vfx_page.add_theme_constant_override("separation", 12)
	add_footer(_vfx_page)

	var controls := HBoxContainer.new()
	controls.add_theme_constant_override("separation", 12)
	controls.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	controls.add_child(_make_button("ALLE NACHEINANDER", _play_all_vfx))
	_vfx_view_button = _make_button("", _toggle_vfx_view)
	controls.add_child(_vfx_view_button)
	_vfx_page.add_child(controls)
	_vfx_page.add_child(_make_header("VFX-Vorschau: Effekte am Monster wie im Kampf"))

	var body := HBoxContainer.new()
	body.add_theme_constant_override("separation", 16)
	_vfx_page.add_child(body)

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = VFX_LIST_HEIGHT
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	DragScroll.attach(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)

	var kinds = BATTLE_VFX.Kind
	_add_section(list, "Physischer Hieb (in der Elementfarbe)", [
		["HIEB ERDE", _play_vfx.bind(kinds.SLASH, Enums.MON_TYPES.EARTH)],
		["HIEB FEUER", _play_vfx.bind(kinds.SLASH, Enums.MON_TYPES.FIRE)],
		["HIEB WASSER", _play_vfx.bind(kinds.SLASH, Enums.MON_TYPES.WATER)],
		["HIEB LUFT", _play_vfx.bind(kinds.SLASH, Enums.MON_TYPES.AIR)],
	], VFX_COLUMNS)
	_add_section(list, "Magische Angriffe", [
		["FEUER", _play_vfx.bind(kinds.FIRE)],
		["WASSER", _play_vfx.bind(kinds.WATER)],
		["ERDE", _play_vfx.bind(kinds.EARTH)],
		["LUFT", _play_vfx.bind(kinds.AIR)],
	], VFX_COLUMNS)
	_add_section(list, "Kombi-Elemente", [
		["DAMPF", _play_vfx.bind(kinds.STEAM)],
		["BLITZ", _play_vfx.bind(kinds.LIGHTNING)],
		["MAGMA", _play_vfx.bind(kinds.MAGMA)],
		["EIS", _play_vfx.bind(kinds.ICE)],
		["STAUB", _play_vfx.bind(kinds.DUST)],
		["SCHLAMM", _play_vfx.bind(kinds.MUD)],
		["SUMPF (GIFT)", _play_vfx.bind(kinds.POISON)],
		["ASCHESTURM", _play_vfx.bind(kinds.ASH)],
		["GEWITTER", _play_vfx.bind(kinds.THUNDER)],
		["VULKAN", _play_vfx.bind(kinds.ERUPTION)],
		["CHAOS", _play_vfx.bind(kinds.CHAOS)],
	], VFX_COLUMNS)
	_add_section(list, "Schilde", [
		["SCHILD", _play_vfx.bind(kinds.SHIELD)],
		["SCHILD-TREFFER", _play_vfx.bind(kinds.SHIELD_HIT)],
	], VFX_COLUMNS)
	_add_section(list, "Buff, Schwächung & Heilung", [
		["BUFF", _play_vfx.bind(kinds.BUFF)],
		["SCHWÄCHUNG", _play_vfx.bind(kinds.DEBUFF)],
		["HEILUNG", _play_vfx.bind(kinds.HEAL)],
	], VFX_COLUMNS)

	var stage := CenterContainer.new()
	stage.custom_minimum_size = VFX_STAGE_SIZE
	stage.size_flags_vertical = Control.SIZE_SHRINK_BEGIN
	body.add_child(stage)
	_vfx_target = TextureRect.new()
	_vfx_target.custom_minimum_size = VFX_TARGET_SIZE
	_vfx_target.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_vfx_target.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	_vfx_target.material = Monmap.MONSTER_MATERIAL
	stage.add_child(_vfx_target)
	_refresh_vfx_target()

## Erstes eigenes Monster, sonst das erste bekannte
func _vfx_species() -> String:
	return State.mons[0]._name if not State.mons.is_empty() else Monmap.mons[0].name

func _toggle_vfx_view() -> void:
	_vfx_back = not _vfx_back
	_refresh_vfx_target()

func _refresh_vfx_target() -> void:
	_vfx_view_button.text = "ANSICHT: HINTEN" if _vfx_back else "ANSICHT: VORNE"
	Monmap.show_on(_vfx_target, _vfx_species(), VFX_TARGET_SIZE.x, _vfx_back)

## Wie im Kampf über die Effekt-Bühne mit "Lebende Pixel"-Shader (battle_vfx_layer.gd)
func _play_vfx(kind: int, nature := 0) -> void:
	var accent := Color(ColorMap.get_combo(nature).color) if nature != 0 else Color.WHITE
	BATTLE_VFX_LAYER.for_target(_vfx_target, _vfx_target).play(kind, accent)

func _play_all_vfx() -> void:
	var kinds = BATTLE_VFX.Kind
	var sequence := [[kinds.SLASH, Enums.MON_TYPES.FIRE], [kinds.FIRE, 0], [kinds.WATER, 0], [kinds.EARTH, 0], [kinds.AIR, 0],
		[kinds.STEAM, 0], [kinds.LIGHTNING, 0], [kinds.MAGMA, 0], [kinds.ICE, 0], [kinds.DUST, 0], [kinds.MUD, 0],
		[kinds.POISON, 0], [kinds.ASH, 0], [kinds.THUNDER, 0], [kinds.ERUPTION, 0], [kinds.CHAOS, 0],
		[kinds.SHIELD, 0], [kinds.SHIELD_HIT, 0],
		[kinds.BUFF, 0], [kinds.DEBUFF, 0], [kinds.HEAL, 0]]
	for entry in sequence:
		# Seite gewechselt oder Menü geschlossen: Abfolge abbrechen
		if not is_inside_tree() or not _vfx_page.visible:
			return
		_play_vfx(entry[0], entry[1])
		await get_tree().create_timer(VFX_SEQUENCE_PAUSE).timeout

func _show_page(page: VBoxContainer) -> void:
	for other in [_main, _fight_page, _picker, _egg_page, _stats_page, _damage_page, _trophy_page, _relic_page, _preview_page, _vfx_page, _reset_page, _card_types_page, _final_test_page, _last_will_page]:
		if other != null:
			other.visible = other == page

# ─────────────────────────
# Karten-Typen: je Art (SkillCardPaper.kind_key) eine echte Karte mit Wasserzeichen und Rand-Effekt,
# dazu eine gesperrte Ei-Attacke. Wird erst beim Öffnen gebaut, mit dem ersten Monster im Team.

const CARD_TYPES := [
	["physical", "Angriff physisch"],
	["magic", "Angriff magisch"],
	["shield", "Schild"],
	["buff", "Buff"],
	["debuff", "Debuff"],
	["passive", "Passiv"],
]
const CARD_TYPE_COLUMNS := 4
const CARD_TYPE_SIZE := Vector2(185, 260)
const CARD_TYPE_LIST_HEIGHT := 480
## Platz für die Rand-Effekte, die über die Karten hinausragen (SkillCardPaper.FLAME_PAD)
const CARD_TYPE_GAP := Vector2(44, 64)

var _card_types_page: VBoxContainer

func _open_card_types_page() -> void:
	if _card_types_page != null:
		_card_types_page.queue_free()
	_card_types_page = VBoxContainer.new()
	_card_types_page.add_theme_constant_override("separation", 12)
	add_footer(_card_types_page)
	_card_types_page.add_child(_make_header("Karten-Typen (Wasserzeichen und Rand-Effekt je Art)"))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = CARD_TYPE_LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_card_types_page.add_child(scroll)
	DragScroll.attach(scroll)
	# Rand oben und an den Seiten, sonst schneidet die Liste die Flammen der ersten Reihe ab
	var margin := MarginContainer.new()
	margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	margin.add_theme_constant_override("margin_top", int(SkillCardPaper.FLAME_PAD.y))
	margin.add_theme_constant_override("margin_left", int(SkillCardPaper.FLAME_PAD.x))
	margin.add_theme_constant_override("margin_right", int(SkillCardPaper.FLAME_PAD.z))
	margin.add_theme_constant_override("margin_bottom", int(SkillCardPaper.FLAME_PAD.w))
	scroll.add_child(margin)
	var grid := GridContainer.new()
	grid.columns = CARD_TYPE_COLUMNS
	grid.add_theme_constant_override("h_separation", int(CARD_TYPE_GAP.x))
	grid.add_theme_constant_override("v_separation", int(CARD_TYPE_GAP.y))
	margin.add_child(grid)

	var mon: Monster = State.mons[0] if not State.mons.is_empty() else Monster.new(State.INITIAL_LEVEL, Monmap.mon_metainfos_by_name(Monmap.mons[0].name))
	var examples := _card_type_examples()
	for entry in CARD_TYPES:
		var kind: String = entry[0]
		var caption: String = entry[1]
		var skill: Dictionary = examples.get(kind, {})
		var preview_only := false
		# Debuffs gibt es (noch) nicht als eigene Skills: Buff-Karte, deren Papier als Debuff gezeichnet wird
		if skill.is_empty() and kind == "debuff" and examples.has("buff"):
			skill = examples.buff
			preview_only = true
		if skill.is_empty():
			grid.add_child(_card_type_entry(null, caption + "\n(kein Skill im Spiel)"))
			continue
		var card := EggSkillCard.create(skill, mon)
		if preview_only:
			var fake := skill.duplicate()
			fake.effect = "debuff"
			card._paper.set_skill(fake)
			caption += "\n(nur Vorschau, kein Debuff-Skill im Spiel)"
		grid.add_child(_card_type_entry(card, caption))
	# gesperrte Ei-Attacke: grau, ohne Rand-Effekt
	if examples.has("physical"):
		var locked := EggSkillCard.create(examples.physical, mon, "CONFIGURATOR_LOCKED", "EGG_SKILL_HINT")
		grid.add_child(_card_type_entry(locked, "Gesperrte Ei-Attacke"))

	var back := _make_button("ZURÜCK", _show_page.bind(_main))
	back.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	_card_types_page.add_child(back)
	_show_page(_card_types_page)

## Erster Skill je Art aus allen Skills, die im Spiel vorkommen (Pool und Trainer)
func _card_type_examples() -> Dictionary:
	var examples := {}
	for skill in Skills.pool_skills() + Skills.trainer_skills(1):
		var kind := SkillCardPaper.kind_key(skill)
		if not examples.has(kind):
			examples[kind] = Skills.get_skill(skill.name)
	return examples

func _card_type_entry(card: Control, caption: String) -> Control:
	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", int(SkillCardPaper.FLAME_PAD.w) + 4)
	if card != null:
		card.custom_minimum_size = CARD_TYPE_SIZE
		card.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		box.add_child(card)
	var label := Label.new()
	label.text = caption
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.custom_minimum_size.x = CARD_TYPE_SIZE.x
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	box.add_child(label)
	return box

func _refresh_start() -> void:
	# ohne Fang und Gefallenen würde das Judgement sofort zurück zur Karte springen
	_start_button.disabled = _picked.is_empty() and not _fallen_check.button_pressed

func _add_section(parent: Control, title: String, entries: Array, columns := COLUMNS) -> GridContainer:
	parent.add_child(_make_header(title))
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	for entry in entries:
		grid.add_child(_make_button(entry[0], entry[1]))
	return grid

func _make_header(text: String) -> Label:
	var label := Label.new()
	label.text = text
	label.add_theme_font_size_override("font_size", HEADER_FONT_SIZE)
	label.add_theme_color_override("font_color", SkillDetailPopup.GOLD)
	return label

func _make_button(text: String, on_pressed: Callable) -> Button:
	var button := plate_button(text)
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.custom_minimum_size = BUTTON_SIZE
	button.pressed.connect(on_pressed)
	return button

## Schalter: eingeschaltet hell mit goldener Schrift, sonst abgedunkelt
func _make_toggle_button(text: String) -> Button:
	var button := plate_button(text)
	button.add_theme_font_size_override("font_size", BUTTON_FONT_SIZE)
	button.add_theme_color_override("font_hover_pressed_color", SkillDetailPopup.GOLD)
	button.toggle_mode = true
	button.modulate = UNPICKED_COLOR
	button.toggled.connect(func(on: bool): button.modulate = Color.WHITE if on else UNPICKED_COLOR)
	return button

## Schalter "TITEL: AN/AUS" für eine gespeicherte Einstellung
func _make_setting_toggle(title: String, on: bool, apply: Callable, tooltip: String) -> Button:
	var button := _make_toggle_button("")
	button.custom_minimum_size = BUTTON_SIZE
	button.tooltip_text = tooltip
	button.button_pressed = on
	button.modulate = Color.WHITE if on else UNPICKED_COLOR
	button.text = title + ": " + ("AN" if on else "AUS")
	button.toggled.connect(func(now_on: bool):
		apply.call(now_on)
		button.text = title + ": " + ("AN" if now_on else "AUS"))
	return button

## Raster für Monster-Buttons in einer scrollbaren Liste fester Höhe, damit Titel und Buttons darunter
## auch bei vielen Arten sichtbar bleiben. Auf dem Handy scrollt Wischen auch auf den Buttons (DragScroll).
func _make_mon_grid(page: VBoxContainer, height: int) -> GridContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	DragScroll.attach(scroll)
	var grid := GridContainer.new()
	grid.columns = MON_COLUMNS
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	return grid

## Scrollbare Liste fester Höhe für eine ganze Seite, die Buttons darunter bleiben immer sichtbar
func _make_scroll_list(page: VBoxContainer, height: int) -> VBoxContainer:
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = height
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	page.add_child(scroll)
	DragScroll.attach(scroll)
	var list := VBoxContainer.new()
	list.add_theme_constant_override("separation", 10)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	return list

## Raster ohne eigenes Scrollen (für Seiten, die als Ganzes scrollen)
func _make_grid(parent: Control, columns: int) -> GridContainer:
	var grid := GridContainer.new()
	grid.columns = columns
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	parent.add_child(grid)
	return grid

func _make_mon_button(mon_species: String) -> Button:
	var button := _make_toggle_button(Helper.mon_display_name(mon_species))
	button.custom_minimum_size = MON_BUTTON_SIZE
	button.icon = Monmap.texture(mon_species, Monmap.ICON)
	button.expand_icon = true
	button.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
	button.vertical_icon_alignment = VERTICAL_ALIGNMENT_TOP
	button.add_theme_constant_override("icon_max_width", MON_ICON_SIZE)
	return button

# ─────────────────────────
# Orte

func _change_scene(path: String) -> void:
	get_tree().change_scene_to_file(path)

func _open_fight_page(start: Callable, boss := false) -> void:
	_fight_start = start
	_boss_options.visible = boss
	_show_page(_fight_page)

func _start_fight(enemy_count: int) -> void:
	DebugSettings.next_enemy_count = enemy_count
	var boss := _boss_options.visible
	DebugSettings.next_boss_relics = _boss_relic_picks.duplicate() if boss and not _boss_relic_picks.is_empty() else null
	DebugSettings.next_boss_trophies = _trophy_counts.duplicate() if boss and _trophy_custom else null
	_fight_start.call()

# ─────────────────────────
# Boss-Ausstattung (nur für Boss-Kämpfe auf der Gegnerzahl-Seite)

## Relikte als Schalter (keins = wie im Spiel), Trophäen pro Art mit Zähler (WIE IM SPIEL oder EIGENE)
func _build_boss_options(parent: Control) -> void:
	_boss_options = VBoxContainer.new()
	_boss_options.add_theme_constant_override("separation", 8)
	parent.add_child(_boss_options)

	_boss_options.add_child(_make_header("Boss-Relikte des Kampfs (keins gewählt = wie im Spiel, %d zufällig; orange = Endboss-Relikt)" % BossRelics.RELICS_PER_BATTLE))
	_add_boss_relic_toggles(_boss_options, _boss_relic_picks)

	var default_count: int = BossRelics.default_trophies(Map.encounter_depth()).values()[0]
	_boss_options.add_child(_make_header("Trophäen pro Boss, Anzahl je Art (wie im Spiel in diesem Biom: je %dx)" % default_count))
	_trophy_mode_button = _make_toggle_button("")
	_trophy_mode_button.custom_minimum_size = BUTTON_SIZE
	_trophy_mode_button.toggled.connect(func(on: bool):
		_trophy_custom = on
		_refresh_trophy_mode())
	_boss_options.add_child(_trophy_mode_button)
	var trophy_grid := GridContainer.new()
	trophy_grid.columns = TROPHY_COLUMNS
	trophy_grid.add_theme_constant_override("h_separation", 24)
	trophy_grid.add_theme_constant_override("v_separation", 8)
	_boss_options.add_child(trophy_grid)
	for stat in DebugSettings.STATS:
		_trophy_counts[stat] = default_count
		var cell := HBoxContainer.new()
		cell.add_theme_constant_override("separation", 6)
		var label := _make_header(STAT_NAMES[stat])
		label.custom_minimum_size.x = TROPHY_LABEL_WIDTH
		cell.add_child(label)
		cell.add_child(_make_trophy_step_button(stat, -1))
		var value := _make_header("")
		value.custom_minimum_size.x = TROPHY_VALUE_WIDTH
		value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		cell.add_child(value)
		_trophy_labels[stat] = value
		cell.add_child(_make_trophy_step_button(stat, 1))
		trophy_grid.add_child(cell)
	_refresh_trophy_mode()

## Schalter für alle Boss-Relikte, Endboss-Relikte zuerst und in Relikt-Farbe. picks wird direkt befüllt.
func _add_boss_relic_toggles(parent: Control, picks: Array) -> void:
	var relic_grid := _make_grid(parent, COLUMNS)
	for id in BossRelics.final_ids() + BossRelics.normal_ids():
		var button := _make_toggle_button(tr(BossRelics.get_relic(id).name))
		button.custom_minimum_size = BUTTON_SIZE
		button.tooltip_text = ("Endboss-Relikt\n" if BossRelics.is_final(id) else "") + BossRelics.description(id)
		if BossRelics.is_final(id):
			button.add_theme_color_override("font_color", BossRelics.RELIC_COLOR)
		button.toggled.connect(func(on: bool):
			if on:
				picks.append(id)
			else:
				picks.erase(id))
		relic_grid.add_child(button)

## Ein Zähler schaltet auf eigene Trophäen um
func _make_trophy_step_button(stat: String, step: int) -> Button:
	var button := _make_button("%+d" % step, func():
		_trophy_counts[stat] = maxi(_trophy_counts[stat] + step, 0)
		_trophy_mode_button.button_pressed = true
		_refresh_trophy_mode())
	button.custom_minimum_size = TROPHY_STEP_SIZE
	return button

func _refresh_trophy_mode() -> void:
	_trophy_mode_button.text = "TROPHÄEN: " + ("EIGENE" if _trophy_custom else "WIE IM SPIEL")
	for stat in _trophy_labels:
		_trophy_labels[stat].text = "%dx" % _trophy_counts[stat]
		_trophy_labels[stat].modulate = Color.WHITE if _trophy_custom else UNPICKED_COLOR

func _start_map_boss() -> void:
	State.is_map_boss = true
	_change_scene(BATTLE_PATH)

func _open_field(type: Map.PATH_TYPE) -> void:
	close()
	map.call_event_by_type(type)

func _open_wheel() -> void:
	close()
	map.open_wheel_event()

func _open_confrontation() -> void:
	close()
	map.open_confrontation_event()

## Neue Ereignisse (Map.EVENT_TYPE ab OP_TABLE): fehlt ihre Bedingung (Map.event_available), wird sie wenn möglich
## hergestellt, sonst kommt ein Hinweis
func _open_event(event: Map.EVENT_TYPE) -> void:
	Map.event_pos = State.current_map_position
	match event:
		Map.EVENT_TYPE.EXCHANGER:
			if not Map.event_available(event) and not State.mons.is_empty():
				State.mons[0].add_gem(["hp", "atk", "s_atk", "def", "speed"].pick_random(), DebugSettings.trophy_bonus(State.map_level))
		Map.EVENT_TYPE.GRAVEYARD:
			if State.fallen_souls.is_empty():
				var level: int = State.mons[0]._level if not State.mons.is_empty() else State.INITIAL_LEVEL
				var soul: Monster = Helper.generate_mons({"count": 1, "level": level})[0]
				soul._bounty = ""
				soul.add_gem("atk", DebugSettings.trophy_bonus(State.map_level))
				State.fallen_souls.append(soul)
	if not Map.event_available(event):
		var reasons := {
			Map.EVENT_TYPE.TELEPORTER: "Teleporter braucht eine andere Lane auf derselben Höhe (erst ein Feld betreten)",
			Map.EVENT_TYPE.ALLIANCE: "Bund der Macht braucht genau ein Monster im Team (der Verbündete käme sonst nicht)",
			Map.EVENT_TYPE.SOUL_FORGE: "Seelenschmied: im Team lassen sich keine zwei Skills verschmelzen",
		}
		Helper.show_unlock_message(reasons.get(event, "Bedingung des Ereignisses nicht erfüllt"))
	close()
	map.open_event(event)

func _open_void() -> void:
	if not Relics.can_swap() and not _prepare_relic_swap():
		Helper.show_unlock_message("Void braucht zwei aktive Relikte gleicher Seltenheit")
		return
	close()
	map.open_void_event()

## Tauschen braucht ein Relikt im Besitz und eins gleicher Seltenheit, das noch frei ist: stellt das her
func _prepare_relic_swap() -> bool:
	for id in Relics.RELICS:
		var partners: Array = Relics.RELICS.keys().filter(func(other): return other != id and Relics.is_active(other) and Relics.RELICS[other].rarity == Relics.RELICS[id].rarity)
		if not partners.is_empty():
			Relics.add_relic(id)
			Relics.remove_relic(partners[0])
			return true
	return false

## Öffnet den Schatz ohne Auswahl: Essenz und Bonus-Preis kommen direkt an
func _collect_treasure() -> void:
	close()
	var treasure: RewardDialog = map.treasure_scene.instantiate()
	treasure.tree_exited.connect(map.show_pending_rewards, CONNECT_DEFERRED | CONNECT_ONE_SHOT)
	map.view_container.add_child(treasure)
	Helper.show_unlock_message("Schatz: " + ", ".join(treasure.take_all()))

func _open_level_up() -> void:
	State.killed_monsters = LEVEL_UP_KILLS
	State.pending_ep = DEBUG_ESSENCE
	State.pending_keys = 1
	State.pending_gems = 1
	State.pending_coupons = 1
	State.pending_boss_shards = 1
	State.pending_relic_chest = not Relics.chest_offers().is_empty()
	State.pending_skill_envelope = not Skills.reward_offers().is_empty()
	_change_scene(LEVEL_UP_PATH)

func _open_relic_reward() -> void:
	if Relics.chest_offers().is_empty():
		Helper.show_unlock_message("Alle Relics sind schon gesammelt oder ausgeschaltet")
		return
	close()
	map.view_container.add_child(RELIC_REWARD_SCENE.instantiate())

func _open_skill_reward() -> void:
	if Skills.reward_offers().is_empty():
		Helper.show_unlock_message("Keine Couvert-Skills mehr übrig")
		return
	close()
	map.view_container.add_child(map.SKILL_REWARD_SCENE.instantiate())

func _end_run(won: bool) -> void:
	State.end_run(won)
	_change_scene(RUN_END_PATH)

func _switch_biome(depth: int) -> void:
	State.map_level = depth
	State.biome_fight_index = 0
	# Referenzstufe ab der Stufe des Teams, sonst stünden die Gegner nach dem Sprung noch auf dem alten Biom
	State.level_ref_half = _team_ref_half()
	State.current_map_position = State.NO_MAP_POSITION
	Map.generate_starting_points()
	_change_scene(WORLD_MAP_PATH)

## Referenzstufe (halbe Stufen ab State.INITIAL_LEVEL) zur Durchschnittsstufe des Teams
func _team_ref_half() -> int:
	if State.mons.is_empty():
		return 0
	var total := 0
	for mon in State.mons:
		total += mon._level
	return maxi(roundi(float(total) / State.mons.size()) - State.INITIAL_LEVEL, 0) * 2

func _add_essence() -> void:
	State.ep += DEBUG_ESSENCE
	Helper.show_unlock_message("+%d Essenz" % DEBUG_ESSENCE)

func _add_shards() -> void:
	# wie beim Boss-Sieg auch im Spielstand, der Kerkermeister zieht sie dort wieder ab
	SaveManager.add_boss_shard(DEBUG_SHARDS)
	State.boss_shards += DEBUG_SHARDS
	Helper.show_unlock_message("+%d Boss Tränen" % DEBUG_SHARDS)

func _add_keys() -> void:
	State.keys += DEBUG_KEYS
	Helper.show_unlock_message("+%d Schlüssel" % DEBUG_KEYS)

func _add_item(id: String) -> void:
	var item := Items.make(id)
	Items.add_to_bag(item)
	Helper.show_unlock_message("+1 %s" % Items.title(item))

func _add_coupon() -> void:
	State.coupons += 1
	Helper.show_unlock_message("+1 Gutschein")

func _rotten_eggs_text() -> String:
	return "FAULE EIER: " + ("AN" if SaveManager.has_full_reroll_charges() else "AUS")

## Volle Ladungen zeigen in der nächsten Ei-Auswahl den Button "Faule Eier", AUS leert sie
func _toggle_rotten_eggs() -> void:
	SaveManager.set_reroll_charges(0 if SaveManager.has_full_reroll_charges() else SaveManager.REROLL_CHARGES_NEEDED)
	_rotten_eggs_button.text = _rotten_eggs_text()

# ─────────────────────────
# Werte-Verteilung

## Reserve und Wachstum pro Stufe (Growth) pro Wert
func _build_stats_page() -> void:
	_stats_page = VBoxContainer.new()
	_stats_page.add_theme_constant_override("separation", 10)
	add_footer(_stats_page)

	_stats_page.add_child(_make_header("Werte-Verteilung: fester Anteil der BST pro Wert, darunter Growth (Wachstum pro Stufe, gilt für alle)"))
	for stat in DebugSettings.STATS:
		var row := _make_stat_row(STAT_NAMES[stat])
		for step in [-5, -1]:
			row.add_child(_make_step_button(stat, step))
		_stat_values[stat] = _make_stat_value(row)
		for step in [1, 5]:
			row.add_child(_make_step_button(stat, step))
		_stats_page.add_child(row)
	# ein Growth für alle Monster und Werte
	var growth_row := _make_stat_row("Growth")
	for step in [-5, -1, -DebugSettings.GROWTH_STEP]:
		growth_row.add_child(_make_growth_button(step))
	_growth_value = _make_stat_value(growth_row)
	for step in [DebugSettings.GROWTH_STEP, 1, 5]:
		growth_row.add_child(_make_growth_button(step))
	_stats_page.add_child(growth_row)
	_stats_summary = _make_header("")
	_stats_page.add_child(_stats_summary)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	row.add_child(_make_button("STANDARD", func():
		DebugSettings.reset_reserved()
		DebugSettings.reset_growth()
		_refresh_stats_page()))
	_stats_page.add_child(row)
	_refresh_stats_page()

func _make_stat_row(title: String) -> HBoxContainer:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	var label := _make_header(title)
	label.custom_minimum_size.x = EGG_LABEL_WIDTH
	row.add_child(label)
	return row

func _make_stat_value(row: HBoxContainer) -> Label:
	var value := _make_header("")
	value.custom_minimum_size.x = STAT_VALUE_WIDTH
	value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	row.add_child(value)
	return value

## 8 statt 8.0, aber 7.5 mit Nachkommastelle
func _format_growth(value: float) -> String:
	return "%d" % value if value == roundf(value) else "%.1f" % value

func _make_growth_button(step: float) -> Button:
	var button := _make_button(("%+.1f" if step != roundf(step) else "%+d") % step, func():
		DebugSettings.set_growth(DebugSettings.growth() + step)
		_refresh_stats_page())
	button.custom_minimum_size = STAT_STEP_SIZE
	return button

func _make_step_button(stat: String, step: int) -> Button:
	var button := _make_button("%+d" % step, func():
		DebugSettings.set_reserved(stat, DebugSettings.reserved(stat) + step)
		_refresh_stats_page())
	button.custom_minimum_size = STAT_STEP_SIZE
	return button

func _refresh_stats_page() -> void:
	for stat in DebugSettings.STATS:
		_stat_values[stat].text = "%d %%" % DebugSettings.reserved(stat)
	var growth := DebugSettings.growth()
	_growth_value.text = _format_growth(growth)
	var total := DebugSettings.reserved_total()
	var growth_text := "Growth %s (Standard %s, %s = voller Zuwachs aus der BST, 0 = kein Wachstum): jede Stufe bringt %d %% des vollen Zuwachses." % [
		_format_growth(growth), _format_growth(DebugSettings.DEFAULT_GROWTH), _format_growth(DebugSettings.FULL_GROWTH),
		roundi(DebugSettings.growth_factor() * 100)]
	_stats_summary.text = ("Reserviert: %d %%, üblicher Weg: %d %%. Bei %d BST: %d fest, %d werden wie gewohnt verteilt.
" +
		"%s Stufe 1 bleibt gleich. Gilt sofort, auch im laufenden Run.") % [
		total, 100 - total, STATS_EXAMPLE_BST, STATS_EXAMPLE_BST * total / 100, STATS_EXAMPLE_BST * (100 - total) / 100,
		growth_text]

# ─────────────────────────
# Trophäen-Werte

## Eine Zeile pro Biom: so viele Punkte gibt jede Trophäe (alle Arten gleich), gespeichert in DebugSettings
func _build_trophy_page() -> void:
	_trophy_page = VBoxContainer.new()
	_trophy_page.add_theme_constant_override("separation", 10)
	add_footer(_trophy_page)

	_trophy_page.add_child(_make_header("Trophäen-Werte: Punkte pro Trophäe je Biom (gilt für alle Arten, Feld, Beute und Shop)"))
	for depth in DebugSettings.DEFAULT_TROPHY_BONUS.size():
		var row := _make_stat_row("Biom %d" % (depth + 1))
		for step in [-3, -1]:
			row.add_child(_make_trophy_bonus_button(depth, step))
		_trophy_bonus_values[depth] = _make_stat_value(row)
		for step in [1, 3]:
			row.add_child(_make_trophy_bonus_button(depth, step))
		_trophy_page.add_child(row)
	_trophy_page.add_child(_make_header("Standard: %s. Boss-Trophäen zählen mit dem Wert von Biom 1." % ", ".join(DebugSettings.DEFAULT_TROPHY_BONUS.map(func(v): return str(v)))))

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	row.add_child(_make_button("STANDARD", func():
		DebugSettings.reset_trophy_bonus()
		_refresh_trophy_page()))
	_trophy_page.add_child(row)
	_refresh_trophy_page()

func _make_trophy_bonus_button(depth: int, step: int) -> Button:
	var button := _make_button("%+d" % step, func():
		DebugSettings.set_trophy_bonus(depth, DebugSettings.trophy_bonus(depth) + step)
		_refresh_trophy_page())
	button.custom_minimum_size = STAT_STEP_SIZE
	return button

func _refresh_trophy_page() -> void:
	for depth in _trophy_bonus_values:
		_trophy_bonus_values[depth].text = "+%d" % DebugSettings.trophy_bonus(depth)

# ─────────────────────────
# Schadensformel

## Zahlen-Einstellungen: Key, Titel, Schritte (negativ und positiv), Format des Werts
const DAMAGE_ROWS := [
	["level_offset", "Stufen-Sockel", [5.0, 1.0], "%d"],
	["hp_scale", "LP-Multiplikator", [1.0, 0.25], "x%.2f"],
]
## Höhe der scrollbaren Liste, passt samt Titel und Buttons in die 720 px hohe Ansicht
const DAMAGE_LIST_HEIGHT := 480
const DAMAGE_SIM_FONT_SIZE := 24

## Regler rund um den Schaden, darunter eine Live-Übersicht der Treffer bis K.O.
func _build_damage_page() -> void:
	_damage_page = VBoxContainer.new()
	_damage_page.add_theme_constant_override("separation", 10)
	add_footer(_damage_page)

	_damage_page.add_child(_make_header("Schaden (fester Wert + Anteil vom Angriff): gilt sofort für alle Kämpfe, auch im laufenden Run"))
	# Regler und Übersicht scrollen, die Buttons darunter bleiben immer sichtbar (wie bei den Relikten)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = DAMAGE_LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_damage_page.add_child(scroll)
	var body := VBoxContainer.new()
	body.add_theme_constant_override("separation", 10)
	body.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(body)
	DragScroll.attach(scroll)

	for entry in DAMAGE_ROWS:
		var key: String = entry[0]
		var row := _make_stat_row(entry[1])
		for step in entry[2]:
			row.add_child(_make_damage_step_button(key, -step))
		_damage_values[key] = _make_stat_value(row)
		_damage_values[key].custom_minimum_size.x = STAT_VALUE_WIDTH + 20
		for i in range(entry[2].size() - 1, -1, -1):
			row.add_child(_make_damage_step_button(key, entry[2][i]))
		body.add_child(row)

	_damage_summary = _make_header("")
	_damage_summary.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_damage_summary.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(_damage_summary)

	# Live-Simulation (DamageSim, wie tools/damage_sim.js): bisher gegen eingestellt, mit Monospace-Schrift für die Tabellen
	_damage_sim = Label.new()
	var mono := SystemFont.new()
	mono.font_names = PackedStringArray(["Consolas", "Courier New", "monospace"])
	_damage_sim.add_theme_font_override("font", mono)
	_damage_sim.add_theme_font_size_override("font_size", DAMAGE_SIM_FONT_SIZE)
	body.add_child(_damage_sim)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	row.add_child(_make_button("STANDARD", func():
		DebugSettings.reset_damage()
		_refresh_damage_page()))
	_damage_page.add_child(row)
	_refresh_damage_page()

func _make_damage_step_button(key: String, step: float) -> Button:
	var text := ("%+d" % step) if step == roundf(step) else ("%+.2f" % step).rstrip("0")
	var button := _make_button(text, func():
		DebugSettings.set_damage_setting(key, float(DebugSettings.damage_setting(key)) + step)
		_refresh_damage_page())
	button.custom_minimum_size = STAT_STEP_SIZE
	return button

func _refresh_damage_page() -> void:
	for entry in DAMAGE_ROWS:
		var value := float(DebugSettings.damage_setting(entry[0]))
		_damage_values[entry[0]].text = entry[3] % (roundi(value) if entry[3] == "%d" else value)

	_damage_summary.text = "\n".join([
		"Stufen-Sockel: 0 = Werte wachsen linear mit der Stufe (wie bisher, Stufe 10 hat doppelt so viel wie Stufe 5). " +
			"Höher = jede Stufe bringt anteilig weniger, Stufenunterschiede zählen weniger. Die Startstufe 5 bleibt immer gleich. " +
			"Beispiel Sockel 10: Stufe 10 hat nur 1,33x so viel wie Stufe 5. Gilt für alle Werte.",
		"LP-Multiplikator: steuert die Kampflänge (Treffer bis K.O.).",
		"Schaden = fester Wert + Anteil x (Sp.) Angriff, die Verteidigung des Ziels zählt nicht, nur Schilde (ein Schild blockt physisch und magisch).",
		"Element-Faktor nur für magische Angriffe, physische treffen immer neutral.",
	])
	_damage_sim.text = DamageSim.report()

# ─────────────────────────
# Relikte

## Pro Relikt zwei Schalter: BESITZ gibt es direkt oder nimmt es wieder weg, AKTIV schaltet es ganz ab
func _build_relic_page() -> void:
	_relic_page = VBoxContainer.new()
	_relic_page.add_theme_constant_override("separation", 12)
	add_footer(_relic_page)

	_relic_page.add_child(_make_header("Relikte: BESITZ gilt für diesen Run, AKTIV: NEIN (keine Wirkung, kein Angebot) bleibt gespeichert"))
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = RELIC_LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_relic_page.add_child(scroll)
	_relic_rows = VBoxContainer.new()
	_relic_rows.add_theme_constant_override("separation", 8)
	_relic_rows.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(_relic_rows)
	DragScroll.attach(scroll)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	row.add_child(_make_button("ALLE BEKOMMEN", _for_all_relics.bind(Relics.add_relic)))
	row.add_child(_make_button("ALLE ABGEBEN", _for_all_relics.bind(Relics.remove_relic)))
	row.add_child(_make_button("ALLE AN", _for_all_relics.bind(func(id: String): Relics.set_active(id, true))))
	row.add_child(_make_button("ALLE AUS", _for_all_relics.bind(func(id: String): Relics.set_active(id, false))))
	_relic_page.add_child(row)
	_refresh_relic_rows()

func _refresh_relic_rows() -> void:
	for child in _relic_rows.get_children():
		_relic_rows.remove_child(child)
		child.queue_free()
	for id in Relics.RELICS:
		_relic_rows.add_child(_make_relic_row(id))

func _make_relic_row(id: String) -> HBoxContainer:
	var relic: Dictionary = Relics.get_relic(id)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)

	var icon := TextureRect.new()
	icon.texture = load(relic.icon)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.custom_minimum_size = RELIC_ICON_SIZE
	row.add_child(icon)

	var relic_name := _make_header(tr(relic.name))
	relic_name.custom_minimum_size.x = RELIC_NAME_WIDTH
	relic_name.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	relic_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	row.add_child(relic_name)

	row.add_child(_make_relic_toggle("BESITZ", Relics.has_relic(id), func(on: bool):
		if on:
			Relics.add_relic(id)
		else:
			Relics.remove_relic(id)))
	row.add_child(_make_relic_toggle("AKTIV", Relics.is_active(id), func(on: bool): Relics.set_active(id, on)))

	var description := Label.new()
	description.text = tr(relic.description)
	description.custom_minimum_size.x = RELIC_DESC_WIDTH
	description.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	description.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	description.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	description.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	row.add_child(description)
	return row

func _make_relic_toggle(label: String, on: bool, apply: Callable) -> Button:
	var button := _make_toggle_button(_relic_toggle_text(label, on))
	button.custom_minimum_size = BUTTON_SIZE
	button.button_pressed = on
	button.toggled.connect(func(now_on: bool):
		apply.call(now_on)
		button.text = _relic_toggle_text(label, now_on))
	return button

func _relic_toggle_text(label: String, on: bool) -> String:
	return "%s: %s" % [label, "JA" if on else "NEIN"]

func _for_all_relics(action: Callable) -> void:
	for id in Relics.RELICS:
		action.call(id)
	_refresh_relic_rows()

# ─────────────────────────
# Ei-Attacken

## Freischaltbare Ei-Attacken der Art, nach Herkunft: [[Überschrift, Skill-Namen], ...]
func _egg_skill_groups(mon_species: String) -> Array:
	var meta: Dictionary = Monmap.mon_metainfos_by_name(mon_species)
	return [
		["Fangen & Opfern", meta.get("unlockable_egg_skills", [])],
		["Meilensteine", meta.get("milestone_egg_skills", {}).values()],
		["Kopfgelder", meta.get("bounty_egg_skills", {}).values()],
	]

func _show_egg_skills(mon_species: String) -> void:
	_egg_species = mon_species
	for child in _egg_rows.get_children():
		_egg_rows.remove_child(child)
		child.queue_free()
	for group in _egg_skill_groups(mon_species):
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 8)
		var label := _make_header(group[0])
		label.custom_minimum_size.x = EGG_LABEL_WIDTH
		row.add_child(label)
		for skill_name in group[1]:
			row.add_child(_make_egg_skill_button(mon_species, skill_name))
		_egg_rows.add_child(row)

func _make_egg_skill_button(mon_species: String, skill_name: String) -> Button:
	var button := _make_toggle_button(tr(skill_name))
	button.custom_minimum_size = EGG_BUTTON_SIZE
	button.tooltip_text = Helper.skill_description(Skills.get_skill(skill_name))
	button.button_pressed = SaveManager.is_egg_skill_unlocked(mon_species, skill_name)
	button.toggled.connect(func(on: bool): _set_egg_skill(mon_species, skill_name, on))
	return button

func _set_egg_skill(mon_species: String, skill_name: String, unlocked: bool) -> void:
	if unlocked:
		SaveManager.unlock_egg_skill(mon_species, skill_name)
	else:
		SaveManager.lock_egg_skill(mon_species, skill_name)

func _set_species_unlocked(unlocked: bool) -> void:
	for group in _egg_skill_groups(_egg_species):
		for skill_name in group[1]:
			_set_egg_skill(_egg_species, skill_name, unlocked)
	_show_egg_skills(_egg_species)

func _unlock_all_species() -> void:
	for meta in Monmap.mons:
		for group in _egg_skill_groups(meta.name):
			for skill_name in group[1]:
				SaveManager.unlock_egg_skill(meta.name, skill_name)
	_show_egg_skills(_egg_species)
	Helper.show_unlock_message("Alle Ei-Attacken freigeschaltet")

# ─────────────────────────
# Judgement

func _start_judgement() -> void:
	var level: int = State.INITIAL_LEVEL
	for mon in State.mons:
		level = maxi(level, mon._level)
	for mon_species in _picked:
		# wie beim Fangen (catch_anim.gd)
		var mon := _wild_mon(mon_species, level)
		mon._initial_moves = Monster.BASE_MOVES
		State.catched_mons.append(mon)
		State.mark_mon_caught(mon_species)
	if _fallen_check.button_pressed:
		# ein neues Monster statt eines aus dem Team, das aktuelle Team bleibt unangetastet
		var fallen := _wild_mon(Monmap.mons.pick_random().name, level)
		fallen.add_gem("atk", FALLEN_GEM_BONUS)
		State.fainted_own_mons.append(fallen)
	_change_scene(JUDGEMENT_PATH)

# ─────────────────────────
# Letzter Wille: Testszene mit einstellbarem gefallenem Monster. Das aktuelle Team bleibt und trauert,
# gefallen ist ein zusätzliches Monster einer zufälligen Art; die neuen Fänge sind ebenfalls zufällig.

## Punkte pro Trophäe im Test
const LAST_WILL_TROPHY_VALUE := 6
const LAST_WILL_MAX_CATCHES := 3
const LAST_WILL_MAX_TROPHIES := 5
const LAST_WILL_MAX_ELEMENTS := 2
const LAST_WILL_PRESET_SIZE := Vector2(340, 44)
const LAST_WILL_PRESETS := [
	{"title": "TEST 1: WIEDERBELEBEN", "skills": 3, "catches": 3, "elements": 0, "revived": false, "trophies": {"atk": 1}},
	{"title": "TEST 2: VOLLER NACHLASS", "skills": 6, "catches": 1, "elements": 1, "revived": true,
		"trophies": {"hp": 2, "atk": 1, "def": 1, "speed": 1}},
]

var _last_will_page: VBoxContainer
## Zahlenwerte (skills, catches, elements und je Trophäen-Stat die Anzahl) und revived
var _last_will := {"skills": 4, "catches": 3, "elements": 0, "revived": false, "hp": 1, "atk": 1, "def": 0, "s_atk": 0, "speed": 0}
var _last_will_labels := {}
var _last_will_revived: Button

func _build_last_will_page() -> void:
	_last_will_page = VBoxContainer.new()
	_last_will_page.add_theme_constant_override("separation", 10)
	add_footer(_last_will_page)
	var list := _make_scroll_list(_last_will_page, FIGHT_LIST_HEIGHT)
	var presets := _add_section(list, "Letzter Wille: fertige Testszenen", [], 2)
	for preset in LAST_WILL_PRESETS:
		var button := _make_button(preset.title, func():
			_apply_last_will_preset(preset)
			_start_last_will())
		button.custom_minimum_size = LAST_WILL_PRESET_SIZE
		presets.add_child(button)
	list.add_child(_make_header("Eigene Testszene (das aktuelle Team bleibt, Gefallener und Fänge sind zufällige Arten)"))
	_add_last_will_row(list, "Fähigkeiten", "skills", 1, Skills.MAX_SKILLS)
	_add_last_will_row(list, "Neue Fänge", "catches", 0, LAST_WILL_MAX_CATCHES)
	_add_last_will_row(list, "Verg. Elemente", "elements", 0, LAST_WILL_MAX_ELEMENTS)
	for stat in STAT_NAMES:
		_add_last_will_row(list, "Trophäen " + STAT_NAMES[stat], stat, 0, LAST_WILL_MAX_TROPHIES)
	_last_will_revived = _make_toggle_button("")
	_last_will_revived.custom_minimum_size = LAST_WILL_PRESET_SIZE
	_last_will_revived.toggled.connect(func(on: bool):
		_last_will.revived = on
		_refresh_last_will())
	list.add_child(_last_will_revived)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	row.add_child(_make_button("STARTEN", _start_last_will))
	_last_will_page.add_child(row)
	_refresh_last_will()

func _add_last_will_row(parent: Control, title: String, key: String, minimum: int, maximum: int) -> void:
	var row := _make_stat_row(title)
	for step in [-1, 1]:
		var button := _make_button("%+d" % step, func():
			_last_will[key] = clampi(_last_will[key] + step, minimum, maximum)
			_refresh_last_will())
		button.custom_minimum_size = STAT_STEP_SIZE
		row.add_child(button)
		if step < 0:
			_last_will_labels[key] = _make_stat_value(row)
	parent.add_child(row)

func _refresh_last_will() -> void:
	for key in _last_will_labels:
		_last_will_labels[key].text = str(_last_will[key])
	_last_will_revived.set_pressed_no_signal(_last_will.revived)
	_last_will_revived.modulate = Color.WHITE if _last_will.revived else UNPICKED_COLOR
	_last_will_revived.text = "SCHON WIEDERBELEBT: " + ("JA" if _last_will.revived else "NEIN")

func _apply_last_will_preset(preset: Dictionary) -> void:
	for key in ["skills", "catches", "elements", "revived"]:
		_last_will[key] = preset[key]
	for stat in STAT_NAMES:
		_last_will[stat] = preset.trophies.get(stat, 0)
	_refresh_last_will()

func _start_last_will() -> void:
	var level: int = State.INITIAL_LEVEL
	for mon in State.mons:
		level = maxi(level, mon._level)
	# ohne lebendes Monster gäbe es niemanden, der trauert und erbt
	if State.mons.is_empty():
		State.mons.append(_wild_mon(Monmap.mons.pick_random().name, level))
	State.catched_mons.clear()
	State.fainted_own_mons.clear()
	for i in _last_will.catches:
		var species: String = Monmap.mons.pick_random().name
		var catch := _wild_mon(species, level)
		catch._initial_moves = Monster.BASE_MOVES
		State.catched_mons.append(catch)
		State.mark_mon_caught(species)
	var fallen := _wild_mon(Monmap.mons.pick_random().name, level)
	# Fähigkeiten auf die gewünschte Zahl bringen: fehlende aus dem gemeinsamen Pool, überzählige fallen weg
	var pool := Skills.pool_skills().filter(func(skill): return not Skills.knows_skill(fallen, skill.name))
	pool.shuffle()
	while fallen._skills.size() < _last_will.skills and not pool.is_empty():
		fallen._skills.append(Skills.learnable_copy(pool.pop_back()))
	while fallen._skills.size() > _last_will.skills:
		fallen._skills.pop_back()
	var elements: Array = Enums.MON_TYPES.values()
	elements.shuffle()
	var added := 0
	for element in elements:
		if added < _last_will.elements and fallen.can_gain_element(element):
			fallen.gain_element(element)
			added += 1
	for stat in STAT_NAMES:
		if _last_will[stat] > 0:
			fallen.add_gem(stat, _last_will[stat] * LAST_WILL_TROPHY_VALUE, _last_will[stat])
	fallen._revived = _last_will.revived
	State.fainted_own_mons.append(fallen)
	_change_scene(JUDGEMENT_PATH)

## Wildes Monster einer bestimmten Art, immer mit Ei-Attacke (falls noch eine offen ist), damit Opfern möglich ist
func _wild_mon(mon_species: String, level: int) -> Monster:
	var meta: Dictionary = Monmap.mon_metainfos_by_name(mon_species)
	var mon := Monster.new(level, meta)
	mon._bounty = meta.get("bounty_target", "")
	Helper.add_biome_element(mon)
	Helper.roll_wild_skills(mon, meta)
	Helper.add_egg_skill(mon)
	mon.unlock_skills()
	return mon

# ─────────────────────────
# Endboss-Test: zwei frei gewählte Arten auf freier Stufe, auf Wunsch im Chaos-Element, mit eigenen Trophäen und bis zu
# 6 gewählten Fähigkeiten pro Monster (sonst zufälliges Deck), eigenen Relikten und wählbaren Boss-Relikten, direkt
# gegen den Endboss des letzten Bioms. Ersetzt das aktuelle Team und die gesammelten Relikte.
# Die ganze Seite scrollt, ZURÜCK und ENDBOSS STARTEN bleiben darunter stehen.

func _build_final_test_page() -> void:
	_final_test_page = VBoxContainer.new()
	_final_test_page.add_theme_constant_override("separation", 10)
	add_footer(_final_test_page)
	for slot in FINAL_TEST_TEAM:
		_final_skill_picks.append([])
	_final_relic_picks = State.relics.filter(func(id): return not Relics.SETTINGS_ONLY_RELICS.has(id))

	var list := _make_scroll_list(_final_test_page, FINAL_PAGE_HEIGHT)
	list.add_child(_make_header("Endboss-Test: %d Monster wählen (ersetzt das Team)" % FINAL_TEST_TEAM))
	var grid := _make_mon_grid(list, FINAL_TEST_LIST_HEIGHT)
	for meta in Monmap.mons:
		if meta.has("bounty_target") or meta.get("final_boss", false):
			continue
		var species: String = meta.name
		var button := _make_mon_button(species)
		button.toggled.connect(_on_final_pick.bind(species))
		_final_buttons[species] = button
		grid.add_child(button)

	# Stufe und Dreier-Kombi
	var options := HBoxContainer.new()
	options.add_theme_constant_override("separation", 8)
	list.add_child(options)
	options.add_child(_make_header("Stufe"))
	for step in [-5, -1]:
		options.add_child(_make_final_level_button(step))
	_final_level_label = _make_header("")
	_final_level_label.custom_minimum_size.x = TROPHY_VALUE_WIDTH
	_final_level_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	options.add_child(_final_level_label)
	for step in [1, 5]:
		options.add_child(_make_final_level_button(step))
	_final_chaos = _make_toggle_button("DREIER-KOMBI")
	_final_chaos.custom_minimum_size = BUTTON_SIZE
	_final_chaos.tooltip_text = "Beide Monster bekommen zufällige Elemente bis zur Dreier-Kombi (wie am Ende eines Runs)"
	options.add_child(_final_chaos)
	_final_chaos.button_pressed = true

	# Trophäen pro Team-Platz
	list.add_child(_make_header("Trophäen pro Monster"))
	for slot in FINAL_TEST_TEAM:
		var counts := {}
		var labels := {}
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 4)
		list.add_child(row)
		var slot_label := _make_header("")
		slot_label.custom_minimum_size.x = TROPHY_LABEL_WIDTH
		slot_label.clip_text = true
		row.add_child(slot_label)
		_final_slot_labels.append(slot_label)
		for stat in DebugSettings.STATS:
			counts[stat] = 0
			var stat_label := _make_header(FINAL_STAT_SHORT[stat])
			stat_label.custom_minimum_size.x = FINAL_STAT_LABEL_WIDTH
			stat_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
			row.add_child(stat_label)
			row.add_child(_make_final_trophy_button(slot, stat, -1))
			var value := _make_header("")
			value.custom_minimum_size.x = 36
			value.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			row.add_child(value)
			labels[stat] = value
			row.add_child(_make_final_trophy_button(slot, stat, 1))
		_final_trophies.append(counts)
		_final_trophy_labels.append(labels)

	_build_final_skill_picker(list)

	# Boss-Relikte des Endboss-Kampfs
	list.add_child(_make_header("Boss-Relikte des Endboss-Kampfs (keins gewählt = wie im Spiel: %d zufällig aus dem Endboss-Pool; orange = Endboss-Relikt)" % BossRelics.FINAL_RELICS_PER_BATTLE))
	_add_boss_relic_toggles(list, _final_boss_relic_picks)

	# eigene Relikte, vorbelegt mit den gerade gesammelten
	list.add_child(_make_header("Eigene Relikte (ersetzen beim Start die gesammelten)"))
	var relic_grid := _make_grid(list, COLUMNS)
	for id in Relics.RELICS:
		if Relics.SETTINGS_ONLY_RELICS.has(id):
			continue
		var relic: Dictionary = Relics.get_relic(id)
		var button := _make_toggle_button(tr(relic.name))
		button.custom_minimum_size = BUTTON_SIZE
		button.tooltip_text = tr(relic.description)
		button.button_pressed = _final_relic_picks.has(id)
		button.toggled.connect(func(on: bool):
			if on and not _final_relic_picks.has(id):
				_final_relic_picks.append(id)
			elif not on:
				_final_relic_picks.erase(id))
		relic_grid.add_child(button)

	var buttons := HBoxContainer.new()
	buttons.alignment = BoxContainer.ALIGNMENT_CENTER
	buttons.add_theme_constant_override("separation", 12)
	buttons.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	_final_start = _make_button("ENDBOSS STARTEN", _start_final_test)
	buttons.add_child(_final_start)
	_final_test_page.add_child(buttons)
	_refresh_final_test()

func _on_final_pick(on: bool, species: String) -> void:
	if not on:
		_final_picks.erase(species)
	elif not _final_picks.has(species):
		_final_picks.append(species)
		if _final_picks.size() > FINAL_TEST_TEAM:
			# löst toggled(false) aus, das räumt die Liste nicht doppelt ab
			var oldest: String = _final_picks.pop_front()
			_final_buttons[oldest].button_pressed = false
	_refresh_final_test()

func _make_final_level_button(step: int) -> Button:
	var button := _make_button("%+d" % step, func():
		_final_level = clampi(_final_level + step, 1, 99)
		_refresh_final_test())
	button.custom_minimum_size = TROPHY_STEP_SIZE
	return button

func _make_final_trophy_button(slot: int, stat: String, step: int) -> Button:
	var button := _make_button("%+d" % step, func():
		_final_trophies[slot][stat] = maxi(_final_trophies[slot][stat] + step, 0)
		_refresh_final_test())
	button.custom_minimum_size = FINAL_STEP_SIZE
	return button

## Fähigkeiten pro Team-Platz: oben wird der Platz gewählt, darunter liegen alle lernbaren Fähigkeiten
## (Pool, Meilensteine, Kopfgelder, Couverts) als Schalter. Höchstens Skills.MAX_SKILLS, die älteste fliegt raus.
func _build_final_skill_picker(list: VBoxContainer) -> void:
	list.add_child(_make_header("Fähigkeiten (bis zu %d pro Monster, keine gewählt = zufälliges Deck)" % Skills.MAX_SKILLS))
	var slots := HBoxContainer.new()
	slots.add_theme_constant_override("separation", 8)
	list.add_child(slots)
	for slot in FINAL_TEST_TEAM:
		var slot_button := _make_toggle_button("")
		slot_button.custom_minimum_size = Vector2(BUTTON_SIZE.x * 2, BUTTON_SIZE.y)
		slot_button.pressed.connect(func():
			_final_skill_slot = slot
			_refresh_final_test())
		slots.add_child(slot_button)
		_final_skill_slot_buttons.append(slot_button)
	slots.add_child(_make_button("LEEREN", func():
		_final_skill_picks[_final_skill_slot].clear()
		_refresh_final_test()))

	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size.y = FINAL_SKILL_LIST_HEIGHT
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	list.add_child(scroll)
	DragScroll.attach(scroll)
	var grid := GridContainer.new()
	grid.columns = 5
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 8)
	scroll.add_child(grid)
	for skill_name in _final_skill_pool():
		var skill: Dictionary = Skills.get_skill(skill_name)
		var button := _make_toggle_button(tr(skill_name))
		button.custom_minimum_size = FINAL_SKILL_BUTTON_SIZE
		button.clip_text = true
		button.tooltip_text = tr(skill_name) + "\n" + tr(ColorMap.get_combo(skill.get("nature", 0)).get("label", ""))
		var color = ColorMap.get_combo(skill.get("nature", 0)).get("color", "")
		if color != "":
			button.add_theme_color_override("font_color", Color(color))
		button.toggled.connect(_on_final_skill_toggled.bind(skill_name))
		_final_skill_buttons[skill_name] = button
		grid.add_child(button)

## Alle Fähigkeiten, die ein Monster im Run lernen kann, nach übersetztem Namen sortiert
func _final_skill_pool() -> Array:
	var names := []
	for skill in Skills.pool_skills() + Skills.milestone_skills + Skills.bounty_skills + Skills.reward_skills:
		if not names.has(skill.name):
			names.append(skill.name)
	names.sort_custom(func(a, b): return tr(a).naturalnocasecmp_to(tr(b)) < 0)
	return names

func _on_final_skill_toggled(on: bool, skill_name: String) -> void:
	var picks: Array = _final_skill_picks[_final_skill_slot]
	if on and not picks.has(skill_name):
		picks.append(skill_name)
		if picks.size() > Skills.MAX_SKILLS:
			picks.pop_front()
	elif not on:
		picks.erase(skill_name)
	_refresh_final_test()

func _refresh_final_test() -> void:
	_final_level_label.text = str(_final_level)
	for slot in FINAL_TEST_TEAM:
		var species: String = _final_picks[slot] if slot < _final_picks.size() else ""
		var species_name: String = Helper.mon_display_name(species) if species != "" else "—"
		_final_slot_labels[slot].text = "%d: %s" % [slot + 1, species_name]
		for stat in _final_trophy_labels[slot]:
			_final_trophy_labels[slot][stat].text = "%d" % _final_trophies[slot][stat]
		var count: int = _final_skill_picks[slot].size()
		_final_skill_slot_buttons[slot].text = "FÄHIGKEITEN %d: %s (%s)" % [slot + 1, species_name.to_upper(),
			"%d/%d" % [count, Skills.MAX_SKILLS] if count > 0 else "ZUFÄLLIG"]
		_final_skill_slot_buttons[slot].set_pressed_no_signal(slot == _final_skill_slot)
		_final_skill_slot_buttons[slot].modulate = Color.WHITE if slot == _final_skill_slot else UNPICKED_COLOR
	# Schalter zeigen die Fähigkeiten des gerade gewählten Platzes
	var current: Array = _final_skill_picks[_final_skill_slot]
	for skill_name in _final_skill_buttons:
		var button: Button = _final_skill_buttons[skill_name]
		button.set_pressed_no_signal(current.has(skill_name))
		button.modulate = Color.WHITE if current.has(skill_name) else UNPICKED_COLOR
	_final_start.disabled = _final_picks.size() < FINAL_TEST_TEAM

func _start_final_test() -> void:
	# letztes Biom: Endboss, Biom-Skills für die Decks und Biom-Stufe der Bosse
	State.map_level = Map.map_settings.size() - 1
	State.biome_fight_index = 0
	State.current_map_position = State.NO_MAP_POSITION
	# Endboss auf der gewählten Stufe (+ level_bonus), wie am Ende eines Runs, in dem man gleichauf liegt
	Map.boss_ref_half = (_final_level - State.INITIAL_LEVEL) * 2
	for mon in State.mons:
		Items.return_items(mon)
	var team: Array[Monster] = []
	for slot in _final_picks.size():
		team.append(_final_test_mon(_final_picks[slot], _final_trophies[slot], _final_skill_picks[slot]))
	State.mons = team
	# eigene Relikte wie gewählt (on_add der neuen läuft über add_relic)
	for id in State.relics.duplicate():
		if not _final_relic_picks.has(id) and not Relics.SETTINGS_ONLY_RELICS.has(id):
			Relics.remove_relic(id)
	for id in _final_relic_picks:
		Relics.add_relic(id)
	State.is_map_boss = false
	State.is_boss_fight = true
	State.is_final_boss = true
	DebugSettings.next_enemy_count = 0
	DebugSettings.next_boss_relics = null
	DebugSettings.next_boss_trophies = null
	Map.pending_enemies = Map.roll_boss_enemies(0, true)
	Map.pending_relics = _final_boss_relic_picks.duplicate() if not _final_boss_relic_picks.is_empty() \
		else BossRelics.random_final_relics()
	_change_scene(BATTLE_PATH)

## Monster für den Endboss-Test: Dreier-Kombi (falls gewählt) vor dem Deck, damit die Karten dazu wach sind.
## Gewählte Fähigkeiten ersetzen das zufällige Deck. Trophäen zählen wie im letzten Biom (DebugSettings.trophy_bonus).
func _final_test_mon(species: String, trophies: Dictionary, skill_names: Array) -> Monster:
	var meta: Dictionary = Monmap.mon_metainfos_by_name(species)
	var mon := Monster.new(_final_level, meta)
	if _final_chaos.button_pressed:
		var missing: Array = Enums.MON_TYPES.values()
		missing.shuffle()
		for element in missing:
			mon.gain_element(element)
	if skill_names.is_empty():
		Helper.roll_wild_skills(mon, meta)
		Helper.add_egg_skill(mon)
	else:
		for skill_name in skill_names:
			var skill: Dictionary = Skills.get_skill(skill_name)
			if not skill.is_empty():
				mon._skills.append(skill)
	mon.unlock_skills()
	mon._initial_moves = Monster.BASE_MOVES
	var bonus: int = DebugSettings.trophy_bonus(State.map_level)
	for stat in trophies:
		if trophies[stat] > 0:
			mon.add_gem(stat, bonus * trophies[stat], trophies[stat])
	return mon

# ─────────────────────────
# Spielstand löschen

## Sicherheitsabfrage: erst JA, LÖSCHEN setzt den Spielstand zurück
func _build_reset_page() -> void:
	_reset_page = VBoxContainer.new()
	_reset_page.add_theme_constant_override("separation", 12)
	add_footer(_reset_page)

	_reset_page.add_child(_make_header("Spielstand wirklich löschen?"))
	var info := Label.new()
	info.text = "Gefangene Monster, freigeschaltete Ei-Attacken, Meilensteine, Boss Tränen und der laufende Run sind danach weg.\nDas Spiel startet neu bei der Ei-Auswahl. Einstellungen bleiben erhalten."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size.x = 600
	info.add_theme_color_override("font_color", IronPlate.TEXT_COLOR)
	_reset_page.add_child(info)

	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	row.add_child(_make_button("ZURÜCK", _show_page.bind(_main)))
	var confirm := _make_button("JA, LÖSCHEN", _reset_save)
	confirm.add_theme_color_override("font_color", ACCENT)
	row.add_child(confirm)
	_reset_page.add_child(row)

func _reset_save() -> void:
	SaveManager.reset_game()
	State.reset()
	State.boss_shards = 0
	_change_scene(SELECTION_PATH)
