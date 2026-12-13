extends Node

enum PATH_TYPE {
	COMBAT = 0,
	BOSS,
	CAMP,
	SHOP,
	TRAINER,
	JAILER,
	EVENT,
	TREASURE,
	GEM,
	# Rastlager am Ende jedes Pfads vor dem Boss: Ausruhen, Laden und Trainer (hub_camp.gd)
	HUB,
}

class path:
	var _type = PATH_TYPE.COMBAT
	var _pos = Vector3.ZERO
	var _path = []
	var _ui_item = null
	# Gegner dieses Felds, stehen seit dem Betreten des Bioms fest (generate_encounters). Stufe und Aktionen kommen erst im Kampf.
	var _enemies: Array[Monster] = []
	# Boss-Felder: Boss-Relikte des Kampfs (BossRelics), ebenfalls seit dem Betreten des Bioms bekannt
	var _boss_relics: Array = []
	var _name_map = {
		0: "COMBAT",
		1: "BOSS",
		2: "CAMP",
		3: "SHOP",
		4: "TRAINER",
		5: "JAILER",
		6: "EVENT",
		7: "TREASURE",
		8: "GEM",
		9: "HUB",
	}

	func _init(pos: Vector3):
		_pos = pos
	
	func get_name() -> String:
		return _name_map[_type]

# Icon pro Feldtyp, auf der Karte und in der Legende (world_map.gd, map_legend.gd)
const ICONS := {
	PATH_TYPE.COMBAT: preload("res://assets/ui/map/node_combat.svg"),
	PATH_TYPE.BOSS: preload("res://assets/ui/map/node_boss.svg"),
	PATH_TYPE.CAMP: preload("res://assets/ui/map/node_camp.svg"),
	PATH_TYPE.HUB: preload("res://assets/ui/map/node_hub.svg"),
	PATH_TYPE.SHOP: preload("res://assets/ui/map/node_shop.svg"),
	PATH_TYPE.TRAINER: preload("res://assets/ui/map/node_trainer.svg"),
	PATH_TYPE.JAILER: preload("res://assets/ui/map/node_jailer.svg"),
	PATH_TYPE.EVENT: preload("res://assets/ui/map/node_event.svg"),
	PATH_TYPE.TREASURE: preload("res://assets/ui/map/node_treasure.svg"),
	PATH_TYPE.GEM: preload("res://assets/ui/map/node_gem.svg"),
}

# Übersetzungs-Key des Feldnamens (MAP_NODE_COMBAT ...), die Beschreibung hängt "_DESC" an
func type_label(type: PATH_TYPE) -> String:
	return "MAP_NODE_" + PATH_TYPE.keys()[type]

var max_rows = 8
var max_cols = 3
#var path = 

var map_settings = {
	0: {"paths":6, "special_nodes": 1, "bosses": [], "lines": 1, "tresures": [4], "shops": [], "trainers": [], "jailer": [], "gems": [3]},
	1: {"paths":8, "special_nodes": 2, "bosses": [3], "lines": 2, "tresures": [1], "shops": [], "trainers": [5], "jailer": [], "gems": [6]},
	2: {"paths":11, "special_nodes": 3, "bosses": [5], "lines": 2, "tresures": [2], "shops": [6], "trainers": [], "jailer": [0], "gems": [8]},
	3: {"paths":14, "special_nodes": 4, "bosses": [7], "lines": 3, "tresures": [7], "shops": [5], "trainers": [8], "jailer": [2], "gems": [10]},
	4: {"paths":17, "special_nodes": 6, "bosses": [6,12], "lines": 3, "tresures": [2,8], "shops": [9], "trainers": [], "jailer": [], "gems": [4,14]},
}

enum EVENT_TYPE {
	CAMP = 0,
	WHEEL,
	VOID,
	CONFRONTATION,
	OP_TABLE,
	TELEPORTER,
	ALLIANCE,
	EXCHANGER,
	SOUL_FORGE,
	THREE_CHESTS,
	GRAVEYARD,
	GAMBLER,
}

# Was ein EVENT-Feld auslöst, Wahrscheinlichkeit in Prozent (alle zusammen sollten 100 ergeben).
# Ereignisse, deren Bedingung gerade nicht erfüllt ist (event_available), fallen raus, die übrigen teilen sich den Rest.
var event_chances = {
	EVENT_TYPE.CAMP: 20,
	EVENT_TYPE.WHEEL: 12,
	EVENT_TYPE.VOID: 8,
	EVENT_TYPE.CONFRONTATION: 12,
	EVENT_TYPE.OP_TABLE: 7,
	EVENT_TYPE.TELEPORTER: 6,
	EVENT_TYPE.ALLIANCE: 6,
	EVENT_TYPE.EXCHANGER: 7,
	EVENT_TYPE.SOUL_FORGE: 6,
	EVENT_TYPE.THREE_CHESTS: 8,
	EVENT_TYPE.GRAVEYARD: 4,
	EVENT_TYPE.GAMBLER: 4,
}

## Feld des gerade ausgelösten Ereignisses (world_map.gd call_map_event setzt es vor dem Würfeln).
## Der Teleporter braucht es, weil State.current_map_position erst nach dem Öffnen des Ereignisses weiterrückt.
var event_pos := Vector3(-1, -1, -1)

## Auseinandersetzung (confrontation_event.gd): so viele Gegner mehr als ein Kampf am Ende des Bioms, pro Biom-Tiefe.
## Mehr als CONFRONTATION_MAX_ENEMIES gibt es nie.
const CONFRONTATION_EXTRA_ENEMIES := [0, 1, 1, 1, 1]
const CONFRONTATION_MAX_ENEMIES := 3

## Grundelemente, die gegen das Biom am stärksten sind (Feuer-Biom -> Wasser, Dampf -> Wasser und Erde).
## Ist keins im Vorteil (Chaos), alle Grundelemente.
func counter_elements(biome: int) -> Array:
	var best := 0
	var result := []
	for element in Enums.MON_TYPES.values():
		var score := Skills.element_score(element, biome)
		if score > best:
			best = score
			result = [element]
		elif score == best and score > 0:
			result.append(element)
	return result if not result.is_empty() else Enums.MON_TYPES.values()

## Gegner einer Auseinandersetzung: wilde Arten mit einem Element aus counter_elements, ohne Biom-Element obendrauf,
## gezählt wie am Ende des Bioms plus CONFRONTATION_EXTRA_ENEMIES. Seltenheit wie bei normalen Kämpfen (pick_wild_species).
func roll_confrontation_enemies() -> Array[Monster]:
	var depth := encounter_depth()
	var extra: int = CONFRONTATION_EXTRA_ENEMIES[clampi(depth, 0, CONFRONTATION_EXTRA_ENEMIES.size() - 1)]
	var count := mini(roll_weighted(ENCOUNTERS[depth].counts, 1.0) + extra, CONFRONTATION_MAX_ENEMIES)
	var counters := counter_elements(State.current_biome())
	var pool = wild_species().filter(func(meta): return counters.any(func(element): return meta.initial_type & element)) \
		.map(func(meta): return meta.name)
	var species := []
	var max_rarity: int = Enums.MON_RARITY.LEGENDARY
	for i in count:
		var species_name := pick_wild_species(pool, max_rarity)
		# wie bei normalen Kämpfen: die Begleiter sind nie seltener als das erste Monster
		if i == 0:
			max_rarity = Monmap.rarity_of(species_name)
		species.append(species_name)
	return Helper.generate_mons({"count": count, "species": species, "biome_element": false})

# Würfelt anhand von event_chances, welches Ereignis ein EVENT-Feld auslöst (nur die, die gerade Sinn ergeben).
func roll_event() -> EVENT_TYPE:
	var events = event_chances.keys().filter(event_available)
	var weights = events.map(func(event): return event_chances[event])
	return events[pick_weighted_index(range(events.size()), weights)]

## Kann das Ereignis gerade kommen?
## - Void: mindestens ein Relikt lässt sich tauschen
## - Teleporter: auf der Höhe des Ereignisfelds gibt es eine andere Lane (teleport_targets)
## - Bund der Macht: nur ein Monster im Team und noch kein Verbündeter unterwegs
## - Der Wechsler: ein Monster trägt Trophäen
## - Seelenschmied: zwei Skills im Team lassen sich verschmelzen (SoulForge)
## - Geisterfriedhof: in diesem Run ist schon ein Monster gegangen, ohne wiederbelebt zu werden
## - Würfelspieler: genug Essenz für den kleinsten Einsatz
func event_available(event: EVENT_TYPE) -> bool:
	match event:
		EVENT_TYPE.VOID:
			return Relics.can_swap()
		EVENT_TYPE.TELEPORTER:
			return not teleport_targets(event_pos).is_empty()
		EVENT_TYPE.ALLIANCE:
			return State.mons.size() == 1 and State.ally == null
		EVENT_TYPE.EXCHANGER:
			return State.mons.any(func(mon: Monster): return not mon._gem_counts.is_empty())
		EVENT_TYPE.SOUL_FORGE:
			return SoulForge.has_any_fusion()
		EVENT_TYPE.GRAVEYARD:
			return not State.fallen_souls.is_empty()
		EVENT_TYPE.GAMBLER:
			# Endlos-Modus: nicht, er zahlt Boss Tränen aus (Endless.unlocks_blocked)
			return State.ep >= GAMBLER_MIN_STAKE and not Endless.unlocks_blocked()
	return true

## Würfelspieler (gambler_event.gd): so viel Essenz kostet ein Spiel mindestens
const GAMBLER_MIN_STAKE := 20

## Teleporter: die Felder der anderen Lanes auf derselben Höhe wie pos (nur das Feld auf der Lane selbst, keine Abzweigung)
func teleport_targets(pos: Vector3) -> Array:
	if pos == State.NO_MAP_POSITION:
		return []
	var result := []
	for node in all_nodes:
		if node._pos.y == pos.y and node._pos.z != pos.z and node._pos.x == node._pos.z:
			result.append(node)
	return result

var all_nodes = []
var starting_nodes = []

# Felder, die man nie betreten muss (generate_optional_tiles), und was stattdessen entsteht, wenn es keine Alternative gibt
const OPTIONAL_TYPES := [PATH_TYPE.TREASURE, PATH_TYPE.GEM]
const SPECIAL_FALLBACKS := [PATH_TYPE.CAMP, PATH_TYPE.SHOP, PATH_TYPE.TRAINER, PATH_TYPE.JAILER, PATH_TYPE.EVENT]

const MAX_BIOME_TIER = 4
## Anzahl Elemente pro Biom-Tiefe: Einzelelement, zwei Zweier-Kombis, eine Dreier-Kombi, Chaos.
## Bei mehr Tiefen gilt für alle weiteren (außer der letzten) der letzte Eintrag, die letzte Tiefe ist immer Chaos.
const BIOME_TIERS := [1, 2, 2, 3]

# Pfad und Pools aus dem Spielstand, neu gewürfelt wird nur ohne gespeicherte (erster Start oder nach einem Run-Ende).
func load_biome_path() -> Array[int]:
	# Endlos-Modus: eigener Pfad im Spielstand (Endless.save_key)
	var saved_path: Array = SaveManager.save_data[Endless.save_key("biome_path")]
	if saved_path.is_empty():
		var biomes := generate_biome_path()
		SaveManager.set_biome_path(biomes, State.biome_pools)
		return biomes
	# JSON liefert Zahlen als float und untypisierte Arrays
	State.biome_path.assign(saved_path.map(func(mask): return int(mask)))
	State.biome_pools = []
	for saved_pool in SaveManager.save_data[Endless.save_key("biome_pools")]:
		var pool: Array[String] = []
		pool.assign(saved_pool)
		State.biome_pools.append(pool)
	return State.biome_path

# Würfelt pro Run einen Biom-Pfad (Element-Masken aus ColorMap), eine Tiefe pro map_settings-Eintrag.
# Elemente pro Tiefe nach BIOME_TIERS (1 -> 2 -> 2 -> 3), die letzte Tiefe immer Chaos (alle 4 Elemente).
# Endlos-Modus: nur die festen Biome (Endless.FIXED_BIOMES) ohne Chaos am Ende, der Rest kommt im Run dazu (Endless.ensure_biome).
func generate_biome_path() -> Array[int]:
	var endless := Endless.active()
	var depth = Endless.FIXED_BIOMES if endless else map_settings.size()
	var biomes: Array[int] = []
	var prev = 0
	for i in depth:
		var tier = MAX_BIOME_TIER
		if endless or i < depth - 1:
			tier = BIOME_TIERS[mini(i, BIOME_TIERS.size() - 1)]
		var candidates = get_biomes_of_tier(tier).filter(func(mask): return not biomes.has(mask))
		if candidates.is_empty():
			candidates = get_biomes_of_tier(tier)
		# bevorzugt Biome, die möglichst viele Elemente des vorherigen Bioms teilen
		var best_shared = candidates.map(func(mask): return count_elements(mask & prev)).max()
		candidates = candidates.filter(func(mask): return count_elements(mask & prev) == best_shared)
		prev = candidates.pick_random()
		biomes.append(prev)
	State.biome_path = biomes
	generate_biome_pools(biomes)
	return biomes

# Verschiedene Arten, die pro Biom wild auftauchen können (je Tiefe, tiefere Biome haben mehr Abwechslung).
# Gibt es nicht genug Arten, bleibt der Pool kleiner.
const BIOME_POOL_SIZES := [5, 7, 9, 10, 12]

## Wie oft eine Seltenheit wild auftaucht, relativ zueinander (pro Kampf, siehe pick_wild_species).
## 12:6:3:2:1 heißt bei 24 Kämpfen etwa 12 gewöhnliche, 6 ungewöhnliche, 3 seltene, 2 epische und 1 legendärer.
## Das Gewicht gilt für die ganze Seltenheit und wird auf ihre Arten im Pool aufgeteilt: Viele seltene Arten im Pool
## machen seltene Monster also nicht häufiger, nur abwechslungsreicher. Fehlt eine Seltenheit im Pool, verteilt sich
## ihr Anteil anteilig auf die anderen. Mythische Arten tauchen nie wild auf, nur als Boss (BossRelics.roll_species).
const RARITY_SPAWN_WEIGHTS := {
	Enums.MON_RARITY.COMMON: 12.0,
	Enums.MON_RARITY.UNCOMMON: 6.0,
	Enums.MON_RARITY.RARE: 3.0,
	Enums.MON_RARITY.EPIC: 2.0,
	Enums.MON_RARITY.LEGENDARY: 1.0,
}

## Freischaltung der höchsten Seltenheiten, gilt für wilde Monster und Bosse:
## - depth: frühestens ab dieser Biom-Tiefe (0-basiert, 1 = Biom 2)
## - owned: so viele Arten dieser Seltenheit ODER HÖHER muss man besitzen (Sammlung: Start-Monster und gefangene Arten,
##   Helper.get_all_owned_monster_names, owned_at_least). Ein episches Monster zählt also auch als seltenes:
##   2 seltene + 2 epische erfüllen "4× selten".
## - wild_only: gilt nur für wilde Monster, Bosse dürfen die Seltenheit trotzdem haben
## Seltenheiten ohne Eintrag sind immer erlaubt.
const RARITY_UNLOCKS := {
	# epische Monster erst, wenn man ein seltenes (oder besseres) gefangen hat (Bosse ausgenommen)
	Enums.MON_RARITY.EPIC: {"depth": 0, "owned": {Enums.MON_RARITY.RARE: 1}, "wild_only": true},
	# legendäre: 4 Arten ab selten aufwärts
	Enums.MON_RARITY.LEGENDARY: {"depth": 1, "owned": {Enums.MON_RARITY.RARE: 4}},
	# mythische: 3 Arten ab episch aufwärts, davon mindestens 1 legendäre (z. B. 2 epische + 1 legendäre)
	Enums.MON_RARITY.MYTHIC: {"depth": 2, "owned": {Enums.MON_RARITY.EPIC: 3, Enums.MON_RARITY.LEGENDARY: 1}},
}

## Darf diese Seltenheit in der Biom-Tiefe auftauchen (RARITY_UNLOCKS)? depth < 0: aktuelle Tiefe.
## boss: für Bosse fallen Einträge mit wild_only weg.
func is_rarity_unlocked(rarity: int, depth := -1, boss := false) -> bool:
	if depth < 0:
		depth = encounter_depth()
	if depth < rarity_min_depth(rarity):
		return false
	var unlock: Dictionary = RARITY_UNLOCKS.get(rarity, {})
	if boss and unlock.get("wild_only", false):
		return true
	var needed: Dictionary = unlock.get("owned", {})
	if needed.is_empty():
		return true
	for needed_rarity in needed:
		if owned_at_least(needed_rarity) < needed[needed_rarity]:
			return false
	return true

## Besessene Arten mit dieser Seltenheit oder höher (RARITY_UNLOCKS)
func owned_at_least(rarity: int) -> int:
	var total := 0
	var counts := owned_rarity_counts()
	for owned_rarity in counts:
		if owned_rarity >= rarity:
			total += counts[owned_rarity]
	return total

## Erste Biom-Tiefe (0-basiert), in der die Seltenheit auftauchen darf
func rarity_min_depth(rarity: int) -> int:
	return RARITY_UNLOCKS.get(rarity, {}).get("depth", 0)

## Besessene Arten pro Seltenheit (Start-Monster und gefangene Arten)
func owned_rarity_counts() -> Dictionary:
	var counts := {}
	for mon_name in Helper.get_all_owned_monster_names():
		var rarity := Monmap.rarity_of(mon_name)
		counts[rarity] = counts.get(rarity, 0) + 1
	return counts

## Arten, die wild auftauchen dürfen: keine eigenen Kopfgeld-Arten, keine mythischen (nur Bosse)
func wild_species() -> Array:
	return Monmap.mons.filter(func(meta): return not meta.has("bounty_target") and meta.rarity != Enums.MON_RARITY.MYTHIC \
		and not meta.get("final_boss", false))

## Zieht eine wilde Art aus dem Pool, gewichtet nach RARITY_SPAWN_WEIGHTS.
## max_rarity begrenzt die Seltenheit (Begleiter sind nie seltener als das erste Monster des Kampfs).
## Noch nicht freigeschaltete Seltenheiten (RARITY_UNLOCKS) fallen weg.
func pick_wild_species(pool: Array, max_rarity: int = Enums.MON_RARITY.LEGENDARY) -> String:
	var candidates = pool.filter(func(mon_name): return RARITY_SPAWN_WEIGHTS.has(Monmap.rarity_of(mon_name)))
	if candidates.is_empty():
		candidates = wild_species().map(func(meta): return meta.name)
	var unlocked = candidates.filter(func(mon_name): return is_rarity_unlocked(Monmap.rarity_of(mon_name)))
	if not unlocked.is_empty():
		candidates = unlocked
	var allowed = candidates.filter(func(mon_name): return Monmap.rarity_of(mon_name) <= max_rarity)
	if allowed.is_empty():
		# nichts so Gewöhnliches im Pool: die gewöhnlichste vorhandene Seltenheit
		var lowest: int = candidates.map(Monmap.rarity_of).min()
		allowed = candidates.filter(func(mon_name): return Monmap.rarity_of(mon_name) == lowest)
	var per_rarity := {}
	for mon_name in allowed:
		var rarity := Monmap.rarity_of(mon_name)
		per_rarity[rarity] = per_rarity.get(rarity, 0) + 1
	var weights = allowed.map(func(mon_name):
		var rarity := Monmap.rarity_of(mon_name)
		return RARITY_SPAWN_WEIGHTS[rarity] * Endless.rarity_factor(rarity) / per_rarity[rarity])
	return allowed[pick_weighted_index(range(allowed.size()), weights)]

# Würfelt für jede Tiefe einen Pool an Monster-Arten (State.biome_pools).
# Die Plätze werden reihum auf die Elemente des Bioms verteilt (Dampf: abwechselnd Wasser und Feuer), damit die
# Basis-Arten des Bioms auftauchen. Gibt es für ein Element keine Art mehr, wird mit beliebigen Arten aufgefüllt.
# Seltene Arten landen am Anfang seltener im Pool (episch in Tiefe 1: 1/7), in der letzten Tiefe zählt nur noch das Element.
# Wie oft eine Art im Pool dann wirklich auftaucht, regelt RARITY_SPAWN_WEIGHTS.
func generate_biome_pools(biomes: Array[int]) -> void:
	State.biome_pools = []
	for i in biomes.size():
		# gemessen am normalen Run, damit die festen Biome des Endlos-Modus dieselben Pools haben
		var t = minf(float(i) / max(map_settings.size() - 1, 1), 1.0)
		# Seltenheiten, die in dieser Tiefe noch gar nicht auftauchen dürfen, belegen keinen Platz im Pool
		# (der Besitz in RARITY_UNLOCKS kann sich im Run noch ändern, den prüft erst pick_wild_species)
		var candidates = wild_species().filter(func(meta): return i >= rarity_min_depth(meta.rarity))
		var weights = candidates.map(func(meta): return pool_weight(meta.rarity, t))
		var elements = Enums.MON_TYPES.values().filter(func(element): return biomes[i] & element)
		elements.shuffle()
		var pool_size: int = BIOME_POOL_SIZES[clampi(i, 0, BIOME_POOL_SIZES.size() - 1)]
		var pool: Array[String] = []
		while pool.size() < pool_size and not candidates.is_empty():
			var element = elements[pool.size() % elements.size()] if not elements.is_empty() else 0
			var indices = range(candidates.size()).filter(func(index): return candidates[index].initial_type & element)
			if indices.is_empty():
				indices = range(candidates.size())
			var index = pick_weighted_index(indices, weights)
			pool.append(candidates[index].name)
			candidates.remove_at(index)
			weights.remove_at(index)
		State.biome_pools.append(pool)

## Gewicht einer Art im Biom-Pool bei Fortschritt t (0 = erstes, 1 = letztes Biom), gewöhnlich = 1
func pool_weight(rarity: int, t: float) -> float:
	return 1.0 / (1.0 + 2.0 * rarity * (1.0 - t))

## Ab dieser Gewichtung (im Vergleich zu gewöhnlichen Arten) gilt eine Art als häufig (Sammlung)
const COMMON_POOL_SHARE := 1.0 / 3.0

## Erstes Biom (0-basiert), in dem Arten dieser Seltenheit häufig im Pool landen (Sammlung)
func usual_depth(rarity: int) -> int:
	var depths := ENCOUNTERS.size()
	for i in range(rarity_min_depth(rarity), depths):
		if pool_weight(rarity, float(i) / max(depths - 1, 1)) >= COMMON_POOL_SHARE - 0.0001:
			return i
	return depths - 1

# Zieht einen der Indizes, gewichtet nach weights[index].
func pick_weighted_index(indices: Array, weights: Array) -> int:
	var roll = randf() * indices.reduce(func(sum, index): return sum + weights[index], 0.0)
	for index in indices:
		roll -= weights[index]
		if roll < 0.0:
			return index
	return indices.back()

func get_biomes_of_tier(tier: int) -> Array:
	var all_elements = Enums.MON_TYPES.values().reduce(func(acc, e): return acc | e, 0)
	var result = []
	for mask in range(1, all_elements + 1):
		if count_elements(mask) == tier:
			result.append(mask)
	return result

func count_elements(mask: int) -> int:
	var count = 0
	while mask:
		count += mask & 1
		mask >>= 1
	return count

## Begegnungstabelle pro Biom-Tiefe (map_level), unabhängig vom eigenen Team.
## Werte werden über die Kämpfe im Biom von Anfang bis Ende interpoliert:
## - fights: erwartete normale Kämpfe im Biom (danach bleibt es beim Endwert)
## - counts: Gewichte für 1/2/3 Gegner [am Anfang, am Ende]
## - moves: Gewichte für 1/2/3 Aktionen pro Zug, je Gegner gewürfelt [am Anfang, am Ende].
##   Eigene Monster kommen nur über den Kerkermeister auf mehr Aktionen, teure Skills (Kosten 2-3)
##   und die späten Biome verlangen daher gefangene, stärkere Monster und Verbesserungen.
## Die Stufe der Gegner steht nicht hier, sie folgt der Referenzstufe (_plan_ref_levels).
const ENCOUNTERS := [
	# Biom 1: Einstieg, fast nur Einzelkämpfe
	{"fights": 4, "counts": [[100, 0, 0], [70, 30, 0]],
		"moves": [[100, 0, 0], [90, 10, 0]]},
	# Biom 2: Doppelkämpfe werden normal
	{"fights": 4, "counts": [[70, 30, 0], [40, 50, 10]],
		"moves": [[85, 15, 0], [65, 30, 5]]},
	# Biom 3: erste 3er-Gruppen
	{"fights": 5, "counts": [[40, 50, 10], [15, 55, 30]],
		"moves": [[60, 35, 5], [40, 45, 15]]},
	# Biom 4
	{"fights": 6, "counts": [[15, 55, 30], [5, 40, 55]],
		"moves": [[40, 45, 15], [20, 50, 30]]},
	# Biom 5: 3 gegen 2 ist die Regel
	{"fights": 7, "counts": [[5, 35, 60], [0, 20, 80]],
		"moves": [[20, 50, 30], [5, 45, 50]]},
]

## Referenzstufe: die Stufe, die ein Team hätte, das auf dem Pfad mit den meisten möglichen K.O.s jeden Kampf
## und jedes Boss-Feld ausficht (1 K.O. = 1 halbe Stufe, wie im Level-Up). Gegner haben genau diese Stufe (100 %),
## Boss-Felder und Biom-Boss zusätzlich level_bonus. Wer fängt, ausweicht oder den kampfärmeren Pfad nimmt,
## fällt darunter. Relikte (Doppeltes Wachstum) und Extras (Auseinandersetzung, Buddy) zählen nicht mit.
## Gerechnet wird in halben Stufen ab State.INITIAL_LEVEL, über die Biome weiter (State.level_ref_half).
## Zufällige Abweichung pro Monster [min, max], nie unter State.INITIAL_LEVEL
const LEVEL_OFFSET := [-1, 1]
# halbe Stufen der Referenz vor jeder Zeile der aktuellen Karte (Index = Zeile), seit dem Betreten des Bioms fest
var row_ref_half: Array[int] = []
# halbe Stufen der Referenz vor dem Biom-Boss
var boss_ref_half := 0
# K.O.s des besten Pfads inklusive Biom-Boss, kommen beim Verlassen des Bioms auf State.level_ref_half
var biome_ref_kills := 0
# Referenz des gerade betretenen Felds (call_map_event), der Kampf holt sie sich ab (take_pending_ref_half). -1 = keine
var pending_ref_half := -1

## Stufe zu so vielen halben Stufen Referenz
func ref_level(ref_half: int) -> int:
	return State.INITIAL_LEVEL + ref_half / 2

## Referenz vor dieser Zeile der Karte (über die letzte Zeile hinaus: vor dem Biom-Boss)
func ref_half_for_row(row: int) -> int:
	if row_ref_half.is_empty():
		return State.level_ref_half
	if row >= row_ref_half.size():
		return boss_ref_half
	return row_ref_half[maxi(row, 0)]

## battle.gd: Referenz des betretenen Felds. Kämpfe ohne Feld (Debug-Menü) nehmen die nächste Zeile der Karte.
func take_pending_ref_half() -> int:
	var planned := pending_ref_half
	pending_ref_half = -1
	if planned >= 0:
		return planned
	var pos: Vector3 = State.current_map_position
	return ref_half_for_row(0 if pos == State.NO_MAP_POSITION else int(pos.y) + 1)

## Sucht den Pfad (Lane) mit den meisten möglichen K.O.s: pro Zeile das Kampf- oder Boss-Feld mit den meisten
## Gegnern. Daraus entsteht die Referenz jeder Zeile, für alle Pfade gleich (der kampfärmere Pfad ist härter).
func _plan_ref_levels(grid: Array) -> void:
	var rows: int = grid[0].size()
	var best_kills: Array = []
	var best_total := -1
	for line in starting_nodes:
		var kills: Array = []
		for row in rows:
			var most := 0
			for node: path in _line_nodes(grid, line, row):
				if node._type == PATH_TYPE.COMBAT or node._type == PATH_TYPE.BOSS:
					most = maxi(most, node._enemies.size())
			kills.append(most)
		var total: int = kills.reduce(func(a, b): return a + b, 0)
		if total > best_total:
			best_total = total
			best_kills = kills
	row_ref_half = []
	var ref_half: int = State.level_ref_half
	for row in rows:
		row_ref_half.append(ref_half)
		ref_half += best_kills[row]
	boss_ref_half = ref_half
	biome_ref_kills = best_total + boss_enemies.size()
	print("Referenzstufe Biom %d: %d -> Boss %d (%d K.O.s)" % [State.map_level + 1, ref_level(State.level_ref_half), ref_level(boss_ref_half), biome_ref_kills])

## Biom-Boss pro Biom: Stufen über der Referenz und feste Aktionen pro Zug, ein Eintrag pro Boss
## (Anzahl = Länge von moves, der erste ist der Anführer). Aktionen gesamt: 1 / 2 / 4 / 6 / 9 (Endboss).
const BOSS_ENCOUNTERS := [
	{"level_bonus": 2, "moves": [1]},
	{"level_bonus": 1, "moves": [2]},
	{"level_bonus": 2, "moves": [2, 2]},
	{"level_bonus": 1, "moves": [2, 2, 2]},
	{"level_bonus": 2, "moves": [3, 3, 3]},
]
## Boss-Felder auf der Karte (Mini-Bosse): schwächer als der Biom-Boss, dafür zufällig.
## count: [min, max] Bosse, min_moves: Mindest-Aktionen pro Platz (darüber hinaus gewürfelt wie am Ende des Bioms,
## fehlende Plätze nehmen den letzten Wert). Biom 1 hat keine Boss-Felder (nur Debug-Menü).
const FIELD_BOSS_ENCOUNTERS := [
	{"count": [1, 1], "level_bonus": 2, "min_moves": [1]},
	{"count": [1, 2], "level_bonus": 1, "min_moves": [1]},
	{"count": [2, 2], "level_bonus": 2, "min_moves": [2, 1]},
	{"count": [3, 3], "level_bonus": 1, "min_moves": [2, 1, 1]},
	{"count": [3, 3], "level_bonus": 2, "min_moves": [3, 2, 2]},
]

## Boss-Tabelle des aktuellen Bioms: Biom-Boss oder Boss-Feld (field)
func boss_encounter(field := false) -> Dictionary:
	return (FIELD_BOSS_ENCOUNTERS if field else BOSS_ENCOUNTERS)[encounter_depth()]

## Aktionen des Bosses auf Platz slot. Biom-Boss: fest. Boss-Feld: Mindestwert, darüber gewürfelt wie am Ende des Bioms.
func roll_boss_moves(slot: int, field := false) -> int:
	if not field:
		var moves: Array = BOSS_ENCOUNTERS[encounter_depth()].moves
		return moves[mini(slot, moves.size() - 1)]
	var min_moves: Array = FIELD_BOSS_ENCOUNTERS[encounter_depth()].min_moves
	return maxi(roll_weighted(ENCOUNTERS[encounter_depth()].moves, 1.0), min_moves[mini(slot, min_moves.size() - 1)])

# Gegner des Biom-Bosses, stehen wie die der Felder seit dem Betreten des Bioms fest
var boss_enemies: Array[Monster] = []
# Boss-Relikte des Biom-Boss-Kampfs, kreisen auf der Karte um den Boss (BossRelicOrbit)
var boss_relics: Array = []
# Gegner des gerade betretenen Felds, der Kampf holt sie sich beim Start ab (battle.gd _generate_battle)
var pending_enemies: Array[Monster] = []
# Boss-Relikte des gerade betretenen Felds bzw. des Biom-Bosses (Array), der Kampf holt sie sich ab (take_pending_relics).
# null = nichts geplant (Kampf aus dem Debug-Menü)
var pending_relics = null

## Endlos-Modus: hinter den festen Biomen gelten die Tabellen des letzten festen (Endless.FIXED_BIOMES)
func encounter_depth() -> int:
	return clampi(State.map_level, 0, _last_depth(ENCOUNTERS.size()))

## Kartenaufbau des aktuellen Bioms (map_settings). Endlos-Modus: hinter den festen Biomen so groß wie das letzte
## feste, nie mit Kerkermeister (Endless.unlocks_blocked)
func current_settings() -> Dictionary:
	var settings: Dictionary = map_settings[clampi(State.map_level, 0, _last_depth(map_settings.size()))]
	if Endless.active():
		settings = settings.duplicate(true)
		settings.jailer = []
	return settings

## Tiefste Tiefe, deren Tabellen-Eintrag gilt (count = Anzahl Einträge)
func _last_depth(count: int) -> int:
	if Endless.active():
		return mini(count, Endless.FIXED_BIOMES) - 1
	return count - 1

## Boss-Relikte pro Boss-Kampf, ab Schwierigkeitsstufe 1 eins mehr (Difficulty.extra_boss_relics)
func boss_relic_count(final := false) -> int:
	var base: int = BossRelics.FINAL_RELICS_PER_BATTLE if final else BossRelics.RELICS_PER_BATTLE
	return base + Difficulty.extra_boss_relics()

## battle.gd: die vorab gewürfelten Boss-Relikte des Kampfs (auch leer, wenn keine mehr übrig waren).
## Kämpfe ohne Feld (Debug-Menü) würfeln sie hier, ohne die schon an das Biom vergebenen.
func take_pending_relics() -> Array:
	var planned = pending_relics
	pending_relics = null
	if planned != null:
		return planned.duplicate()
	if State.is_final_boss:
		return BossRelics.random_final_relics(boss_relic_count(true))
	return BossRelics.random_relics(boss_relic_count(), _planned_relics())

## Alle Boss-Relikte, die im aktuellen Biom noch an einen Kampf vergeben sind
func _planned_relics() -> Array:
	var planned: Array = boss_relics.duplicate()
	for column in State.current_map:
		for node in column:
			if node != null:
				planned.append_array(node._boss_relics)
	return planned

# Fortschritt im Biom 0..1 nach so vielen normalen Kämpfen
func fight_progress(fight_index: int) -> float:
	return clampf(float(fight_index) / max(ENCOUNTERS[encounter_depth()].fights - 1, 1), 0.0, 1.0)

## Zieht 1-3 (Gegneranzahl oder Aktionen) mit zwischen Biom-Anfang und -Ende interpolierten Gewichten.
func roll_weighted(counts: Array, t: float) -> int:
	var weights = []
	for i in 3:
		weights.append(lerpf(counts[0][i], counts[1][i], t))
	var roll = randf() * weights.reduce(func(a, b): return a + b, 0.0)
	for i in 3:
		roll -= weights[i]
		if roll < 0.0:
			return i + 1
	return 1

# Würfelt die Gegner aller Kampf- und Boss-Felder und des Biom-Bosses, dazu die Boss-Relikte der Boss-Kämpfe
func generate_encounters(grid: Array) -> void:
	boss_enemies = roll_boss_enemies(0, is_last_biome())
	# neues Biom: auch die schon zerbrochenen Boss-Relikte dürfen wieder vorkommen
	State.used_boss_relics = []
	# der Biom-Boss wählt zuerst, die Boss-Felder bekommen bevorzugt andere, sonst Wiederholungen (BossRelics.random_relics).
	# Der Endboss im letzten Biom zieht aus dem eigenen Endboss-Pool, die Boss-Felder dort haben dann freie Wahl.
	boss_relics = BossRelics.random_final_relics(boss_relic_count(true)) if is_last_biome() else BossRelics.random_relics(boss_relic_count())
	# Tutorial: der Biom-Boss hat feste Relikte (Tutorial.FIGHTS), die Vorschau auf der Karte zeigt dieselben
	if Tutorial.run_active:
		boss_relics = Tutorial.FIGHTS.boss.get("boss_relics", boss_relics).duplicate()
	var taken: Array = boss_relics.duplicate()
	for column in grid:
		for node in column:
			if node == null:
				continue
			if node._type == PATH_TYPE.COMBAT:
				node._enemies = roll_fight_enemies(_fights_before(grid, node))
			elif node._type == PATH_TYPE.BOSS:
				node._enemies = roll_boss_enemies(0, false, true)
				node._boss_relics = BossRelics.random_relics(boss_relic_count(), taken)
				taken.append_array(node._boss_relics)
	_plan_ref_levels(grid)

# Wie viele normale Kämpfe auf dem Weg zu diesem Feld höchstens liegen (Zeilen des Pfads, in denen ein Kampf-Feld liegt).
# Die Anzahl der Gegner steigt damit wie bisher, solange man Kämpfe nicht ausweicht.
func _fights_before(grid: Array, node: path) -> int:
	var fights := 0
	for row in int(node._pos.y):
		if _line_nodes(grid, int(node._pos.z), row).any(func(other: path): return other._type == PATH_TYPE.COMBAT):
			fights += 1
	return fights

## Einstiegskämpfe: die ersten normalen Kämpfe des ersten Bioms sind für das Start-Monster allein zu schaffen.
## Ein einzelner Gegner auf EASY_START_LEVEL mit Start-Attacken (Helper.roll_easy_start_skills), im letzten davon
## kommt das Starter-Kopfgeld fest (Skills.STARTER_BOUNTIES, solange es noch etwas freischaltet, ohne level_bonus).
## Zwei gewonnene Einzelkämpfe sind eine ganze Stufe. Die Referenzstufe ändert sich dadurch nicht. Nicht im Tutorial.
const EASY_START_FIGHTS := 2
const EASY_START_LEVEL := 3
## In den Einstiegskämpfen höchstens ungewöhnliche Arten: ein seltenes oder noch selteneres Monster wäre dort fast
## geschenkt (ein Gegner, Stufe 3) und gleich für den Rest des Spiels als Ei freigeschaltet
const EASY_START_MAX_RARITY := Enums.MON_RARITY.UNCOMMON

func is_easy_start(fight_index: int) -> bool:
	return not Tutorial.run_active and State.map_level == 0 and fight_index < EASY_START_FIGHTS

# forced_count > 0 legt die Anzahl fest (Debug-Menü)
func roll_fight_enemies(fight_index: int, forced_count := 0) -> Array[Monster]:
	if is_easy_start(fight_index):
		return _roll_easy_start_enemies(fight_index, forced_count)
	var count := forced_count if forced_count > 0 else roll_weighted(ENCOUNTERS[encounter_depth()].counts, fight_progress(fight_index))
	# Schwierigkeit "Gnadenlos": ab und zu ein Gegner mehr (nie über Difficulty.EXTRA_ENEMY_MAX)
	if forced_count <= 0 and count < Difficulty.EXTRA_ENEMY_MAX and randf() < Difficulty.extra_enemy_chance():
		count += 1
	var enemies := Helper.generate_mons({"count": count})
	# kam kein Kopfgeld-Monster von selbst, wird in normalen Kämpfen selten eins eingestreut
	if not enemies.any(func(mon): return mon._bounty != ""):
		var bounty = _roll_bounty()
		if not bounty.is_empty():
			enemies[0] = Helper.generate_mons({"count": 1, "bounty": bounty})[0]
	return enemies

## Ist das aktuelle Biom das letzte des Runs? Dessen Biom-Boss ist der Endboss.
## Endlos-Modus: nie, dort gibt es keinen Endboss
func is_last_biome() -> bool:
	return not Endless.active() and State.map_level == map_settings.size() - 1

## Art des Endbosses (Monmap final_boss)
func final_boss_species() -> String:
	for meta in Monmap.mons:
		if meta.get("final_boss", false):
			return meta.name
	return ""

## Bosse sind immer seltene oder legendäre Arten (selten auch eine mythische) und tragen Trophäen. Die Boss-Relikte würfelt generate_encounters dazu.
## final: Endboss-Kampf, der Endboss (final_boss_species) steht vorne, die übrigen Plätze sind normale, nie mythische Bosse.
## field: Boss-Feld auf der Karte (FIELD_BOSS_ENCOUNTERS), sonst Biom-Boss (BOSS_ENCOUNTERS)
func roll_boss_enemies(forced_count := 0, final := false, field := false) -> Array[Monster]:
	var depth := encounter_depth()
	var count: int = forced_count
	if count <= 0:
		var boss := boss_encounter(field)
		count = randi_range(boss.count[0], boss.count[1]) if field else boss.moves.size()
	var species := []
	var final_species := final_boss_species() if final else ""
	if final_species != "":
		species.append(final_species)
	# ab und zu ist einer der Bosse mythisch, nie mehrere (im Endboss-Kampf nie neben dem Endboss)
	var mythic_slot := randi() % count if final_species == "" and BossRelics.roll_mythic(depth) else -1
	for i in range(species.size(), count):
		species.append(BossRelics.roll_species(depth, i == mythic_slot))
	var bosses := Helper.generate_mons({"count": count, "species": species})
	for boss in bosses:
		if DebugSettings.boss_trophies_enabled():
			BossRelics.add_trophies(boss, BossRelics.default_trophies(depth))
	return bosses

func _roll_easy_start_enemies(fight_index: int, forced_count: int) -> Array[Monster]:
	var props := {"count": maxi(forced_count, 1), "easy_start": true, "max_rarity": EASY_START_MAX_RARITY}
	if fight_index == EASY_START_FIGHTS - 1:
		var starter_bounties = Skills.get_open_bounties(State.mons, encounter_depth()).filter(
			func(entry): return Skills.STARTER_BOUNTIES.any(func(starter): return starter.key == entry.key))
		if not starter_bounties.is_empty():
			props.bounty = starter_bounties.pick_random()
	return Helper.generate_mons(props)

## Nur solange ein Team-Monster mit dem Kopfgeld noch etwas freischalten kann (sonst kommen sie nur noch von selbst).
func _roll_bounty() -> Dictionary:
	var open = Skills.get_open_bounties(State.mons, encounter_depth())
	# Kopfgelder mit eigener Chance (Starter- und Weltenfresser-Kopfgelder) zuerst
	for bounty in open.filter(func(entry): return entry.has("chance")):
		if randf() < bounty.chance:
			return bounty
	open = open.filter(func(entry): return not entry.has("chance"))
	if open.is_empty() or randf() > Skills.BOUNTY_CHANCE:
		return {}
	return open.pick_random()

## Tutorial-Karte (Tutorial.run_active): eine Spur in der Mitte, die Felder 1-11 in fester Reihenfolge,
## Feld 12 ist der Biom-Boss oben (tutorial_plan.txt, Abschnitt 4 D)
const TUTORIAL_LANE := 3
const TUTORIAL_ROWS := [
	PATH_TYPE.COMBAT, PATH_TYPE.COMBAT, PATH_TYPE.EVENT, PATH_TYPE.TREASURE, PATH_TYPE.TRAINER, PATH_TYPE.SHOP,
	PATH_TYPE.JAILER, PATH_TYPE.COMBAT, PATH_TYPE.GEM, PATH_TYPE.CAMP, PATH_TYPE.HUB,
]

func generate_tutorial_map() -> void:
	all_nodes = []
	starting_nodes = [TUTORIAL_LANE]
	var grid := []
	for column in 8:
		var rows := []
		rows.resize(TUTORIAL_ROWS.size())
		grid.append(rows)
	for row in TUTORIAL_ROWS.size():
		var node := path.new(Vector3(TUTORIAL_LANE, row, TUTORIAL_LANE))
		node._type = TUTORIAL_ROWS[row]
		grid[TUTORIAL_LANE][row] = node
		all_nodes.append(node)
	generate_encounters(grid)
	State.current_map = grid

func generate_starting_points():
	all_nodes = []
	starting_nodes = []
	var map_setting = current_settings()
	var lines = map_setting["lines"]
	var paths = map_setting["paths"]
	var y_grid = []
	for i in paths:
		y_grid.append(null)
	var grid = [y_grid.duplicate(),y_grid.duplicate(),y_grid.duplicate(),y_grid.duplicate(),y_grid.duplicate(),y_grid.duplicate(),y_grid.duplicate(),y_grid.duplicate()]
	var pick_starting_points = [0,1,2,3,4,5,6,7]
	for i in lines:
		var rand_pick = pick_starting_points.pick_random()
		var index_to_remove = pick_starting_points.find(rand_pick)
		var nn = path.new(Vector3(rand_pick, 0, i))
		grid[rand_pick][0] = nn
		all_nodes.append(nn)
		pick_starting_points.remove_at(index_to_remove)
		starting_nodes.append(rand_pick)
	generate_grid(grid)

func generate_grid(grid: Array):
	var map_setting = current_settings()
	var paths = map_setting["paths"]
	#for sp in starting_points:
	for x_path in grid.size():
		if grid[x_path][0] != null:
			for y_path in paths:
				var nn = path.new(Vector3(x_path,y_path,x_path))
				grid[x_path][y_path] = nn
				all_nodes.append(nn)
				
	generate_additional_nodes_per_path(grid)
	generate_last_fire_camps(grid)
	generate_hard_node_tiles(grid, "bosses", PATH_TYPE.BOSS)
	generate_hard_node_tiles(grid, "shops", PATH_TYPE.SHOP)
	generate_hard_node_tiles(grid, "trainers", PATH_TYPE.TRAINER)
	generate_optional_tiles(grid, "tresures", PATH_TYPE.TREASURE)
	generate_optional_tiles(grid, "gems", PATH_TYPE.GEM)
	generate_specials(grid)
	generate_run_jailer(grid)
	generate_encounters(grid)
	print_new_map(grid)
	State.current_map = grid

func generate_additional_nodes_per_path(grid: Array):
	var y_start_row = 0
	
	for i in starting_nodes:
		print("start_row:::", i)
		var y_row_size = grid[i].size()
		for y_row in y_row_size:
			if y_start_row == 0:
				y_start_row+= 1
				continue
			var r = randi_range(-1, 1)
			print("r:::", i + r)
			if i + r == -1:
				continue
			if i + r == 8:
				continue
			# check if there is already another path in it.
			if starting_nodes.has(i + r):
				continue
			var np = path.new(Vector3(i + r,y_row,i))
			grid[i + r][y_row] = np
			all_nodes.append(np)


## Erstes Biom: wer mehr als eine Boss Träne hat, findet alle JAILER_SPAWN_RUNS Runs einen Kerkermeister
## auf dem zweiten Feld (Zeile JAILER_SPAWN_ROW). Bei Abzweigungen wird nur eins der Felder dieser Zeile umgewandelt.
## Gezählt werden nur Runs, die mit genug Tränen starten (SaveManager "runs_until_jailer").
const JAILER_SPAWN_MIN_SHARDS := 2
const JAILER_SPAWN_RUNS := [3, 5]
const JAILER_SPAWN_ROW := 1

func generate_run_jailer(grid: Array) -> void:
	# Endlos-Modus: kein Kerkermeister, der Run zählt auch nicht für den nächsten (Endless.unlocks_blocked)
	if State.map_level != 0 or State.boss_shards < JAILER_SPAWN_MIN_SHARDS or Endless.unlocks_blocked():
		return
	if not SaveManager.jailer_run_due(JAILER_SPAWN_RUNS[0], JAILER_SPAWN_RUNS[1]):
		return
	var row_nodes := []
	for column in grid:
		if JAILER_SPAWN_ROW < column.size() and column[JAILER_SPAWN_ROW] != null:
			row_nodes.append(column[JAILER_SPAWN_ROW])
	# lieber ein Kampf-Feld als ein anderes Sonderfeld überschreiben
	var combat := row_nodes.filter(func(node: path): return node._type == PATH_TYPE.COMBAT)
	var choices := combat if not combat.is_empty() else row_nodes
	if not choices.is_empty():
		choices.pick_random()._type = PATH_TYPE.JAILER

func generate_specials(grid: Array):
	var map_setting = current_settings()
	var special_nodes = map_setting["special_nodes"]
	# Der Run beginnt immer mit einem Kampf: im ersten Biom bleibt der Einstieg (Zeile 0) ein Kampf-Feld
	var first_row := 1 if State.map_level == 0 else 0
	for i in starting_nodes:
		for j in special_nodes:
			var all_nodes_that_can_be_transformed = all_nodes.filter(func(_path: path): return _path._pos.z == i and _path._type == PATH_TYPE.COMBAT and _path._pos.y >= first_row)
			if all_nodes_that_can_be_transformed.size() >= 1:
				var what_special_node = randi_range(1, PATH_TYPE.GEM)
				var np = all_nodes_that_can_be_transformed.pick_random()
				if OPTIONAL_TYPES.has(what_special_node) and not _has_alternative(grid, np):
					what_special_node = SPECIAL_FALLBACKS.pick_random()
				np._type = what_special_node

func generate_hard_node_tiles(grid: Array, key, type):
	var map_setting = current_settings()
	var hard_node_positions = map_setting[key]
	for hard_node_position in hard_node_positions:
		var filtered_nodes = all_nodes.filter(func(_path:path): return _path._pos.y == hard_node_position)
		for hard_to_set_node: path in filtered_nodes:
			hard_to_set_node._type = type

# Schatz und Edelstein-Feld sind nie Pflicht: pro Pfad wird nur eins von mehreren Feldern einer Zeile umgewandelt,
# in der Zeile, die der Wunschposition am nächsten liegt. Ein Pfad ganz ohne Abzweigung bekommt keins.
func generate_optional_tiles(grid: Array, key: String, type: PATH_TYPE) -> void:
	for wanted_row in current_settings()[key]:
		for line in starting_nodes:
			var choices := _closest_branch(grid, line, wanted_row)
			if not choices.is_empty():
				choices.pick_random()._type = type

# Kampf-Felder der Zeile mit mindestens zwei davon, die wanted_row am nächsten liegt. Zeile 0 bleibt der Einstieg.
func _closest_branch(grid: Array, line: int, wanted_row: int) -> Array:
	var best: Array = []
	var best_distance := -1
	for row in range(1, grid[line].size()):
		var combat := _line_nodes(grid, line, row).filter(func(node: path): return node._type == PATH_TYPE.COMBAT)
		var distance := absi(row - wanted_row)
		if combat.size() >= 2 and (best_distance < 0 or distance < best_distance):
			best = combat
			best_distance = distance
	return best

# Alle Felder eines Pfads in einer Zeile: das Feld auf dem Pfad selbst und seine Abzweigungen
func _line_nodes(grid: Array, line: int, row: int) -> Array:
	var nodes := []
	for column in grid:
		var node = column[row]
		if node != null and node._pos.z == line:
			nodes.append(node)
	return nodes

# Gibt es in der Zeile ein anderes Feld, das man statt node nehmen kann, ohne auf ein optionales Feld zu müssen?
func _has_alternative(grid: Array, node: path) -> bool:
	return _line_nodes(grid, int(node._pos.z), int(node._pos.y)).any(
		func(other: path): return other != node and not OPTIONAL_TYPES.has(other._type))

func generate_last_fire_camps(grid: Array):
	for x_paths in grid:
		var index = grid.find(x_paths)
		var camp_node = path.new(Vector3(index,x_paths.size(),index))
		camp_node._type = PATH_TYPE.HUB
		if starting_nodes.has(index):
			x_paths.append(camp_node)
			all_nodes.append(camp_node)
		else:
			x_paths.append(null)

func print_new_map(map) -> void:
	print("> > > > > > > > > > > > > > > > > > >")
	var print_y = []
	for x in map.size():
		var y_results = []
		for y in map[x].size():
			if map[x][y] != null:
				y_results.append(str(map[x][y]._type))
			else:
				y_results.append("-")
		print_y.append(y_results)
	for i in print_y.size():
		print(print_y[i])
	print("> > > > > > > > > > > > > > > > > > >")

func gen_map():
	var map = []
	# every 2 map levels + 1 max_rows
	var comp_max_rows = max_rows + State.map_level
	var comp_max_cols = max_cols + State.map_level
	var min_cols = State.map_level + 1
	
	var latest_cols = randi_range(min_cols, comp_max_cols)
	var max_generated_cols = 0
	for i in comp_max_rows:
		for j in latest_cols:
			var new_path = path.new(Vector3(j,i, 0))
			map.append(new_path)
		latest_cols += randi_range(-1, 1)
		latest_cols = clamp(latest_cols, min_cols, comp_max_cols)
		if max_generated_cols < latest_cols:
			max_generated_cols = latest_cols
			
	gen_paths(map)
	
	State.current_map = map

func gen_paths(map):
	for i in map:
		var can_move_to = map.filter(func(map_node): return map_node._pos.y == map_node._pos.y + 1)
		i._path = can_move_to

func get_highest_path_node(map: Array):
	var node_map = map.map(func(node): return node._position.y)
	return node_map.unique().max()
	
