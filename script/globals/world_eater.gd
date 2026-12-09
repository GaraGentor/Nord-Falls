class_name WorldEater
extends RefCounted

## Belohnung für den ersten Sieg über den Endboss (Weltenfresser, Monmap final_boss):
##
## 1. Erster Endboss-Sieg: nach dem Zerbrechen der Boss-Relikte explodiert der Weltenfresser in einer Sequenz wie das
##    Story-Intro und es kehrt Frieden ein (StoryOutro, nur einmal im ganzen Spiel). Danach ein Hinweis, dass der
##    Weltenfresser künftig gefangen werden kann (WorldEaterDialog).
## 2. Jeder weitere Endboss-Sieg: das mythische Ei erscheint als Hinweis (WorldEaterDialog, kein Item in der Tasche):
##    gleich kommt es noch einmal zum Kampf (State.world_eater_pending).
## 3. Nach dem Beute-Bildschirm gibt es noch ein Lagerfeuer zum Heilen, danach stellt sich der Weltenfresser ein letztes
##    Mal: allein, ohne Boss-Relikte, mit der normalen Fangchance einer mythischen Art (Helper.catch_chance). Der Run
##    ist da schon gewonnen, auch eine Niederlage endet als Sieg.
## 4. Gefangen ist der Weltenfresser als Start-Ei freigeschaltet (catched_monsters), das Ei kommt nicht mehr.

## nur für das Bild des Eis (Items.icon), kommt nie in die Tasche
const EGG_ITEM := "mythic_egg"
const OUTRO_KEY := "world_eater_outro_seen"
const UNLOCK_KEY := "world_eater_unlocked"
const BATTLE_SCENE := "res://script/scenes/battle/battle.tscn"
const BossTransitionScript := preload("res://script/scenes/battle/boss_transition.gd")

static func species() -> String:
	return Map.final_boss_species()

static func is_unlocked() -> bool:
	return SaveManager.save_data.get(UNLOCK_KEY, false)

static func is_caught() -> bool:
	return SaveManager.save_data.catched_monsters.has(species())

## Kommt nach dem Endboss das mythische Ei (und damit der Bonus-Kampf)?
static func egg_due() -> bool:
	return is_unlocked() and not is_caught()

## battle.gd: der Endboss ist gefallen, seine Relikte sind zerbrochen. Spielt beim ersten Mal das Outro und zeigt den
## Hinweis, danach kündigt das Ei den Bonus-Kampf an. Kehrt erst zurück, wenn alles weggeklickt ist.
static func after_final_boss(host: Node) -> void:
	# vor dem Freischalten prüfen: beim allerersten Sieg gibt es noch kein Ei
	var drop_egg := egg_due()
	if not SaveManager.save_data.get(OUTRO_KEY, false):
		SaveManager.save_data[OUTRO_KEY] = true
		SaveManager.save_game()
		var outro := StoryOutro.present(host)
		await outro.finished
		if not host.is_inside_tree():
			return
	if not is_unlocked():
		SaveManager.save_data[UNLOCK_KEY] = true
		SaveManager.save_game()
		var dialog := WorldEaterDialog.open(host)
		await dialog.closed
		if not host.is_inside_tree():
			return
	if drop_egg:
		State.world_eater_pending = true
		var signal_dialog := WorldEaterDialog.open(host, "WORLD_EATER_EGG_TITLE", "WORLD_EATER_EGG_TEXT")
		await signal_dialog.closed

## world_map.gd: der Run ist gewonnen, das Ei hat den Bonus-Kampf angekündigt und am Lagerfeuer wurde geheilt: der
## Weltenfresser stellt sich noch einmal (blendet in den Kampf über). Nur er, keine Boss-Relikte.
static func start_fight(host: Node) -> void:
	State.world_eater_pending = false
	State.is_boss_fight = false
	State.is_final_boss = false
	State.is_world_eater_fight = true
	Map.pending_enemies = Map.roll_boss_enemies(1, true)
	Map.pending_relics = []
	State.current_map_position = State.NO_MAP_POSITION
	BossTransitionScript.fade_out_to(host, BATTLE_SCENE)

## Als Start-Monster (Ei) hat der Weltenfresser nicht alle vier Elemente (sonst wäre er zu stark), sondern nur das, das
## gegen das erste Biom des Runs stark ist: so tritt er dort immer mit Vorteil an. Wild und als Endboss bleibt er
## Chaos. Aufruf beim Erzeugen des Eis (Helper.initial_mon, Helper.mon_from_egg), vor den Attacken-Vorschlägen.
static func apply_starter_element(mon: Monster) -> void:
	if not Monmap.mon_metainfos_by_name(mon._name).get("final_boss", false):
		return
	var path := Map.load_biome_path()
	if path.is_empty():
		return
	mon._type = strong_element_against(path[0])

## Grundelement, das gegen das Biom am stärksten ist (bei Gleichstand das erste in Skills.STRONG_AGAINST, damit
## gespeicherte Eier beim Laden dasselbe Element bekommen)
static func strong_element_against(biome: int) -> int:
	var best := 0
	var best_score := -INF
	for element in Skills.STRONG_AGAINST:
		var score := Skills.element_score(element, biome)
		if score > best_score:
			best_score = score
			best = element
	return best

## battle.gd: ein Monster wurde gefangen. Im Bonus-Kampf ist der Weltenfresser damit für immer freigeschaltet.
static func on_caught(mon: Monster) -> void:
	if State.is_world_eater_fight and mon._name == species():
		SaveManager.add_catched_monster_mon(mon._name)
