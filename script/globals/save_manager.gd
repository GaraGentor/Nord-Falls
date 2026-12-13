extends Node

const SAVE_PATH := "user://savegame.json"
# Biom-Boss-Siege, bis in der Ei-Auswahl der Neu-Würfeln-Button erscheint (für Spieler unsichtbar)
const REROLL_CHARGES_NEEDED := 3

## Leerer Spielstand: Vorlage für neue Spielstände und für "Spielstand löschen" (Debug-Menü)
const DEFAULT_DATA := {
	"version": 1,
	"boss_shards": 0,
	"monsters": {},
	"skills": {},
	"catched_monsters": [],
	"seen_monsters": [],
	# freigeschaltete Ei-Attacken: Monster-Name -> [Skill-Namen]
	"egg_skills": {},
	# alter Meilenstein-Fortschritt über mehrere Runs, wird nicht mehr benutzt (Meilensteine gelten jetzt pro Run,
	# siehe Skills.MILESTONES). Freigeschaltete Meilenstein-Ei-Attacken landen wie die anderen in egg_skills
	"milestones": {},
	# zuletzt im Ei-Konfigurator gewählte Ei-Attacken pro Art: Monster-Name -> [Skill-Namen], nächstes Mal vorausgewählt
	"egg_loadouts": {},
	"reroll_charges": 0,
	# wurden die gespeicherten Eier neu gewürfelt? Dann verbraucht der nächste Aufbruch die Ladungen
	"eggs_rerolled": false,
	# Eier der Start-Auswahl (Helper.egg_to_save), bleiben bis zum nächsten Run-Ende gleich
	"starter_eggs": [],
	# Biom-Pfad und Monster-Pools pro Tiefe (Map.load_biome_path), bleiben ebenfalls bis zum nächsten Run-Ende gleich
	"biome_path": [],
	"biome_pools": [],
	# interaktives Tutorial (siehe Tutorial): gesehene Sequenzen, done = ausgeschaltet, abgeschlossen oder übersprungen (neue Spielstände starten mit Tutorial)
	"tutorial_seen": [],
	"tutorial_done": false,
	# Story-Intro (story_intro.gd) schon gesehen? Läuft nur beim allerersten Spielstart vor der Ei-Auswahl
	"story_intro_seen": false,
	# beendete Runs insgesamt und davon verlorene (Fehlschläge), über alle Modi (nur noch als Gesamtzahl, Endlos zählt nicht mit)
	"runs": 0,
	"failed_runs": 0,
	# dieselbe Statistik pro Modus (run_stats_key): "0".."5" = Schwierigkeitsstufe, "endless" = Endlos-Modus.
	# Je Eintrag {"runs": beendete Runs, "failed": davon verloren}; Siege = runs - failed. Steht in der Ei-Auswahl
	# für den gerade gewählten Modus unter Anleitung und Sammlung
	"run_stats": {},
	# Runs mit mehr als einer Boss Träne bis zum nächsten Kerkermeister im ersten Biom (Map.generate_run_jailer), 0 = noch nicht gewürfelt
	"runs_until_jailer": 0,
	# nächster Tipp in der Ei-Auswahl (Tips), läuft nach dem letzten wieder von vorne
	"tip_index": 0,
	# Weltenfresser (WorldEater): Outro-Sequenz nach dem ersten Endboss-Sieg schon gesehen? Kommt nur einmal im Spiel
	"world_eater_outro_seen": false,
	# nach dem ersten Endboss-Sieg: ab dann lässt der Endboss das mythische Ei fallen, bis der Weltenfresser gefangen ist
	"world_eater_unlocked": false,
	# Schwierigkeit (Difficulty): höchste freigeschaltete und zuletzt gewählte Stufe
	"difficulty_unlocked": 0,
	"difficulty": 0,
	# Endlos-Modus (Endless): freigeschaltet, zuletzt gewählt, weitestes Biom
	"endless_unlocked": false,
	"endless": false,
	"endless_best": 0,
	# eigene Eier und eigener Biom-Pfad des Endlos-Runs (Endless.save_key), die des normalen Runs bleiben davon unberührt
	"endless_starter_eggs": [],
	"endless_biome_path": [],
	"endless_biome_pools": [],
	# Skins (MonSkins): freigeschaltete pro Art (Monster-Name -> [Skin-Nummern]) und zuletzt gewählter pro Art
	"skins": {},
	"skin_choice": {},
}

var save_data: Dictionary = DEFAULT_DATA.duplicate(true)
## Während des Tutorial-Laufs (Tutorial.start_run) wird nichts auf die Platte geschrieben, danach kommt der
## Stand von vorher zurück. So lassen sich Eier oder Biom-Pfad nicht über das Tutorial neu würfeln.
var suspended := false

# Called when the node enters the scene tree for the first time.
func _ready():
	load_game()
	# Kampf-Simulation (tools/battle_sim): Spielstand nur lesen, nie schreiben, gespeicherten Run nicht anfassen
	if is_battle_sim():
		suspended = true
		return
	# gespeicherter Run (Speichern und Beenden): gleich beim Start lesen und löschen, damit die Ei-Auswahl
	# von Anfang an "Weiter" zeigt und der Run nur ein einziges Mal fortgesetzt werden kann
	RunSave.take_on_boot()

## Läuft die Kampf-Simulation? (tools/battle_sim/battle_sim.sh startet Godot mit "-- --battle-sim")
static func is_battle_sim() -> bool:
	return OS.get_cmdline_user_args().has("--battle-sim")

func save_game():
	if suspended:
		return
	var file := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
	if file:
		file.store_string(JSON.stringify(save_data))
		file.close()

func load_game():
	if not FileAccess.file_exists(SAVE_PATH):
		save_game()
		return
	
	var file := FileAccess.open(SAVE_PATH, FileAccess.READ)
	var content := file.get_as_text()
	file.close()
	
	var parsed: Dictionary = JSON.parse_string(content)
	if typeof(parsed) == TYPE_DICTIONARY:
		# Spielstände von vor den Schwierigkeitsstufen: wer den Endboss schon besiegt hat, hat Stufe 1 und Endlos offen
		if not parsed.has("difficulty_unlocked") and parsed.get("world_eater_unlocked", false):
			parsed["difficulty_unlocked"] = 1
			parsed["endless_unlocked"] = true
		# Spielstände von vor der Statistik pro Modus: die bisherigen Runs zählen für Leicht
		if not parsed.has("run_stats"):
			parsed["run_stats"] = {"0": {"runs": int(parsed.get("runs", 0)), "failed": int(parsed.get("failed_runs", 0))}}
		# neue Felder in alten Spielständen ergänzen
		parsed.merge(DEFAULT_DATA.duplicate(true))
		save_data = parsed
		_drop_removed_mons()

## Aus dem Spiel entfernte Monster-Arten (Schlundwurm, Lavaritter, Leerwurm, Nachthydra, Höllenwächter, Schattenreißer,
## 56 seit „som fixes“). Hier fest eingetragen, weil SaveManager vor Monmap geladen wird.
const REMOVED_MONS := ["32", "34", "35", "44", "56", "58", "65"]

## Alte Spielstände: entfernte Arten fliegen raus, sonst stürzen Ei-Auswahl, Pools und Sammlung
## bei Monmap.mon_metainfos_by_name ab.
func _drop_removed_mons() -> void:
	var keep := func(mon_name): return not REMOVED_MONS.has(str(mon_name))
	save_data["catched_monsters"] = save_data["catched_monsters"].filter(keep)
	save_data["seen_monsters"] = save_data["seen_monsters"].filter(keep)
	for key in ["monsters", "egg_skills", "milestones", "egg_loadouts", "skins", "skin_choice"]:
		for mon_name in REMOVED_MONS:
			save_data[key].erase(mon_name)
	# Eier und Biom-Pools mit entfernten Arten neu würfeln lassen (normaler und Endlos-Run)
	for prefix in ["", "endless_"]:
		if save_data[prefix + "starter_eggs"].any(func(egg): return not keep.call(egg.get("name", ""))):
			save_data[prefix + "starter_eggs"] = []
		save_data[prefix + "biome_pools"] = save_data[prefix + "biome_pools"].map(func(pool): return pool.filter(keep))

## Debug-Menü: Freigeschaltetes und der laufende Run sind weg, wie nach einer Neuinstallation.
## Einstellungen (settings.cfg) und Debug-Einstellungen bleiben.
func reset_game():
	save_data = DEFAULT_DATA.duplicate(true)
	save_game()

## Zählt einen Run herunter. true, wenn in diesem Run der Kerkermeister dran ist (danach wird neu gewürfelt).
func jailer_run_due(min_runs: int, max_runs: int) -> bool:
	var left := int(save_data["runs_until_jailer"])
	if left <= 0:
		left = randi_range(min_runs, max_runs)
	left -= 1
	var due := left <= 0
	save_data["runs_until_jailer"] = left
	save_game()
	return due

func add_boss_shard(amount := 1):
	save_data["boss_shards"] += amount
	save_game()

func subtract_boss_shard(amount:=1):
	save_data["boss_shards"] -= amount
	save_game()

func add_mon_upgrade(monster_name = "1"):
	if not save_data["monsters"].has(monster_name):
		save_data["monsters"][monster_name] = {
			"upgrade": 1,
		}
	else:
		save_data["monsters"][monster_name] = {
			"upgrade": save_data["monsters"][monster_name]["upgrade"] + 1
		}
	save_game()

## Sammlung: Art wurde gesehen (Gegner im Kampf oder ausgebrütetes Start-Ei)
func add_seen_mon(monster_name = "1"):
	if save_data["seen_monsters"].has(monster_name):
		return
	save_data["seen_monsters"].append(monster_name)
	save_game()

func unlock_egg_skill(monster_name: String, skill_name: String):
	if not save_data["egg_skills"].has(monster_name):
		save_data["egg_skills"][monster_name] = []
	if not save_data["egg_skills"][monster_name].has(skill_name):
		save_data["egg_skills"][monster_name].append(skill_name)
	save_game()

func lock_egg_skill(monster_name: String, skill_name: String):
	save_data["egg_skills"].get(monster_name, []).erase(skill_name)
	save_game()

## Zuletzt gewählte Ei-Attacken der Art (leer = noch nie gewählt)
func get_egg_loadout(monster_name: String) -> Array:
	return save_data["egg_loadouts"].get(monster_name, []).duplicate()

func set_egg_loadout(monster_name: String, skill_names: Array) -> void:
	save_data["egg_loadouts"][monster_name] = skill_names.duplicate()
	save_game()

func is_egg_skill_unlocked(monster_name: String, skill_name: String) -> bool:
	return save_data["egg_skills"].get(monster_name, []).has(skill_name)

func add_reroll_charge():
	save_data["reroll_charges"] = mini(int(save_data["reroll_charges"]) + 1, REROLL_CHARGES_NEEDED)
	save_game()

func has_full_reroll_charges() -> bool:
	return int(save_data["reroll_charges"]) >= REROLL_CHARGES_NEEDED

func set_reroll_charges(amount: int):
	save_data["reroll_charges"] = amount
	save_game()

func spend_reroll_charges():
	save_data["reroll_charges"] = 0
	save_data["eggs_rerolled"] = false
	save_game()

func set_starter_eggs(eggs: Array):
	save_data[Endless.save_key("starter_eggs")] = eggs
	save_game()

func set_biome_path(path: Array, pools: Array):
	save_data[Endless.save_key("biome_path")] = path
	save_data[Endless.save_key("biome_pools")] = pools
	save_game()

## Schlüssel in run_stats für einen Modus: Schwierigkeitsstufe oder "endless"
static func run_stats_key(difficulty: int, endless: bool) -> String:
	return "endless" if endless else str(difficulty)

## Statistik eines Modus: {"runs": beendete Runs, "failed": davon verloren}
func get_run_stats(key: String) -> Dictionary:
	var stats: Dictionary = save_data["run_stats"].get(key, {})
	return {"runs": int(stats.get("runs", 0)), "failed": int(stats.get("failed", 0))}

## Zählt einen beendeten Run im Modus key, verlorene zusätzlich als Fehlschlag.
## Die Gesamtzahlen (runs, failed_runs) laufen für normale Runs weiter mit, Endlos zählt dort nicht.
func add_finished_run(won: bool, key: String):
	var stats := get_run_stats(key)
	stats["runs"] += 1
	if not won:
		stats["failed"] += 1
	save_data["run_stats"][key] = stats
	if key != "endless":
		save_data["runs"] = int(save_data["runs"]) + 1
		if not won:
			save_data["failed_runs"] = int(save_data["failed_runs"]) + 1
	save_game()

# Nach Sieg oder Niederlage: der nächste Run würfelt Eier und Biom-Pfad neu (Endlos-Modus: nur seine eigenen)
func clear_run_start():
	save_data[Endless.save_key("starter_eggs")] = []
	save_data[Endless.save_key("biome_path")] = []
	save_data[Endless.save_key("biome_pools")] = []
	save_game()

func add_catched_monster_mon(monster_name = "1"):
	if not save_data["catched_monsters"].has(monster_name):
		save_data["catched_monsters"].append(monster_name)
	save_game()
