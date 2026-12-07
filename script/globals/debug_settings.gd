extends Node

## Einstellungen des Debug-Menüs in einer eigenen Datei, unabhängig von den Spielständen.
## Fertige Builds ignorieren die Datei und nutzen immer die Standardwerte.

const PATH := "user://debug_settings.json"
const STATS := ["hp", "atk", "s_atk", "def", "speed"]
const MAX_RESERVED := 100
## Globales Wachstum pro Stufe (Mon._base_stat), skaliert den Zuwachs aller Werte aller Monster im gleichen Verhältnis:
## FULL_GROWTH = voller Zuwachs aus der BST, 0 = kein Wachstum, halber Wert = halber Zuwachs, doppelter = doppelter.
## Stufe 1 bleibt immer gleich. Standard ist DEFAULT_GROWTH (ein Viertel des vollen Zuwachses).
const FULL_GROWTH := 8.0
const DEFAULT_GROWTH := 2.0
## Bereich und kleinster Schritt im Debug-Menü
const GROWTH_RANGE := [0.0, 100.0]
const GROWTH_STEP := 0.5
## Die Datei ist nach Kampfmodus gegliedert, weil der Branch new-conzept dieselbe Datei nutzt. Hier gibt es nur diesen Modus.
const MODE := "classic"

## Einstellungen rund um den Schaden (Skills.calc_damage rechnet mit festen Werten, siehe Skills "Schadensformel"):
## level_offset 0 = Werte linear zur Stufe, hp_scale 2 = doppelte KP (längere Kämpfe).
const DAMAGE_DEFAULTS := {"level_offset": 0.0, "hp_scale": 2.0}
## [min, max, Schritt] pro Zahlen-Einstellung
const DAMAGE_RANGES := {
	"level_offset": [0.0, 50.0, 1.0],
	"hp_scale": [0.5, 6.0, 0.25],
}

## Standard: so viel Prozent der BST gehören fest einem Wert (der Rest wird wie gewohnt verteilt)
const DEFAULT_RESERVED := {"hp": 20}
## Kampfmodus -> Wert -> Prozent der BST, die fest diesem Wert gehören (fehlt = DEFAULT_RESERVED)
var _reserved := {}
## Kampfmodus -> globales Wachstum pro Stufe (fehlt = DEFAULT_GROWTH)
var _growth := {}
## Kampfmodus -> Einstellungen der Schadensformel (fehlende Keys = DAMAGE_DEFAULTS)
var _damage := {}
## Vorübergehende Einstellungen für die Simulation (with_damage_settings), null = gespeicherte nutzen
var _damage_override = null
## alles aus der Datei, auch Einträge, die dieser Branch nicht kennt
var _other := {}

## IDs der Relics, die im Debug-Menü ausgeschaltet wurden (siehe Relics.is_active)
var _disabled_relics := []

## Trophäen-Bonus pro Biom-Tiefe in festen Punkten auf den Wert, gilt für alle Arten gleich (Feld, Beute, Shop, Bosse).
## Leer = DEFAULT_TROPHY_BONUS, im Debug-Menü pro Biom änderbar.
const DEFAULT_TROPHY_BONUS := [3, 4, 4, 5, 5]
const TROPHY_BONUS_RANGE := [0, 200]
var _trophy_bonus: Array = []
## Tragen Bosse (Boss-Felder und Biom-Bosse) zusätzlich Trophäen? Standard: nein, im Debug-Menü einschaltbar.
const DEFAULT_BOSS_TROPHIES := false
var _boss_trophies := DEFAULT_BOSS_TROPHIES

## Kampf-Cheats (Schalter im Debug-Menü, gespeichert): Knöpfe oben rechts im Kampf (BattleDebugButtons) für einen
## Sofortsieg und für die sichere Fangchance
var _win_button := false
var _catch_button := false
## Prototyp kompakte Kartenhand (CardHand.compact): Schalter im Debug-Menü zeigt einen Knopf im Kampf,
## der Knopf schaltet zwischen alter und kompakter Hand um (beides gespeichert)
var _compact_hand_button := false
var _compact_hand := false
## Kampf-Hintergrund durchschalten (Knopf im Kampf, BattleDebugButtons), zum Testen der Biom-Hintergründe
var _background_button := false
## Karte: jedes Feld betretbar (Schalter im Debug-Menü, gespeichert)
var _free_walk := false
## Karte: Gegner jedes Kampf- und Boss-Felds unter dem Feld anzeigen (Art, Stufe, Seltenheit, Klick = Attacken)
var _fight_preview := false
## Karte: Knopf neben DEBUG, der die Karte des Bioms neu würfelt
var _reroll_button := false
## Gegner: "Gleiche Wilde Monster Level" (Schalter im Debug-Menü, gespeichert). Die Gegnerstufe wächst wie ein Team,
## das jeden Gegner besiegt: jeder Kampf hebt die Stufe der nächsten Gegner um einen halben Level pro Gegner
## (battle.gd _generate_battle), statt der Referenz des kampfreichsten Pfads (Map._plan_ref_levels).
## Standardmäßig an, auch in fertigen Builds; im Debug-Menü abschaltbar.
const DEFAULT_SAME_WILD_LEVELS := true
var _same_wild_levels := DEFAULT_SAME_WILD_LEVELS
## Fangchance gerade auf 100 % (Knopf im Kampf). Gilt nur, solange der Fang-Knopf im Debug-Menü an ist, nicht gespeichert.
var sure_catch := false

## Im Debug-Menü gewählte Gegnerzahl für den nächsten Kampf, 0 = wie im normalen Spiel. Wird nicht gespeichert.
var next_enemy_count := 0
## Im Debug-Menü gewählte Boss-Relikte (Array von IDs) des nächsten Boss-Kampfs und Trophäen
## (Stat-Key -> Anzahl) für jeden seiner Bosse, null = wie im normalen Spiel. Werden nicht gespeichert.
var next_boss_relics = null
var next_boss_trophies = null

func _ready() -> void:
	if not OS.is_debug_build() or not FileAccess.file_exists(PATH):
		return
	var parsed = JSON.parse_string(FileAccess.get_file_as_string(PATH))
	if parsed is Dictionary:
		_other = parsed
		_reserved.merge(parsed.get("reserved_stats", {}), true)
		_growth.merge(parsed.get("growth_per_level", {}), true)
		_damage.merge(parsed.get("damage_formula", {}), true)
		_disabled_relics = parsed.get("disabled_relics", [])
		_trophy_bonus = parsed.get("trophy_bonus", [])
		_boss_trophies = bool(parsed.get("boss_trophies", DEFAULT_BOSS_TROPHIES))
		_win_button = bool(parsed.get("battle_win_button", false))
		_catch_button = bool(parsed.get("battle_catch_button", false))
		_compact_hand_button = bool(parsed.get("battle_compact_hand_button", false))
		_compact_hand = bool(parsed.get("battle_compact_hand", false))
		_background_button = bool(parsed.get("battle_background_button", false))
		_free_walk = bool(parsed.get("map_free_walk", false))
		_fight_preview = bool(parsed.get("map_fight_preview", false))
		_reroll_button = bool(parsed.get("map_reroll_button", false))
		_same_wild_levels = bool(parsed.get("same_wild_levels", DEFAULT_SAME_WILD_LEVELS))

func save() -> void:
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if file:
		# fremde Einträge (z. B. "growth_stats" vom Branch new-conzept) bleiben erhalten
		var data := _other.duplicate()
		data.merge({"reserved_stats": _reserved, "growth_per_level": _growth, "damage_formula": _damage, "disabled_relics": _disabled_relics,
			"trophy_bonus": _trophy_bonus, "boss_trophies": _boss_trophies,
			"battle_win_button": _win_button, "battle_catch_button": _catch_button,
			"battle_compact_hand_button": _compact_hand_button, "battle_compact_hand": _compact_hand, "battle_background_button": _background_button, "map_free_walk": _free_walk,
			"map_fight_preview": _fight_preview, "map_reroll_button": _reroll_button, "same_wild_levels": _same_wild_levels}, true)
		file.store_string(JSON.stringify(data))

func is_relic_disabled(id: String) -> bool:
	return _disabled_relics.has(id)

func set_relic_disabled(id: String, disabled: bool) -> void:
	_disabled_relics.erase(id)
	if disabled:
		_disabled_relics.append(id)
	save()

# ─────────────────────────
# Trophäen

## Bonus einer Trophäe in dieser Biom-Tiefe (0-4) für alle Arten, ohne eigenen Wert gilt DEFAULT_TROPHY_BONUS
func trophy_bonus(depth: int) -> int:
	var defaults: Array = DEFAULT_TROPHY_BONUS
	depth = clampi(depth, 0, defaults.size() - 1)
	if depth < _trophy_bonus.size():
		return int(_trophy_bonus[depth])
	return defaults[depth]

func set_trophy_bonus(depth: int, value: int) -> void:
	var defaults: Array = DEFAULT_TROPHY_BONUS
	if _trophy_bonus.size() != defaults.size():
		var filled := []
		for i in defaults.size():
			filled.append(trophy_bonus(i))
		_trophy_bonus = filled
	_trophy_bonus[clampi(depth, 0, defaults.size() - 1)] = clampi(value, TROPHY_BONUS_RANGE[0], TROPHY_BONUS_RANGE[1])
	save()

func reset_trophy_bonus() -> void:
	_trophy_bonus = []
	save()

func boss_trophies_enabled() -> bool:
	return _boss_trophies

func set_boss_trophies_enabled(on: bool) -> void:
	_boss_trophies = on
	save()

## Nur in Debug-Builds: fertige Builds zeigen keine Kampf-Cheats
func win_button_enabled() -> bool:
	return OS.is_debug_build() and _win_button

func set_win_button_enabled(on: bool) -> void:
	_win_button = on
	save()

## Prototyp kompakte Kartenhand: Knopf im Kampf (nur Debug-Builds, gespeichert)
func compact_hand_button_enabled() -> bool:
	return OS.is_debug_build() and _compact_hand_button

func set_compact_hand_button_enabled(on: bool) -> void:
	_compact_hand_button = on
	save()

## Knopf im Kampf, der den Hintergrund durchschaltet (nur Debug-Builds, gespeichert)
func background_button_enabled() -> bool:
	return OS.is_debug_build() and _background_button

func set_background_button_enabled(on: bool) -> void:
	_background_button = on
	save()

## Kompakte Hand gerade an? Nur solange der Knopf im Debug-Menü an ist.
func compact_hand_enabled() -> bool:
	return compact_hand_button_enabled() and _compact_hand

func set_compact_hand_enabled(on: bool) -> void:
	_compact_hand = on
	save()

## Karte: jedes Feld betretbar, unabhängig von den Wegen (nur Debug-Builds, gespeichert)
func free_walk_enabled() -> bool:
	return OS.is_debug_build() and _free_walk

func set_free_walk_enabled(on: bool) -> void:
	_free_walk = on
	save()

## Karte: Gegner-Vorschau unter den Kampf- und Boss-Feldern (nur Debug-Builds, gespeichert)
func fight_preview_enabled() -> bool:
	return OS.is_debug_build() and _fight_preview

func set_fight_preview_enabled(on: bool) -> void:
	_fight_preview = on
	save()

## Karte: Knopf "KARTE NEU" neben dem Debug-Knopf (nur Debug-Builds, gespeichert)
func reroll_button_enabled() -> bool:
	return OS.is_debug_build() and _reroll_button

func set_reroll_button_enabled(on: bool) -> void:
	_reroll_button = on
	save()

## Gegner: Stufe wächst mit den Gegnern der bisherigen Kämpfe statt nach dem kampfreichsten Pfad
## (Standard, gilt auch in fertigen Builds; im Debug-Menü abschaltbar, gespeichert)
func same_wild_levels_enabled() -> bool:
	return _same_wild_levels

func set_same_wild_levels_enabled(on: bool) -> void:
	_same_wild_levels = on
	save()

func catch_button_enabled() -> bool:
	return OS.is_debug_build() and _catch_button

func set_catch_button_enabled(on: bool) -> void:
	_catch_button = on
	if not on:
		sure_catch = false
	save()

## Fang klappt sicher (Fang-Knopf im Kampf eingeschaltet)
func catches_for_sure() -> bool:
	return sure_catch and catch_button_enabled()

## Gewählte Gegnerzahl, sonst usual_count. Die Wahl gilt nur für einen Kampf.
func take_enemy_count(usual_count: int) -> int:
	var count := next_enemy_count if next_enemy_count > 0 else usual_count
	next_enemy_count = 0
	return count

## Gewählte Boss-Relikte oder null, gilt nur für einen Kampf
func take_boss_relics():
	var relics = next_boss_relics
	next_boss_relics = null
	return relics

## Gewählte Boss-Trophäen oder null, gilt nur für einen Kampf
func take_boss_trophies():
	var trophies = next_boss_trophies
	next_boss_trophies = null
	return trophies

## Reservierter Anteil eines Werts in Prozent
func reserved(stat: String) -> int:
	return int(_reserved.get(MODE, DEFAULT_RESERVED).get(stat, 0))

func reserved_total() -> int:
	var total := 0
	for stat in STATS:
		total += reserved(stat)
	return total

## Über alle Werte hinweg kann höchstens die ganze BST reserviert werden
func set_reserved(stat: String, percent: int) -> void:
	var others := reserved_total() - reserved(stat)
	if not _reserved.has(MODE):
		_reserved[MODE] = DEFAULT_RESERVED.duplicate()
	_reserved[MODE][stat] = clampi(percent, 0, MAX_RESERVED - others)
	save()

func reset_reserved() -> void:
	_reserved.erase(MODE)
	save()

## Anteil an der BST nach Reserve: fester Teil plus der übliche Anteil am Rest.
## Beispiel: 40 % KP reserviert, üblicher KP-Anteil 15 % -> 0,4 + 0,6 * 0,15 = 49 %.
func effective_share(stat: String, usual_share: float) -> float:
	return reserved(stat) / 100.0 + (1.0 - reserved_total() / 100.0) * usual_share

## Globales Wachstum pro Stufe (fehlt = DEFAULT_GROWTH)
func growth() -> float:
	return float(_growth.get(MODE, DEFAULT_GROWTH))

func set_growth(value: float) -> void:
	_growth[MODE] = clampf(snappedf(value, GROWTH_STEP), GROWTH_RANGE[0], GROWTH_RANGE[1])
	save()

func reset_growth() -> void:
	_growth.erase(MODE)
	save()

## Faktor auf den vollen Zuwachs pro Stufe. Beispiel: bei 8 (FULL_GROWTH) bekommt ATK +10 und Initiative +20 pro Stufe,
## bei 4 dann +5 und +10, beim Standard 2 noch +2,5 und +5, bei 0 nichts mehr.
func growth_factor() -> float:
	return growth() / FULL_GROWTH

## Faktor einer Stufe auf den Wert von Stufe 1 (Mon._base_stat).
## Ohne Sockel wächst er linear (Stufe 10 = 10x Stufe 1). Mit Sockel ist er so normiert, dass die Startstufe gleich bleibt,
## danach wächst er langsamer: bei Sockel 10 hat Stufe 7 nur 17/15 der Werte von Stufe 5 statt 7/5.
func level_scale(level: int) -> float:
	var offset := float(damage_setting("level_offset"))
	var curve := float(level)
	if offset > 0.0:
		var start := float(State.INITIAL_LEVEL)
		curve = start * (level + offset) / (start + offset)
	return 1.0 + (curve - 1.0) * growth_factor()

# ─────────────────────────
# Schadensformel

func damage_setting(key: String):
	if _damage_override != null:
		return _damage_override.get(key, DAMAGE_DEFAULTS[key])
	return _damage.get(MODE, {}).get(key, DAMAGE_DEFAULTS[key])

## Alle Einstellungen der Schadensformel, fehlende mit Standardwerten
func damage_settings() -> Dictionary:
	var values := DAMAGE_DEFAULTS.duplicate()
	var saved: Dictionary = _damage.get(MODE, {})
	# ältere Dateien enthalten noch Einstellungen der entfernten Formeln, die zählen nicht mehr
	for key in values:
		values[key] = saved.get(key, values[key])
	return values

## Rechnet fn mit anderen Einstellungen, ohne sie zu speichern (für die Simulation im Debug-Menü)
func with_damage_settings(values: Dictionary, fn: Callable):
	var previous = _damage_override
	_damage_override = values
	var result = fn.call()
	_damage_override = previous
	return result

func set_damage_setting(key: String, value) -> void:
	if DAMAGE_RANGES.has(key):
		var r: Array = DAMAGE_RANGES[key]
		value = clampf(snappedf(float(value), r[2]), r[0], r[1])
	if not _damage.has(MODE):
		_damage[MODE] = {}
	_damage[MODE][key] = value
	save()

func set_damage_settings(values: Dictionary) -> void:
	_damage[MODE] = values.duplicate()
	save()

func reset_damage() -> void:
	_damage.erase(MODE)
	save()

func hp_scale() -> float:
	return float(damage_setting("hp_scale"))
