class_name Endless
extends RefCounted

## Endlos-Modus: in der Ei-Auswahl per Haken über "Ei werfen" wählbar (immer frei), gilt für den ganzen Run
## (State.endless, in der Ei-Auswahl schon beim Umschalten gesetzt).
##
## Ablauf: die ersten FIXED_BIOMES Biome sind wie im normalen Run (Kartengröße, Kampftabellen, Element-Stufen), danach
## geht es endlos weiter, jedes Biom so groß wie das letzte feste (Map.current_settings, Map.encounter_depth).
## Es gibt keinen Endboss und keinen Weltenfresser, jedes Biom endet mit einem normalen Biom-Boss.
## Die Biome dahinter werden zufällig gewürfelt (ensure_biome, 2-3 Elemente, nie zweimal dasselbe hintereinander),
## je Block aus FIXED_BIOMES Biomen auf einmal, damit die Karte den Block zeigen kann. Mit jedem Block (loop) werden
## seltene Arten häufiger (rarity_factor), die Gegnerstufe läuft einfach weiter. Im ganzen Endlos-Run tauchen wilde Monster ab und zu
## mit Skin auf (MonSkins.roll_wild). Die Schwierigkeit ist im Endlos-Modus immer Leicht (Difficulty.selected).
##
## Fortschritt: im ganzen Endlos-Run wird außer Skins nichts freigeschaltet oder gesammelt (unlocks_blocked): keine
## Ei-Attacken, keine Monster-Eier, keine Boss Tränen, kein Kerkermeister, keine Faule-Eier-Ladung, keine Sammlung.
## Runs zählen in einer eigenen Statistik (SaveManager.run_stats). Eier und Biom-Pfad hat er eigene im Spielstand (save_key), die des normalen Runs bleiben.
## Der Run endet nur mit einer Niederlage (oder Aufgabe). Das weiteste Biom steht im Spielstand (BEST_KEY).

const UNLOCK_KEY := "endless_unlocked"
const SELECTED_KEY := "endless"
const BEST_KEY := "endless_best"
## so viele Biome wie im normalen Run, danach endlos weiter in der Größe des letzten davon
const FIXED_BIOMES := 4
## Element-Stufen der Biome dahinter (Map.get_biomes_of_tier)
const ENDLESS_TIERS := [2, 3]
## pro Block: Seltenheit r wird (1 + LOOP_RARITY_STEP * Block)^r mal so häufig (gewöhnlich bleibt gleich)
const LOOP_RARITY_STEP := 0.6
## Größe der Monster-Pools hinter den festen Biomen
const POOL_SIZE := 12

## Immer frei (früher erst nach dem ersten Endboss-Sieg, UNLOCK_KEY steht noch in alten Spielständen)
static func is_unlocked() -> bool:
	return true

## Zuletzt gewählt (Ei-Auswahl)
static func selected() -> bool:
	return is_unlocked() and bool(SaveManager.save_data.get(SELECTED_KEY, false))

static func select(on: bool) -> void:
	SaveManager.save_data[SELECTED_KEY] = on and is_unlocked()
	SaveManager.save_game()

## Läuft gerade ein Endlos-Run (bzw. ist er in der Ei-Auswahl gewählt)?
static func active() -> bool:
	return bool(State.endless) and not Tutorial.run_active

## Schlüssel im Spielstand für Eier und Biom-Pfad: der Endlos-Run hat eigene ("endless_starter_eggs" ...)
static func save_key(base: String) -> String:
	return "endless_" + base if active() else base

## Ist der Run schon hinter den festen Biomen?
static func beyond_fixed() -> bool:
	return active() and State.map_level >= FIXED_BIOMES

## Skins tauchen im ganzen Endlos-Run auf (ab Biom 1)
static func skins_active() -> bool:
	return active()

## Im ganzen Endlos-Run: keine Ei-Attacken (Opfern, Meilensteine, Kopfgelder), keine Monster-Eier, keine Boss Tränen,
## kein Kerkermeister, keine Faule-Eier-Ladung, keine Sammlung. Nur Skins (MonSkins) gibt es.
static func unlocks_blocked() -> bool:
	return active()

## Block hinter den festen Biomen: 0 = noch in den festen, 1 = erster Block dahinter, ...
static func loop() -> int:
	if not beyond_fixed():
		return 0
	@warning_ignore("integer_division")
	return (State.map_level - FIXED_BIOMES) / FIXED_BIOMES + 1

## Gewicht-Faktor einer Seltenheit beim Würfeln wilder Arten (Map.pick_wild_species)
static func rarity_factor(rarity: int) -> float:
	var current := loop()
	if current <= 0:
		return 1.0
	return pow(1.0 + LOOP_RARITY_STEP * current, rarity)

## Erstes Biom des Blocks, in dem das aktuelle liegt (Karte zeigt den ganzen Block)
static func block_start() -> int:
	return State.map_level - (State.map_level - FIXED_BIOMES) % FIXED_BIOMES

## Hinter den festen Biomen: fehlt das aktuelle Biom, kommt der ganze Block dazu (zufällige Biome und Pools)
static func ensure_biome() -> void:
	if not active() or State.biome_path.size() > State.map_level:
		return
	var end := block_start() + FIXED_BIOMES
	while State.biome_path.size() < end:
		var previous: int = State.biome_path.back() if not State.biome_path.is_empty() else 0
		var biome := _roll_biome(previous)
		State.biome_path.append(biome)
		State.biome_pools.append(_roll_pool(biome))

## Zufälliges Biom mit 2-3 Elementen, nie dasselbe wie davor
static func _roll_biome(previous: int) -> int:
	var candidates := []
	for tier in ENDLESS_TIERS:
		candidates.append_array(Map.get_biomes_of_tier(tier))
	candidates = candidates.filter(func(mask): return mask != previous)
	return candidates.pick_random()

static func _roll_pool(biome: int) -> Array[String]:
	var candidates := Map.wild_species()
	var elements = Enums.MON_TYPES.values().filter(func(element): return biome & element)
	elements.shuffle()
	var pool: Array[String] = []
	while pool.size() < POOL_SIZE and not candidates.is_empty():
		var element = elements[pool.size() % elements.size()] if not elements.is_empty() else 0
		var matching := candidates.filter(func(meta): return meta.initial_type & element)
		var meta: Dictionary = (matching if not matching.is_empty() else candidates).pick_random()
		pool.append(meta.name)
		candidates.erase(meta)
	return pool

## Nummer des aktuellen Bioms, durchgezählt (1 = erstes Biom des Runs)
static func biome_number() -> int:
	return State.map_level + 1

## Weitestes Biom im Spielstand festhalten (Run-Ende)
static func record_depth() -> void:
	if not active():
		return
	var reached := State.map_level + 1
	if reached > int(SaveManager.save_data.get(BEST_KEY, 0)):
		SaveManager.save_data[BEST_KEY] = reached
		SaveManager.save_game()

static func best() -> int:
	return int(SaveManager.save_data.get(BEST_KEY, 0))
