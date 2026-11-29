extends Node

## Run-Simulation: ein einfacher Bot spielt ganze Runs mit den echten Szenen (Karte, Kampf, Judgement, Level-Up,
## Belohnungen, Lager ...), ohne Fenster und im Zeitraffer. Start: tools/battle_sim/run_sim.sh --runs=N
## Gespeichert wird nichts (SaveManager.is_battle_sim).
##
## Was der Bot macht (Version 2):
## - Start: zufälliges Ei aus den freigeschalteten Arten, Ei-Attacken wie der Vorschlag im Konfigurator
## - Karte: Spur mit den meisten Lagern, Hubs, Shops und Trainern, danach immer das nächste Feld der Spur
## - Kampf: beste Karte nach der Gegner-KI-Bewertung, Element-Leihgabe, wenn der Effekt mehr bringt als die Aktion
##   des Partners, Fangen bei freiem Platz, deutlich stärkerem Monster oder einer starken Fähigkeit zum Einverleiben,
##   Items in Boss-Kämpfen (Netz und Köder beim Fangen)
## - Judgement: Fang auf freien Platz oder statt des schwächsten Teammitglieds (der Starter bleibt immer),
##   übrige Fänge geben ihre beste Fähigkeit an ein Teammitglied ab, wenn sie dort deutlich stärker ist
## - Level-Up: alle Beute einsammeln; Items aus der Tasche werden an freie Plätze im Team gehängt
## - Belohnungen (Relikt, Skill, Edelstein, Trank): erste Wahl, an das erste passende Monster
## - Shop: Essenz zuerst für Tränke (Element, das schlummernde Fähigkeiten weckt), dann Trophäen, dann Items
## - Trainer: kauft Fähigkeiten, die deutlich stärker sind als die schwächste des Monsters
## - Kerkermeister: Boss-Tränen für Ketten von Arten im Team (mit --meta auch für andere Arten)
## - Lager: heilt mit Essenz so weit wie möglich, Schatz: öffnen, wenn ein Schlüssel da ist, alles nehmen
## - Hub: Shop, Trainer, dann Lager; Glücksrad: drehen, Konfrontation: kämpfen, wenn das Team noch fit ist
## - Void: überspringen
## Optionen: --runs=N --seed=N --verbose --maxed (alle Arten mit 3 Aktionen, alle Ei-Attacken frei, alle Arten
## besessen; nur im Speicher) --meta (Spielstand wächst über die Runs mit, sonst startet jeder Run
## mit dem Spielstand von jetzt) --off=loans,items,shop,trainer,jailer,absorb (einzelne Teile abschalten)
## Ergebnis: Zeilen "RUN|" (pro Run) und "RUN_SUMMARY|".

const BattleBot := preload("res://tools/battle_sim/battle_bot.gd")
const WORLD_MAP := "res://script/scenes/world_map/world_map.tscn"
const BATTLE := "res://script/scenes/battle/battle.tscn"
const JUDGEMENT := "res://script/scenes/judgment/judgement.tscn"
const LEVEL_UP := "res://script/scenes/level_up/level_up.tscn"
const RUN_END := "res://script/scenes/run_end/run_end.tscn"
const HEAL_CAMP_SCENE := preload("res://script/scenes/heal_camp/heal_camp.tscn")
const SHOP_SCENE := preload("res://script/scenes/shop/shop.tscn")
const TRAINER_SCENE := preload("res://script/scenes/trainer/trainer.tscn")
const Treasure := preload("res://script/scenes/treasure/treasure.gd")
const GemField := preload("res://script/scenes/gems/gems.gd")

const TIME_SCALE := 10.0
## Pause (Spielzeit) nach jeder Aktion, bis Animationen und Szenenwechsel durch sind
const ACTION_PAUSE := 1.2
## so lange (Spielzeit) muss eine Szene stehen, bevor der Bot handelt
const SETTLE_TIME := 1.0
## Notbremse pro Run (Spielzeit) und pro Kampf (Runden)
const MAX_RUN_TIME := 20000.0
const MAX_BATTLE_ROUNDS := 60
## steht der Bot so lange (Spielzeit) ohne Aktion, ist er hängengeblieben
const STUCK_TIME := 120.0
## Konfrontation nur annehmen, wenn das Team noch so viel KP hat
const CONFRONT_MIN_HP := 0.6
## Lager bevorzugen, wenn das Team weniger KP hat
const CAMP_WANTED_HP := 0.6

var _runs := 5
var _seed := -1
var _verbose := false
var _meta := false
var _maxed := false
var _off: Array = []
## Spielstand beim Start der Simulation: jeder Run beginnt wieder damit (ohne --meta)
var _save_snapshot := {}

var _run := 0
var _results: Array = []
var _scene: Node
var _scene_time := 0.0
var _wait := 0.0
var _run_time := 0.0
var _idle_time := 0.0
var _started_ms := 0
var _bot: BattleBot
var _stats := {}
var _handled := {}
## gekaufte Trophäen pro Monster (instance id), jede dritte geht auf KP
var _gem_counts := {}

func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		match parts[0]:
			"runs": _runs = int(parts[1])
			"seed": _seed = int(parts[1])
			"verbose": _verbose = true
			"meta": _meta = true
			"maxed": _maxed = true
			"off": _off = Array(parts[1].split(",", false))
	if _seed >= 0:
		seed(_seed)
	Engine.time_scale = TIME_SCALE
	if _maxed:
		_max_out_save()
	_save_snapshot = SaveManager.save_data.duplicate(true)
	get_tree().node_added.connect(_on_node_added)
	_log("start: %d Runs" % _runs)
	_start_run.call_deferred()

func _on_node_added(node: Node) -> void:
	# Freischalt-Meldungen warten auf einen Klick: gleich wieder weg
	if node is EggUnlockDialog:
		node.queue_free.call_deferred()
	# Judgement: gefallene Monster ohne Letzten Willen (der Screen wartet auf Eingaben), Version 1
	if node.scene_file_path == JUDGEMENT:
		for fallen: Monster in State.fainted_own_mons:
			_stats.deaths.append(fallen._name)
		State.fainted_own_mons.clear()

# ─────────────────────────
# Run-Start (wie Ei-Auswahl und Konfigurator)

## Alles freigeschaltet (nur im Speicher): jede Art besessen, mit allen Ketten gesprengt und allen Ei-Attacken
func _max_out_save() -> void:
	var data := SaveManager.save_data
	for meta: Dictionary in Monmap.mons:
		if meta.get("final_boss", false):
			continue
		var mon_name: String = meta.name
		data.monsters[mon_name] = {"upgrade": meta.get("max_upgrades", 2)}
		if not data.catched_monsters.has(mon_name):
			data.catched_monsters.append(mon_name)
		var unlockable: Array = meta.get("unlockable_egg_skills", []).duplicate()
		unlockable.append_array(meta.get("milestone_egg_skills", {}).values())
		unlockable.append_array(meta.get("bounty_egg_skills", {}).values())
		for skill_name in unlockable:
			if not data.egg_skills.has(mon_name):
				data.egg_skills[mon_name] = []
			if not data.egg_skills[mon_name].has(skill_name):
				data.egg_skills[mon_name].append(skill_name)

## Ei-Konfigurator: die drei stärksten verfügbaren Ei-Attacken (mindestens eine muss einsetzbar sein)
func _choose_egg_skills(mon: Monster) -> void:
	var options: Array = []
	for skill_name in Skills.get_available_egg_skills(mon._name):
		var skill = Skills.carried_egg_skill(skill_name)
		if not skill.is_empty():
			options.append(skill)
	if options.is_empty():
		return
	options.sort_custom(func(a, b): return BattleBot.skill_value(mon, a) > BattleBot.skill_value(mon, b))
	if BattleBot.skill_value(mon, options[0]) <= 0.0:
		return
	mon._skills = []
	for skill in options.slice(0, 3):
		skill.scouted = true
		mon._skills.append(skill)

func _mon_info(mon: Monster, source: String) -> Dictionary:
	return {"name": mon._name, "rarity": Monmap.rarity_of(mon._name), "moves": BattleBot.own_moves(mon),
		"level": mon._level, "source": source}

func _start_run() -> void:
	if _run >= _runs:
		_finish()
		return
	if not _meta:
		SaveManager.save_data = _save_snapshot.duplicate(true)
	State.reset()
	State.boss_shards = int(SaveManager.save_data["boss_shards"])
	State.biome_path = Map.generate_biome_path()
	Map.generate_biome_pools(State.biome_path)
	var eggs := Helper.generate_mons({"count": 3, "initial": true})
	var starter: Monster = eggs.pick_random()
	_choose_egg_skills(starter)
	State.mons = [starter]
	State.starter = starter
	State.starter_name = starter._name
	_bot = BattleBot.new()
	_bot.catching = true
	_bot.loans = not _off.has("loans")
	_bot.using_items = not _off.has("items")
	_bot.verbose = _verbose
	_stats = {"starter": starter._name, "battles": 0, "catches": 0, "deaths": [], "fields": [], "skipped": [],
		"battle_log": [], "bought": [], "learned": [], "absorbed": [], "jailer": [], "lane": -1,
		"joined": [_mon_info(starter, "starter")], "caught": []}
	_run_time = 0.0
	_idle_time = 0.0
	_started_ms = Time.get_ticks_msec()
	_log("Run %d: Starter %s, Biome %s" % [_run + 1, starter._name, State.biome_path])
	_change_scene(WORLD_MAP)

func _change_scene(path: String) -> void:
	if get_tree().current_scene == self:
		get_tree().current_scene = null
	var old := get_tree().current_scene
	if old != null and old != self:
		get_tree().current_scene = null
		old.queue_free()
	var scene: Node = load(path).instantiate()
	get_tree().root.add_child(scene)
	get_tree().current_scene = scene

# ─────────────────────────
# Ablauf

func _process(delta: float) -> void:
	Engine.time_scale = TIME_SCALE
	var scene := get_tree().current_scene
	if scene == null or scene == self or not scene.is_inside_tree():
		return
	if scene != _scene:
		_scene = scene
		_scene_time = 0.0
		_wait = SETTLE_TIME
		_on_scene_entered(scene)
	_scene_time += delta
	_run_time += delta
	_idle_time += delta
	if scene.scene_file_path == RUN_END:
		_end_run("ende")
		return
	if _run_time > MAX_RUN_TIME:
		_end_run("timeout")
		return
	if _idle_time > STUCK_TIME:
		_end_run("hängt in %s" % _scene_label(scene))
		return
	_wait -= delta
	if _wait > 0.0:
		return
	var acted := false
	match scene.scene_file_path:
		BATTLE: acted = _battle_step(scene)
		JUDGEMENT: acted = _judgement_step(scene)
		LEVEL_UP: acted = _level_up_step(scene)
		WORLD_MAP: acted = _map_step(scene)
	if acted:
		_idle_time = 0.0
		_wait = ACTION_PAUSE

func _on_scene_entered(scene: Node) -> void:
	if scene.scene_file_path == BATTLE:
		_stats.battles += 1
		# Stufen beim Kampfbeginn: Team gegen Gegner (b = Biom-Boss, f = Boss-Feld)
		var kind := "b" if State.is_boss_fight else ("f" if scene.is_boss_battle else "")
		_stats.battle_log.append("B%d%s %s vs %s" % [State.map_level + 1, kind,
			State.mons.map(func(mon: Monster): return mon._level), State.enemy_mons.map(func(mon: Monster): return mon._level)])

func _scene_label(scene: Node) -> String:
	return scene.scene_file_path.get_file().get_basename()

# ─────────────────────────
# Kampf

func _battle_step(battle: Node) -> bool:
	if battle._battle_over:
		return false
	if battle.turn_wheel.round_number > MAX_BATTLE_ROUNDS:
		_end_run("Kampf zu lang")
		return false
	# Boss-Relikte stellen sich vor und warten auf "Start"
	if battle._relic_overlay != null and battle._relic_overlay.is_busy():
		return _press_buttons(battle._relic_overlay)
	var catches_before := State.catched_mons.size()
	var acted := _bot.step(battle)
	return acted or State.catched_mons.size() != catches_before

## Drückt den ersten sichtbaren, freigegebenen Knopf unter node
func _press_buttons(node: Node) -> bool:
	for button: Button in node.find_children("*", "Button", true, false):
		if button.is_visible_in_tree() and not button.disabled and button.modulate.a > 0.9:
			button.pressed.emit()
			return true
	return false

# ─────────────────────────
# Judgement: Fänge ins Team

func _judgement_step(judgement: Node) -> bool:
	if not judgement.is_node_ready() or judgement._farewell_open or judgement.dialog.visible:
		return false
	_stats.catches += judgement._new_mons.size()
	for mon: Monster in judgement._new_mons:
		_stats.caught.append(_mon_info(mon, "catch"))
	var team_before: Array = State.mons.duplicate()
	for _i in 2:
		var best: Monster = null
		for mon: Monster in judgement._pool:
			if best == null or BattleBot.power(mon) > BattleBot.power(best):
				best = mon
		if best == null:
			break
		if State.mons.size() < judgement.MAX_TEAM:
			judgement._place(best, State.mons.size())
			continue
		var weakest := BattleBot.weakest_replaceable()
		if weakest != null and BattleBot.power(best) > BattleBot.power(weakest):
			judgement._place(best, State.mons.find(weakest))
		break
	# wer nicht ins Team kommt, gibt seine beste Fähigkeit ab (wie judgement.gd _absorb, ohne Dialog)
	if not _off.has("absorb"):
		for owner: Monster in judgement._pool.duplicate():
			if owner == State.starter:
				continue
			var absorb := BattleBot.best_absorb(owner)
			if absorb.is_empty():
				continue
			BattleBot.teach(absorb.target, absorb.skill, absorb.index)
			judgement._remove(owner)
			_stats.absorbed.append("%s <- %s (%s)" % [absorb.target._name, absorb.skill.name, owner._name])
	for mon: Monster in State.mons:
		if not team_before.has(mon):
			_stats.joined.append(_mon_info(mon, "catch"))
	_log("  Team nach Judgement: %s" % [State.mons.map(_describe)])
	judgement._on_confirm_pressed()
	return true

# ─────────────────────────
# Level-Up: Beute einsammeln, weiter

func _level_up_step(level_up: Node) -> bool:
	for loot in level_up._loot_field.get_children():
		loot.on_taken.call()
	level_up._on_button_pressed()
	return true

# ─────────────────────────
# Karte

func _map_step(map: Node) -> bool:
	if not map.is_node_ready() or map.map_ui.modulate.a < 1.0:
		return false
	var overlays: Array = map.view_container.get_children().filter(func(child: Node):
		return child.is_inside_tree() and not child.is_queued_for_deletion() and child != map._inventory)
	if not overlays.is_empty():
		return _overlay_step(map, overlays.back())
	if not _off.has("items"):
		_equip_items()
	return _walk(map)

## Items aus der Tasche an freie Plätze im Team hängen (nur ausgerüstete lassen sich im Kampf einsetzen)
func _equip_items() -> void:
	for bag_index in State.bag.size():
		var item = State.bag[bag_index]
		if item == null:
			continue
		for mon: Monster in State.mons:
			var free := mon._items.find(null)
			if free == -1 and mon._items.size() < Items.SLOTS_PER_MON:
				free = mon._items.size()
			if free != -1:
				Items.swap({"mon": null, "index": bag_index}, {"mon": mon, "index": free})
				break

func _walk(map: Node) -> bool:
	var pos: Vector3 = State.current_map_position
	var nodes: Array = []
	for column in State.current_map:
		for node in column:
			if node != null:
				nodes.append(node)
	var options: Array
	if pos == State.NO_MAP_POSITION:
		options = nodes.filter(func(node): return node._pos.y == 0)
		if options.size() > 1:
			options = [_best_lane_start(options, nodes)]
	else:
		options = nodes.filter(func(node): return map.can_walk_to(node, pos))
	if options.is_empty():
		if pos != State.NO_MAP_POSITION and State.current_map.size() > 0 and pos.y + 1 == State.current_map[0].size():
			_log("  Biom %d: Boss" % [State.map_level + 1])
			_stats.fields.append("BOSS%d" % [State.map_level + 1])
			map._on_boss_button_pressed()
			return true
		# keine Fortsetzung der Spur: irgendein Feld der nächsten Reihe
		options = nodes.filter(func(node): return node._pos.y == pos.y + 1)
		if options.is_empty():
			return false
	var node = _choose_field(options)
	var label: String = node._name_map.get(node._type, str(node._type))
	_stats.fields.append(label)
	if _verbose:
		_log("  Biom %d Reihe %d: %s" % [State.map_level + 1, int(node._pos.y) + 1, label])
	map.call_map_event(node)
	return true

## Spur mit den nützlichsten Feldern: Lager und Hubs zum Heilen, Shop und Trainer, Kerkermeister mit Tränen
const LANE_WEIGHTS := {
	Map.PATH_TYPE.CAMP: 2.0, Map.PATH_TYPE.HUB: 3.0, Map.PATH_TYPE.SHOP: 1.5, Map.PATH_TYPE.TRAINER: 1.5,
	Map.PATH_TYPE.TREASURE: 0.5, Map.PATH_TYPE.GEM: 1.0, Map.PATH_TYPE.EVENT: 0.5, Map.PATH_TYPE.COMBAT: 0.3,
}

func _best_lane_start(starts: Array, nodes: Array):
	var best = null
	var best_score := -1.0
	for start in starts:
		var score := randf() * 0.1
		for node in nodes:
			if node._pos.z != start._pos.z:
				continue
			score += LANE_WEIGHTS.get(node._type, 0.0)
			if node._type == Map.PATH_TYPE.JAILER and State.boss_shards > 0 and not _off.has("jailer"):
				score += 2.0
		if score > best_score:
			best = start
			best_score = score
	_stats.lane = int(best._pos.z)
	return best

func _choose_field(options: Array):
	if options.size() == 1:
		return options[0]
	if _team_hp_share() < CAMP_WANTED_HP:
		var camps := options.filter(func(node): return node._type in [Map.PATH_TYPE.CAMP, Map.PATH_TYPE.HUB])
		if not camps.is_empty():
			return camps.pick_random()
	return options.pick_random()

# ─────────────────────────
# Fenster auf der Karte

func _overlay_step(map: Node, overlay: Node) -> bool:
	var kind := _overlay_kind(overlay)
	# jedes Fenster erst kurz stehen lassen (Intro-Animationen)
	var first: bool = not _handled.has(overlay.get_instance_id())
	_handled[overlay.get_instance_id()] = true
	if first:
		return true
	if _verbose:
		_log("  Fenster %s (Essenz %d, KP %.0f%%)" % [kind, State.ep, _team_hp_share() * 100])
	match kind:
		"relic_reward", "skill_reward", "gems", "potion_reward":
			_take_first_reward(overlay)
		"treasure":
			_open_treasure(overlay)
		"heal_camp":
			_heal(overlay)
		"hub_camp":
			_hub(map, overlay)
		"shop":
			if not _off.has("shop"):
				_shop(overlay)
			overlay.close()
		"trainer":
			if not _off.has("trainer"):
				_trainer(overlay)
			overlay.close()
		"jailer":
			if not _off.has("jailer"):
				_jailer(overlay)
			overlay.close()
		"wheel_event":
			if overlay._ok_button.visible:
				overlay.close()
			elif not overlay._spin_button.disabled:
				overlay._spin()
		"confrontation_event":
			if _team_hp_share() >= CONFRONT_MIN_HP:
				overlay._fight()
			else:
				overlay.close()
		_:
			# Void und alles Unbekannte: überspringen
			_stats.skipped.append(kind)
			if overlay.has_method("close"):
				overlay.close()
			else:
				overlay.queue_free()
	return true

func _overlay_kind(overlay: Node) -> String:
	var script: Script = overlay.get_script()
	if script == null:
		return overlay.get_class()
	var path := script.resource_path
	if path == "":
		path = script.get_base_script().resource_path if script.get_base_script() else ""
	return path.get_file().get_basename()

## Erste Belohnung an das erste Monster, das sie nehmen kann (Skills nur mit freiem Platz, sonst überspringen)
func _take_first_reward(dialog: Node) -> void:
	for card in dialog._takeable_cards():
		if card.sold or card.is_queued_for_deletion():
			continue
		if card.drag.get("bag", false):
			card.drag.on_drop.call()
			dialog._taken(card)
			return
		var mons: Array = card.drag.mons.call() if card.drag.mons is Callable else card.drag.mons
		var can_drop: Callable = card.drag.get("can_drop", Callable())
		mons = mons.filter(func(mon): return not can_drop.is_valid() or can_drop.call(mon))
		if card.drag.has("skill"):
			mons = mons.filter(func(mon: Monster): return mon._skills.size() < Skills.MAX_SKILLS \
				and Skills.can_use(mon, card.drag.skill))
		if mons.is_empty():
			continue
		card.drag.on_drop.call(mons[0])
		dialog._taken(card)
		return
	dialog.close()

## Hub: erst heilen, wenn es knapp ist, dann Shop und Trainer, zum Schluss mit dem Rest heilen
func _hub(map: Node, hub: Node) -> void:
	var stage: int = hub.get_meta("bot_stage", 0)
	hub.set_meta("bot_stage", stage + 1)
	var station: PackedScene = null
	match stage:
		0: station = HEAL_CAMP_SCENE if _team_hp_share() < 0.5 else null
		1: station = SHOP_SCENE
		2: station = TRAINER_SCENE
		3: station = HEAL_CAMP_SCENE
		_:
			hub.close()
			return
	if station == null:
		return
	var node := station.instantiate()
	map.view_container.add_child(node)
	node.visible = true

## Shop: Tränke, dann Trophäen, dann Items, solange die Essenz reicht (Relikte nicht)
func _shop(shop: Node) -> void:
	var cards: Array = shop._price_labels.keys().filter(func(card): return not card.sold)
	for card in cards.filter(func(card): return card.drag.has("element")):
		var pick := _potion_pick()
		if pick.is_empty() or not _can_pay(shop, card):
			break
		var parts := Treasure.potion_card_parts(shop, pick.element)
		parts.drag.on_drop.call(pick.mon)
		_pay(shop, card, "Trank %s -> %s" % [BattleBot.tr_combo(pick.element), pick.mon._name])
	for card in cards.filter(func(card): return card.drag.has("stat")):
		if not _can_pay(shop, card):
			break
		var mon: Monster = _gem_receiver()
		var stat := _gem_stat(mon)
		var parts := GemField.gem_card_parts(shop, stat, shop._trophy_bonus)
		parts.drag.on_drop.call(mon)
		_pay(shop, card, "Trophäe %s -> %s" % [stat, mon._name])
	for card in cards.filter(func(card): return card.drag.has("offer")):
		if not _can_pay(shop, card):
			continue
		card.drag.on_drop.call()
		_pay(shop, card, "Item %s" % card.drag.title)

func _can_pay(shop: Node, card) -> bool:
	return State.ep >= shop.price_of(card)

func _pay(shop: Node, card, label: String) -> void:
	shop.pay(card)
	_stats.bought.append(label)

## Bester Trank: das Element, das bei einem Teammitglied die meisten schlummernden Fähigkeiten weckt;
## sonst eins, das das Team noch nicht hat (für Leihgaben und Kombis)
func _potion_pick() -> Dictionary:
	var best := {}
	var team_mask := 0
	for mon: Monster in State.mons:
		team_mask |= mon._type
	for mon: Monster in State.mons:
		for element in Treasure.ELEMENTS:
			if not mon.can_gain_element(element):
				continue
			var score := randf() * 0.1
			for skill in mon._skills:
				if Skills.missing_elements(mon, skill).has(element):
					score += 3.0
			if not team_mask & element:
				score += 1.0
			if best.is_empty() or score > best.score:
				best = {"mon": mon, "element": element, "score": score}
	return best

## Trophäen gehen an das Monster mit den wenigsten
func _gem_receiver() -> Monster:
	var best: Monster = State.mons[0]
	for mon: Monster in State.mons:
		if mon._gems.size() < best._gems.size():
			best = mon
	return best

## Angriffswert, mit dem die meisten Schadens-Skills des Monsters rechnen, jede dritte Trophäe auf KP
func _gem_stat(mon: Monster) -> String:
	var physical := 0
	var magical := 0
	for skill in mon._skills:
		if Skills.is_damage_skill(skill):
			if Skills.is_physical(skill):
				physical += 1
			else:
				magical += 1
	var count: int = _gem_counts.get(mon.get_instance_id(), 0)
	_gem_counts[mon.get_instance_id()] = count + 1
	if count % 3 == 2:
		return "hp"
	return "atk" if physical >= magical else "s_atk"

## Trainer: so lange die stärkste Verbesserung kaufen, wie die Essenz reicht
func _trainer(trainer: Node) -> void:
	while true:
		var best := {}
		for card in trainer._cards:
			if card.is_queued_for_deletion() or State.ep < trainer.price_of(card):
				continue
			for mon: Monster in State.mons:
				var gain := BattleBot.learn_gain(mon, card.drag.skill)
				if not gain.is_empty() and (best.is_empty() or gain.gain > best.gain):
					best = {"card": card, "mon": mon, "index": gain.index, "gain": gain.gain}
		if best.is_empty():
			return
		BattleBot.teach(best.mon, best.card.drag.skill, best.index)
		_stats.learned.append("%s <- %s" % [best.mon._name, best.card.drag.skill.name])
		trainer.pay(best.card)

## Kerkermeister: Ketten von Arten im Team sprengen (Boss-Tränen), mit --meta auch von anderen Arten
func _jailer(jailer: Node) -> void:
	jailer._end_intro()
	var team_names: Array = State.mons.map(func(mon: Monster): return mon._name)
	for _round in 10:
		var target = null
		for slot in jailer._slots:
			if slot.freed or not jailer.affordable(slot.mon_name):
				continue
			if team_names.has(slot.mon_name):
				target = slot
				break
			if _meta and target == null:
				target = slot
		if target == null:
			return
		jailer._bribe()
		jailer.cage_clicked(target)
		_stats.jailer.append({"name": target.mon_name, "rarity": Monmap.rarity_of(target.mon_name),
			"moves": Monster.BASE_MOVES + jailer.upgrade_level(target.mon_name), "in_team": team_names.has(target.mon_name)})

func _open_treasure(treasure: Node) -> void:
	if not treasure._is_open:
		if State.keys <= 0:
			treasure.close()
			return
		treasure._open()
		return
	for card in treasure._takeable_cards().duplicate():
		card.drag.on_drop.call()
		treasure._taken(card)
	treasure.close()

## Mit Essenz heilen, bis das am stärksten verletzte Monster voll ist oder die Essenz alle
func _heal(camp: Node) -> void:
	var missing := 0.0
	for mon: Monster in camp._lost_hp_after:
		missing = maxf(missing, camp._lost_hp_after[mon])
	var endless: bool = Relics.works(camp.ENDLESS_FIRE)
	while missing > 0.0:
		if endless:
			camp.feed_relic()
			missing -= camp.ENDLESS_FIRE_HP
		elif camp.can_feed(1):
			var amount: int = 10 if missing >= 10 * camp.HP_PER_GOLD and camp.can_feed(10) else \
				(5 if missing >= 5 * camp.HP_PER_GOLD and camp.can_feed(5) else 1)
			camp.feed(amount)
			missing -= amount * camp.HP_PER_GOLD
		else:
			break
	camp._leave()

# ─────────────────────────
# Auswertung

func _team_hp_share() -> float:
	var total := 0.0
	var left := 0.0
	for mon: Monster in State.mons:
		total += mon.hp()
		left += maxf(mon.hp() - mon._lost_hp, 0.0)
	return left / total if total > 0.0 else 0.0

func _end_run(status: String) -> void:
	var result := {
		"run": _run + 1,
		"status": status,
		"won": State.run_won,
		"biome_reached": State.map_level + 1,
		"row": int(State.current_map_position.y) + 1 if State.current_map_position != State.NO_MAP_POSITION else 0,
		"battles": _stats.battles,
		"catches": State.run_catches,
		"kills": State.run_kills,
		"starter": _stats.starter,
		"team_end": State.mons.map(_describe),
		"deaths": State.run_deaths.map(func(d): return "%s L%d <- %s L%d" % [d.victim, d.victim_level, d.killer, d.killer_level]),
		"battle_log": _stats.battle_log,
		"relics": State.relics.duplicate(),
		"ep": State.ep,
		"fields": _stats.fields,
		"lane": _stats.lane,
		"bought": _stats.bought,
		"learned": _stats.learned,
		"absorbed": _stats.absorbed,
		"jailer": _stats.jailer,
		"loans": _bot.loan_counts,
		"items_used": _bot.item_counts,
		"team_moves": State.mons.map(func(mon: Monster): return BattleBot.own_moves(mon)),
		"joined": _stats.joined,
		"caught": _stats.caught,
		"skipped": _stats.skipped,
		"game_seconds": roundi(_run_time),
		"real_s": snappedf((Time.get_ticks_msec() - _started_ms) / 1000.0, 0.1),
	}
	_results.append(result)
	print("RUN|", JSON.stringify(result))
	_run += 1
	_scene = null
	var old := get_tree().current_scene
	if old != null and old != self:
		get_tree().current_scene = null
		old.queue_free()
	await get_tree().process_frame
	await get_tree().process_frame
	_start_run()

func _describe(mon: Monster) -> String:
	return "%s L%d" % [mon._name, mon._level]

func _finish() -> void:
	var wins := _results.filter(func(r): return r.won).size()
	var biomes := {}
	for r in _results:
		biomes[r.biome_reached] = biomes.get(r.biome_reached, 0) + 1
	print("RUN_SUMMARY|", JSON.stringify({
		"runs": _results.size(),
		"wins": wins,
		"stuck": _results.filter(func(r): return r.status != "ende").size(),
		"biome_reached": biomes,
		"avg_real_s": snappedf(_results.reduce(func(a, r): return a + r.real_s, 0.0) / maxf(_results.size(), 1), 0.1),
	}))
	_print_report()
	get_tree().quit()

# ─────────────────────────
# Bericht am Ende (Zeilen "REPORT|"), lesbar ohne weitere Auswertung

func _report(text := "") -> void:
	print("REPORT| ", text)

func _rarity_name(rarity: int) -> String:
	return String(Enums.MON_RARITY.keys()[rarity]).capitalize()

func _pct(part: float, whole: float) -> String:
	return "%d%%" % roundi(100.0 * part / maxf(whole, 1.0))

## Zählt rows nach key und gibt "Wert: Anzahl (Anteil)" zurück, sortiert nach Wert
func _breakdown(rows: Array, key: String, labels := Callable()) -> String:
	var counts := {}
	for row in rows:
		counts[row[key]] = counts.get(row[key], 0) + 1
	var keys := counts.keys()
	keys.sort()
	var parts := PackedStringArray()
	for k in keys:
		var label: String = labels.call(k) if labels.is_valid() else str(k)
		parts.append("%s %d (%s)" % [label, counts[k], _pct(counts[k], rows.size())])
	return ", ".join(parts) if not parts.is_empty() else "-"

func _print_report() -> void:
	var n := _results.size()
	var wins := _results.filter(func(r): return r.won).size()
	var mode := "alles freigeschaltet (--maxed)" if _maxed else "Spielstand von jetzt"
	if _meta:
		mode += ", Fortschritt wächst über die Runs (--meta)"
	_report("==================== BERICHT ====================")
	_report("Runs: %d | Modus: %s | abgeschaltet: %s" % [n, mode, ", ".join(_off) if not _off.is_empty() else "nichts"])
	_report("Siege: %d (%s)" % [wins, _pct(wins, n)])
	var reached := PackedStringArray()
	for biome in range(1, 7):
		var count := _results.filter(func(r): return r.biome_reached == biome and not r.won).size()
		if count > 0:
			reached.append("Biom %d: %d" % [biome, count])
	_report("Verloren in: " + ", ".join(reached))
	# Kampf, in dem der Run endete
	var lost := {}
	for r in _results:
		if r.won or r.battle_log.is_empty():
			continue
		var entry: String = r.battle_log.back()
		var kind := "Biom-Boss" if entry.substr(2, 1) == "b" else ("Boss-Feld" if entry.substr(2, 1) == "f" else "normaler Kampf")
		var key := "Biom %s %s" % [entry.substr(1, 1), kind]
		lost[key] = lost.get(key, 0) + 1
	var lost_keys := lost.keys()
	lost_keys.sort()
	_report("Letzter Kampf: " + ", ".join(lost_keys.map(func(k): return "%s %d" % [k, lost[k]])))
	var stuck := _results.filter(func(r): return r.status != "ende")
	if not stuck.is_empty():
		_report("Abgebrochen: %d (%s)" % [stuck.size(), ", ".join(stuck.map(func(r): return r.status))])

	_report()
	_report("--- Gefangene Monster ---")
	var caught: Array = []
	var joined: Array = []
	for r in _results:
		caught.append_array(r.caught)
		joined.append_array(r.joined.filter(func(m): return m.source == "catch"))
	_report("Gefangen: %d (Ø %.1f pro Run), davon ins Team: %d" % [caught.size(), float(caught.size()) / maxf(n, 1), joined.size()])
	_report("Aktionen der Fänge (als eigenes Monster): " + _breakdown(caught, "moves", func(k): return "%dx" % k))
	_report("Aktionen der Fänge, die ins Team kamen:  " + _breakdown(joined, "moves", func(k): return "%dx" % k))
	_report("Seltenheit der Fänge:                    " + _breakdown(caught, "rarity", _rarity_name))
	_report("Seltenheit der Fänge, die ins Team kamen: " + _breakdown(joined, "rarity", _rarity_name))
	var starters: Array = []
	for r in _results:
		starters.append(r.joined[0])
	_report("Starter: Aktionen " + _breakdown(starters, "moves", func(k): return "%dx" % k) + " | Seltenheit " + _breakdown(starters, "rarity", _rarity_name))

	_report()
	_report("--- Kerkermeister ---")
	var upgrades: Array = []
	for r in _results:
		for u in r.jailer:
			var row: Dictionary = u.duplicate()
			row.run = r.run
			upgrades.append(row)
	if upgrades.is_empty():
		_report("keine Ketten gesprengt")
	else:
		_report("Ketten gesprengt: %d in %d Runs" % [upgrades.size(), _results.filter(func(r): return not r.jailer.is_empty()).size()])
		var per_species := {}
		for u in upgrades:
			var entry: Dictionary = per_species.get(u.name, {"count": 0, "rarity": u.rarity, "moves": 0, "first_run": u.run})
			entry.count += 1
			entry.moves = maxi(entry.moves, u.moves)
			per_species[u.name] = entry
		for mon_name in per_species:
			var e: Dictionary = per_species[mon_name]
			# wie oft die Art nach dem ersten Upgrade noch im Team war (spätere Runs, nur mit --meta aussagekräftig)
			var later := _results.filter(func(r): return r.run > e.first_run and r.joined.any(func(m): return m.name == mon_name)).size()
			_report("  Art %s (%s): %dx verbessert, zuletzt %d Aktionen, erstes Mal in Run %d, danach in %d Runs im Team" % [
				mon_name, _rarity_name(e.rarity), e.count, e.moves, e.first_run, later])

	_report()
	_report("--- Arten im Team (häufigste 15) ---")
	var species := {}
	for r in _results:
		var seen := {}
		for m in r.joined:
			if seen.has(m.name):
				continue
			seen[m.name] = true
			var e: Dictionary = species.get(m.name, {"runs": 0, "starter": 0, "rarity": m.rarity, "moves": 0, "biome": 0, "wins": 0})
			e.runs += 1
			e.starter += 1 if m.source == "starter" else 0
			e.moves += m.moves
			e.biome += r.biome_reached
			e.wins += 1 if r.won else 0
			species[m.name] = e
	var names := species.keys()
	names.sort_custom(func(a, b): return species[a].runs > species[b].runs)
	for mon_name in names.slice(0, 15):
		var e: Dictionary = species[mon_name]
		_report("  Art %s (%s): in %d Runs (%d als Starter), Ø %.1f Aktionen, Ø bis Biom %.1f, Siege %d" % [
			mon_name, _rarity_name(e.rarity), e.runs, e.starter, float(e.moves) / e.runs, float(e.biome) / e.runs, e.wins])

	_report()
	_report("--- Kampf und Einkauf ---")
	var loans := {}
	var items := {}
	var bought := {}
	for r in _results:
		for k in r.loans:
			loans[k] = loans.get(k, 0) + r.loans[k]
		for k in r.items_used:
			items[k] = items.get(k, 0) + r.items_used[k]
		for b in r.bought:
			var kind: String = b.split(" ")[0]
			bought[kind] = bought.get(kind, 0) + 1
	_report("Element-Leihgaben: %s (in %d Runs)" % [JSON.stringify(loans), _results.filter(func(r): return not r.loans.is_empty()).size()])
	_report("Items eingesetzt: " + JSON.stringify(items))
	_report("Shop-Käufe: %s | Trainer: %d | Fähigkeiten übernommen: %d" % [JSON.stringify(bought),
		_results.reduce(func(a, r): return a + r.learned.size(), 0), _results.reduce(func(a, r): return a + r.absorbed.size(), 0)])
	_report("Ø Kämpfe pro Run: %.1f | Ø Essenz am Ende: %.1f" % [
		_results.reduce(func(a, r): return a + r.battles, 0) / maxf(n, 1), _results.reduce(func(a, r): return a + r.ep, 0) / maxf(n, 1)])
	_report("=================================================")

func _log(text: String) -> void:
	print("SIM_LOG| ", text)
