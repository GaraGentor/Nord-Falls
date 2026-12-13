class_name Difficulty
extends RefCounted

## Schwierigkeitsstufen: vor dem Ei-Wurf in der Ei-Auswahl mit < und > gewählt (Beschreibung im ModeDialog), gelten für den ganzen Run
## (State.difficulty, wird mit dem Run gespeichert). Jede Stufe enthält alle Effekte der Stufen darunter, nur die
## Easy-Relikte gibt es allein auf Stufe 0.
##
## Freischalten: anfangs ist nur Stufe 0 offen. Wer den Endboss auf der höchsten offenen Stufe besiegt, schaltet die
## nächste frei (on_final_boss_beaten). Der Endlos-Modus (Endless) ist immer frei.
##
##   0 Leicht       Easy-Relikte (alle Werte, alle Fähigkeiten, Gegner-HP) gelten als gesammelt
##   1 Fordernd     ohne Easy-Relikte, Boss-Kämpfe haben ein Boss-Relikt mehr
##   2 Hart         Laden, Trainer und Lagerfeuer kosten PRICE_FACTOR mal so viel
##   3 Brutal       Gegner +ENEMY_LEVEL_BONUS Stufe
##   4 Gnadenlos    in normalen Kämpfen ab und zu ein Gegner mehr (EXTRA_ENEMY_CHANCE, höchstens 3)
##   5 Giga         Gegnerstufe folgt dem kampfreichsten Pfad statt den eigenen Kämpfen (sonst "Gleiche Wilde Monster
##                  Level", battle.gd _generate_battle)

const MAX := 5
## Übersetzungs-Keys der Effekte, die auf dieser Stufe dazukommen (Index = Stufe)
const EFFECTS := [
	["DIFFICULTY_EFFECT_EASY_RELICS"],
	["DIFFICULTY_EFFECT_NO_EASY_RELICS", "DIFFICULTY_EFFECT_BOSS_RELIC"],
	["DIFFICULTY_EFFECT_PRICES"],
	["DIFFICULTY_EFFECT_ENEMY_LEVEL"],
	["DIFFICULTY_EFFECT_EXTRA_ENEMY"],
	["DIFFICULTY_EFFECT_SAME_LEVELS"],
]
## Farbe pro Stufe (Auswahl, Endbildschirm): von ruhig zu glühend
const COLORS := [
	Color(0.55, 0.85, 0.5),
	Color(0.75, 0.85, 0.45),
	Color(0.95, 0.8, 0.4),
	Color(0.95, 0.6, 0.3),
	Color(0.95, 0.4, 0.3),
	Color(0.85, 0.35, 0.95),
]
const PRICE_FACTOR := 1.25
const ENEMY_LEVEL_BONUS := 1
const EXTRA_ENEMY_CHANCE := 0.25
const EXTRA_ENEMY_MAX := 3

const UNLOCK_KEY := "difficulty_unlocked"
const SELECTED_KEY := "difficulty"

## Stufe des laufenden Runs
static func current() -> int:
	return clampi(int(State.difficulty), 0, MAX)

static func name_key(level: int) -> String:
	return "DIFFICULTY_NAME_%d" % level

static func color(level: int) -> Color:
	return COLORS[clampi(level, 0, MAX)]

# ─────────────────────────
# Effekte (alle abhängig von der Stufe des laufenden Runs)

## Stufe 0: die Easy-Relikte (Relics.EASY_MODE_RELICS) gelten als gesammelt
static func easy_relics() -> bool:
	return current() == 0

## Boss-Relikte zusätzlich pro Boss-Kampf (Biom-Boss, Boss-Feld, Endboss)
static func extra_boss_relics() -> int:
	return 1 if current() >= 1 else 0

## Faktor auf alle Preise in Essenz (Laden, Trainer), das Lagerfeuer heilt pro Essenz entsprechend weniger
static func price_factor() -> float:
	return PRICE_FACTOR if current() >= 2 else 1.0

static func price(amount: int) -> int:
	return ceili(amount * price_factor())

## Stufen, die normale Gegner und Bosse zusätzlich haben (nicht die Einstiegskämpfe)
static func enemy_level_bonus() -> int:
	return ENEMY_LEVEL_BONUS if current() >= 3 else 0

## Chance auf einen zusätzlichen Gegner in normalen Kämpfen
static func extra_enemy_chance() -> float:
	return EXTRA_ENEMY_CHANCE if current() >= 4 else 0.0

## "Gleiche Wilde Monster Level" (Standard): Gegnerstufe läuft mit jedem Kampf mit. Nur auf Giga richtet sie sich
## stattdessen nach der Referenz des kampfreichsten Pfads (Map._plan_ref_levels), egal welchen Pfad man nimmt.
## Die Lauf-Simulation (tools/battle_sim, Option same-levels) kann das auch auf Giga erzwingen.
static func same_wild_levels() -> bool:
	return current() < 5 or DebugSettings.same_wild_levels_forced()

# ─────────────────────────
# Freischaltung und Auswahl (Spielstand)

## Höchste freigeschaltete Stufe
static func unlocked() -> int:
	return clampi(int(SaveManager.save_data.get(UNLOCK_KEY, 0)), 0, MAX)

static func is_unlocked(level: int) -> bool:
	return level >= 0 and level <= unlocked()

## Zuletzt gewählte Stufe (Ei-Auswahl), nie über der freigeschalteten
## Endlos-Modus: immer Leicht, die gespeicherte Wahl bleibt für den normalen Run erhalten
static func selected() -> int:
	if Endless.active():
		return 0
	return clampi(int(SaveManager.save_data.get(SELECTED_KEY, 0)), 0, unlocked())

static func select(level: int) -> void:
	if not is_unlocked(level):
		return
	SaveManager.save_data[SELECTED_KEY] = level
	SaveManager.save_game()

## Endboss besiegt (battle.gd): auf der höchsten offenen Stufe kommt die nächste dazu.
## Was neu ist, landet in State.run_unlocks (Endbildschirm) und kommt als Text zurück.
static func on_final_boss_beaten() -> Array[String]:
	var news: Array[String] = []
	if current() == unlocked() and current() < MAX:
		SaveManager.save_data[UNLOCK_KEY] = current() + 1
		news.append(TranslationServer.translate("DIFFICULTY_UNLOCKED").format(
			{"name": TranslationServer.translate(name_key(current() + 1))}))
	SaveManager.save_game()
	State.run_unlocks.append_array(news)
	return news
