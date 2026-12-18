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
## mit dem Spielstand von jetzt) --off=loans,items,shop,trainer,jailer,absorb,triple,wake (einzelne Teile abschalten;
## triple = keine Planung auf Dreier-Kombos: Zweier-Skill + ein geliehenes Element, vor allem Vulkan)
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

const TIME_SCALE := 20.0
## Pause (Spielzeit) nach jeder Aktion, bis Animationen und Szenenwechsel durch sind
const ACTION_PAUSE := 0.5
## so lange (Spielzeit) muss eine Szene stehen, bevor der Bot handelt
const SETTLE_TIME := 0.5
## Notbremse pro Run (Spielzeit) und pro Kampf (Runden)
const MAX_RUN_TIME := 20000.0
const MAX_BATTLE_ROUNDS := 60
## steht der Bot so lange (Spielzeit) ohne Aktion, ist er hängengeblieben
const STUCK_TIME := 120.0
## Konfrontation nur annehmen, wenn das Team noch so viel KP hat
const CONFRONT_MIN_HP := 0.6
## Lager bevorzugen, wenn das Team weniger KP hat
const CAMP_WANTED_HP := 0.6
## Heilen nur so weit, bis jedes Monster so viel KP hat, der Rest der Essenz bleibt für Tränke und Trophäen
const HEAL_TARGET := 1.0
## Items nur, wenn danach noch Essenz übrig ist, und höchstens so viele gleiche
const MAX_SAME_ITEMS := 2

var _runs := 5
var _seed := -1
var _verbose := false
var _meta := false
var _maxed := false
## Ei-Attacken des Starters: "best" (die drei stärksten) oder "random" (Vorschlag des Spiels)
var _egg_skills := "best"
## Seltenheit des Starters (-1 = zufälliges Ei wie im Spiel)
var _starter_rarity := -1
## nur den Bericht aus gespeicherten RUN-Zeilen erstellen (Datei mit Zeilen "RUN|{...}")
var _report_from := ""
var _off: Array = []
## Mitschrift von Kämpfen dieser Arten, z. B. "2f" (Boss-Feld in Biom 2), "3" (normaler Kampf in Biom 3), "2b" (Biom-Boss).
## Ausgegeben werden nur verlorene Kämpfe (Zeilen "TRACE|"), mit --trace-all alle.
var _trace_kinds: Array = []
## Gefallene des letzten Kampfs, warten im Judgement auf den Letzten Willen
var _pending_fallen: Array = []
## Chronik: Notizen zur Ei-Auswahl (vor _stats), läuft gerade ein Kampf, zuletzt gemeldetes Biom
var _egg_notes: Array = []
var _battle_open := false
var _chron_level := -1
var _trace_all := false
## Bericht-Modus: Chronik jedes Runs als Textdatei hierhin (run_parallel.sh setzt das)
var _chronicle_dir := ""
## Starter nie austauschen (Standard ohne --maxed)
var _keep_starter := false
## Items im Shop kaufen (Spieler-Reihenfolge: Element, Trophäen, keine Items) – mit --shop-items wieder an
var _shop_items := false
## Test: die Reihe vor jedem festen Boss-Feld (map_settings "bosses", nicht die zufälligen) wird zu Lagern
var _camp_before_boss := false
var _camped_map := -1
## Test: Gegnerstufe = Teamstufe + 0..1 (Boss-Felder, Biom-Boss und Kopfgelder mit ihrem üblichen Bonus) statt der
## Referenzstufe des kampfreichsten Pfads
var _level_follow_team := false
## Test: vor jedem Kampf alle lebenden Monster voll heilen (Obergrenze ohne KP-Verschleiß)
var _full_heal := false
## Test: nach jedem gewonnenen Kampf heilen alle lebenden Monster diesen Anteil ihrer max. KP (0 = aus)
var _heal_after := 0.0
## Debug-Schalter "Gleiche Wilde Monster Level" (DebugSettings) für die Simulation setzen, nur im Speicher
var _same_levels := false
## Test: Gegnerstufe zwischen Pfad-Stufe (0) und Teamstufe +0..1 (1), z. B. 0.5 = Mittelwert
var _level_blend := 0.0
## Art der laufenden Mitschrift ("4f" ...), nur diese gehen zusätzlich als TRACE-Zeilen raus
var _trace_kind := ""
## Treffer, der noch auf seine Fähigkeit wartet (skill_vfx kommt nach dem Treffer)
var _pending_hit := {}
## Kampfbeginn für den gelernten KP-Verlust
var _battle_hp_before := 1.0
var _battle_enemies: Array = []
var _battle_boss_field := false
var _trace: Array = []
var _trace_round := -1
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
			"egg-skills": _egg_skills = parts[1]
			"starter-rarity": _starter_rarity = Enums.MON_RARITY.get(parts[1].to_upper(), -1)
			"report-from": _report_from = parts[1]
			"off": _off = Array(parts[1].split(",", false))
			"trace": _trace_kinds = Array(parts[1].split(",", false))
			"trace-all": _trace_all = true
			"chronicle-dir": _chronicle_dir = parts[1]
			"keep-starter": _keep_starter = true
			"shop-items": _shop_items = true
			"camp-before-boss": _camp_before_boss = true
			"level-follow-team": _level_follow_team = true
			"full-heal": _full_heal = true
			"heal-after": _heal_after = float(parts[1])
			"same-levels": _same_levels = true
			"level-blend": _level_blend = float(parts[1])
	if _report_from != "":
		_load_results(_report_from)
		_print_report()
		get_tree().quit()
		return
	if _seed >= 0:
		seed(_seed)
	Engine.time_scale = TIME_SCALE
	if _maxed:
		_max_out_save()
	BattleBot.starter_locked = _keep_starter or not _maxed
	DebugSettings._same_wild_levels = _same_levels
	_save_snapshot = SaveManager.save_data.duplicate(true)
	get_tree().node_added.connect(_on_node_added)
	# Kampfverlauf für die Chronik: immer mitschreiben
	Events.enemy_turn_started.connect(_trace_enemy_turn)
	Events.monster_hit_with_element.connect(_trace_hit)
	Events.skill_vfx.connect(_trace_skill)
	Events.monster_faints.connect(_trace_faint)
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
		# der Letzte-Wille-Screen wartet auf Eingaben: der Bot entscheidet selbst (_last_will im Judgement-Schritt)
		_pending_fallen = State.fainted_own_mons.duplicate()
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
	_egg_notes = ["Ei-Attacken zur Wahl (Wert pro Aktion): " + ", ".join(options.map(func(skill):
		return "%s %.0f" % [_skill_label(mon, skill), BattleBot.skill_value(mon, skill)]))]
	# bestes Dreier-Set nach loadout_score (Grundangriff ohne CD, Schild für den Tank), nicht nur die drei stärksten
	var best: Array = options.slice(0, 3)
	var best_score := BattleBot.loadout_score(mon, best)
	for i in options.size():
		for j in range(i + 1, options.size()):
			for k in range(j + 1, options.size()):
				var trial: Array = [options[i], options[j], options[k]]
				var score := BattleBot.loadout_score(mon, trial)
				if score > best_score:
					best = trial
					best_score = score
	mon._skills = []
	for skill in best:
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
	var starter: Monster
	if _starter_rarity >= 0:
		var names: Array = Monmap.mons.filter(func(meta): return meta.get("rarity", 0) == _starter_rarity \
			and not meta.get("final_boss", false)).map(func(meta): return meta.name)
		starter = Helper.initial_mon(names.pick_random())
	else:
		var eggs := Helper.generate_mons({"count": 3, "initial": true})
		starter = eggs.pick_random()
	_egg_notes = []
	State.mons = [starter]
	if _egg_skills == "best":
		_choose_egg_skills(starter)
	State.mons = [starter]
	State.starter = starter
	State.starter_name = starter._name
	_bot = BattleBot.new()
	_bot.catching = true
	_bot.loans = not _off.has("loans")
	# wake = Leihgaben wecken keine gesperrten/schlummernden Skills (Spiel und Bot), zum Vergleichen
	ElementLoan.wake_enabled = not _off.has("wake")
	BattleBot.wake_learning = not _off.has("wake")
	_bot.using_items = not _off.has("items")
	_bot.focus_fire = not _off.has("focus")
	_bot.avoid_thorns = not _off.has("thorns")
	BattleBot.few_catches = not _off.has("fewcatch")
	BattleBot.triple_planning = not _off.has("triple")
	_bot.verbose = _verbose
	_stats = {"starter": starter._name, "battles": 0, "catches": 0, "deaths": [], "fields": [], "skipped": [],
		"battle_log": [], "bought": [], "learned": [], "absorbed": [], "jailer": [], "lane": -1,
		"joined": [_mon_info(starter, "starter")], "caught": [], "relic_picks": [], "last_will": [], "chronicle": [], "level_gaps": [], "swaps": []}
	_battle_open = false
	_chron_level = -1
	_chron("Start: %s, Biome %s" % [_mon_label(starter), " → ".join(State.biome_path.map(_element_name))])
	for note in _egg_notes:
		_chron(note)
	_chron_team("Start-Team")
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
	if _battle_open and scene.scene_file_path != RUN_END:
		if _heal_after > 0.0:
			for mon: Monster in State.mons:
				if mon.is_alive():
					mon._lost_hp = maxf(mon._lost_hp - mon.hp() * _heal_after, 0.0)
		_learn_loss(_battle_hp_before, _battle_enemies, _battle_boss_field)
		_chron_battle_end("gewonnen")
	# Kampf mit Mitschrift vorbei und der Run geht weiter: gewonnen (oder gefangen)
	if not _trace.is_empty() and scene.scene_file_path != RUN_END:
		_flush_trace("gewonnen")
	if scene.scene_file_path == BATTLE:
		_stats.battles += 1
		# Stufen beim Kampfbeginn: Team gegen Gegner (b = Biom-Boss, f = Boss-Feld)
		var kind := "b" if State.is_boss_fight else ("f" if scene.is_boss_battle else "")
		if _level_follow_team:
			_set_enemy_levels_from_team(kind, 1.0)
		elif _level_blend > 0.0:
			_set_enemy_levels_from_team(kind, _level_blend)
		_chron_battle_start(kind)
		_battle_hp_before = _lowest_hp_share()
		_battle_enemies = State.enemy_mons.duplicate()
		_battle_boss_field = kind == "f"
		_start_trace(scene, "%d%s" % [State.map_level + 1, kind])
		_stats.level_gaps.append({"biome": State.map_level + 1, "kind": kind,
			"gap": _avg_level(State.enemy_mons) - _avg_level(State.mons), "spread": _level_spread()})
		_stats.battle_log.append("B%d%s %s vs %s" % [State.map_level + 1, kind,
			State.mons.map(func(mon: Monster): return mon._level), State.enemy_mons.map(func(mon: Monster): return mon._level)])

func _scene_label(scene: Node) -> String:
	return scene.scene_file_path.get_file().get_basename()

# ─────────────────────────
# Kampf

func _battle_step(battle: Node) -> bool:
	if battle._battle_over:
		return _close_final_dialogs(battle)
	if battle.turn_wheel.round_number > MAX_BATTLE_ROUNDS:
		_end_run("Kampf zu lang")
		return false
	# Boss-Relikte stellen sich vor und warten auf "Start"
	if battle._relic_overlay != null and battle._relic_overlay.is_busy():
		return _press_buttons(battle._relic_overlay)
	if not _trace.is_empty() and battle.turn_wheel.round_number != _trace_round:
		_trace_round = battle.turn_wheel.round_number
		_trace.append("── Runde %d%s: %s" % [_trace_round, " (Mikrofon: alle Züge fallen aus)" if BossRelics.silences_round(_trace_round) else "",
			" | ".join((State.mons + State.enemy_mons).map(_trace_hp))])
	var catches_before := State.catched_mons.size()
	var acted := _bot.step(battle)
	return acted or State.catched_mons.size() != catches_before

## Nach dem Endboss (WorldEater.after_final_boss, Difficulty.on_final_boss_beaten): Outro überspringen, Dialoge schließen.
## close() der Dialoge wartet eine kurze Schonfrist (echte Zeit) ab, bis dahin einfach erneut versuchen.
func _close_final_dialogs(battle: Node) -> bool:
	var acted := false
	for node in battle.find_children("*", "", true, false):
		if node is StoryOutro and not node._done:
			node._finish()
			acted = true
		elif (node is UnlockDialog or node is WorldEaterDialog) and not node._closed:
			node.close()
			acted = true
	return acted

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
	if not _pending_fallen.is_empty():
		var fallen_mons := _pending_fallen.duplicate()
		_pending_fallen.clear()
		if not _off.has("lastwill"):
			for fallen: Monster in fallen_mons:
				_last_will(judgement, fallen)
	_stats.catches += judgement._new_mons.size()
	for mon: Monster in judgement._new_mons:
		_stats.caught.append(_mon_info(mon, "catch"))
		_chron("Judgement: Fang %s, Stärke %.0f | %s" % [_mon_label(mon), BattleBot.power(mon),
			", ".join(mon._skills.map(func(skill): return _skill_label(mon, skill)))])
	var team_before: Array = State.mons.duplicate()
	# Fänge nach Stärke: freier Platz, sonst Tausch nach Rolle (Tank > Tank, Phys > Phys, Mag > Mag) oder Level-Rückstand
	var candidates: Array = judgement._pool.duplicate()
	candidates.sort_custom(func(a, b): return BattleBot.power(a) > BattleBot.power(b))
	for best: Monster in candidates:
		if State.mons.has(best) or not judgement._pool.has(best):
			continue
		if State.mons.size() < judgement.MAX_TEAM:
			judgement._place(best, State.mons.size())
			_chron("Judgement: %s [%s] kommt auf den freien Platz" % [_who(best), BattleBot.role_label(best)])
			continue
		var swap := BattleBot.replace_target(best)
		if swap.is_empty():
			_chron("Judgement: %s L%d [%s] (Stärke %.0f) bleibt draußen | Team: %s" % [_who(best), best._level, BattleBot.role_label(best),
				BattleBot.power(best), ", ".join(State.mons.map(func(m: Monster): return "%s L%d [%s] %.0f" % [_who(m), m._level, BattleBot.role_label(m), BattleBot.power(m)]))])
			continue
		var out: Monster = swap.mon
		_chron("Judgement: TAUSCH %s L%d [%s, %s] (Stärke %.0f) ersetzt %s L%d [%s] (Stärke %.0f) – %s" % [_who(best), best._level,
			BattleBot.role_label(best), _rarity_name(Monmap.rarity_of(best._name)), BattleBot.power(best), _who(out), out._level,
			BattleBot.role_label(out), BattleBot.power(out), swap.reason])
		_stats.swaps.append({"in": best._name, "out": out._name, "reason": swap.reason, "level_in": best._level, "level_out": out._level,
			"rarity_in": Monmap.rarity_of(best._name), "starter_out": out == State.starter, "biome": State.map_level + 1})
		judgement._place(best, State.mons.find(out))
	# wer nicht ins Team kommt, gibt seine beste Fähigkeit ab (wie judgement.gd _absorb, ohne Dialog)
	if not _off.has("absorb"):
		for owner: Monster in judgement._pool.duplicate():
			if owner == State.starter:
				continue
			var absorb := BattleBot.best_absorb(owner)
			if absorb.is_empty():
				continue
			var replaced: String = _skill_label(absorb.target, absorb.target._skills[absorb.index]) if absorb.index >= 0 else "freier Platz"
			_chron("Judgement: %s verleibt sich %s ein, lernt %s (statt %s)" % [_who(absorb.target), _who(owner), _skill_label(absorb.target, absorb.skill), replaced])
			BattleBot.teach(absorb.target, absorb.skill, absorb.index)
			judgement._remove(owner)
			_stats.absorbed.append("%s <- %s (%s)" % [absorb.target._name, absorb.skill.name, owner._name])
	for mon: Monster in State.mons:
		if not team_before.has(mon):
			_stats.joined.append(_mon_info(mon, "catch"))
	_log("  Team nach Judgement: %s" % [State.mons.map(_describe)])
	_chron_team("Team nach Judgement")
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
	# Boss-Übergang (BossTransition.fade_out_to): die Karte blendet aus, der Kampf kommt gleich, nichts mehr anklicken
	if BossTransition._pending:
		return false
	var overlays: Array = map.view_container.get_children().filter(func(child: Node):
		return child.is_inside_tree() and not child.is_queued_for_deletion() and child != map._inventory)
	if not overlays.is_empty():
		return _overlay_step(map, overlays.back())
	if not _off.has("items"):
		_equip_items()
	if _full_heal:
		for mon: Monster in State.mons:
			if mon.is_alive():
				mon._lost_hp = 0.0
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
	if _camp_before_boss and _camped_map != State.map_level:
		_camped_map = State.map_level
		_add_camps_before_bosses(nodes)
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
			_chron("B%d: Biom-Boss (KP schwächstes Monster %d%%)" % [State.map_level + 1, roundi(_lowest_hp_share() * 100)])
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
	if State.map_level != _chron_level:
		_chron_level = State.map_level
		_chron("══ Biom %d (%s), Essenz %d" % [State.map_level + 1, _element_name(State.biome_path[State.map_level]), State.ep])
	_chron("B%d R%d: %s (KP schwächstes Monster %d%%)" % [State.map_level + 1, int(node._pos.y) + 1, label, roundi(_lowest_hp_share() * 100)])
	if _verbose:
		_log("  Biom %d Reihe %d: %s" % [State.map_level + 1, int(node._pos.y) + 1, label])
	map.call_map_event(node)
	return true

## Spur mit den nützlichsten Feldern: Lager und Hubs zum Heilen, Shop und Trainer, Kerkermeister mit Tränen
const LANE_WEIGHTS := {
	Map.PATH_TYPE.CAMP: 2.0, Map.PATH_TYPE.HUB: 3.0, Map.PATH_TYPE.SHOP: 1.5, Map.PATH_TYPE.TRAINER: 1.5,
	Map.PATH_TYPE.TREASURE: 0.5, Map.PATH_TYPE.GEM: 1.0, Map.PATH_TYPE.EVENT: 0.5, Map.PATH_TYPE.COMBAT: 0.3,
}

## Spurwahl zu Beginn jedes Bioms (danach geht es nur in der Spur weiter): jede Spur wird Reihe für Reihe durchgerechnet.
## KP sinken pro Kampf um den geschätzten Verlust (gelernt aus den bisherigen Kämpfen des Runs, pro Gegner, Boss-Felder
## schwerer), Lager und Hubs heilen (Endloses Feuer voll, sonst so weit die geschätzte Essenz reicht). Nutzen: Kämpfe
## (Erfahrung, Essenz), Shop/Trainer, Schätze. Strafe: Kampf, der das schwächste Monster unter die Sicherheitsgrenze
## drückt, Boss-Feld oder Biom-Boss angeschlagen.
const LANE_SAFE_HP := 0.25
const LANE_RISK_WEIGHT := 12.0
const BOSS_FIELD_LOSS_FACTOR := 1.6
## Essenz pro besiegtem Gegner (grob) für die Heil-Schätzung
const LANE_EP_PER_ENEMY := 6.0
## Verlust an KP-Anteil des schwächsten Monsters pro Gegner, wird pro Run nachgelernt
var _loss_per_enemy := 0.12

func _best_lane_start(starts: Array, nodes: Array):
	var best = null
	var best_score := -INF
	var notes := []
	for start in starts:
		var lane: Array = nodes.filter(func(node): return node._pos.z == start._pos.z)
		lane.sort_custom(func(a, b): return a._pos.y < b._pos.y)
		var score := _lane_score(lane) + randf() * 0.1
		notes.append("Spur %d %.1f (%s)" % [int(start._pos.z), score, " ".join(lane.map(func(n): return _field_short(n)))])
		if score > best_score:
			best = start
			best_score = score
	_stats.lane = int(best._pos.z)
	_chron("Spurwahl (KP schwächstes %d%%, Verlust/Gegner %.2f): %s → Spur %d" % [roundi(_lowest_hp_share() * 100), _loss_per_enemy,
		" | ".join(notes), int(best._pos.z)])
	return best

## Test --camp-before-boss: jede Reihe direkt vor einer festen Boss-Reihe wird zu Lagern (außer Boss-Feldern)
func _add_camps_before_bosses(nodes: Array) -> void:
	var rows: Array = Map.map_settings[State.map_level].get("bosses", [])
	var changed := 0
	for node in nodes:
		if rows.has(int(node._pos.y) + 1) and node._type != Map.PATH_TYPE.BOSS:
			node._type = Map.PATH_TYPE.CAMP
			node._enemies.clear()
			changed += 1
	_chron("Test: %d Felder vor den festen Boss-Reihen %s zu Lagern gemacht" % [changed, rows.map(func(r): return r + 1)])

## Test --level-follow-team: Gegner auf Teamstufe + 0..1, dazu der Boss- bzw. Kopfgeld-Bonus wie im Spiel
func _set_enemy_levels_from_team(kind: String, blend: float) -> void:
	var alive: Array = State.mons.filter(func(m: Monster): return m.is_alive())
	if alive.is_empty():
		return
	var team_level := roundi(_avg_level(alive))
	var bonus := 0
	if kind == "b":
		bonus = Map.boss_encounter().level_bonus
	elif kind == "f":
		bonus = Map.boss_encounter(true).level_bonus
	for emon: Monster in State.enemy_mons:
		if emon._easy_start:
			continue
		var level := team_level + randi_range(0, 1) + bonus
		if emon._bounty != "":
			level += Skills.get_bounty(emon._bounty).level_bonus
		emon._level = maxi(State.INITIAL_LEVEL, roundi(lerpf(emon._level, level, blend)))

func _field_short(node) -> String:
	var label: String = node._name_map.get(node._type, "?")
	if node._type == Map.PATH_TYPE.COMBAT or node._type == Map.PATH_TYPE.BOSS:
		label += str(node._enemies.size())
	return label

## Geschätzter Verlust an KP-Anteil durch die Gegner eines Felds
func _expected_loss(node) -> float:
	var weight := 0.0
	for emon: Monster in node._enemies:
		weight += 1.0 + 0.15 * Monmap.rarity_of(emon._name)
	if weight == 0.0:
		weight = 1.0
	var loss := _loss_per_enemy * weight
	return loss * (BOSS_FIELD_LOSS_FACTOR if node._type == Map.PATH_TYPE.BOSS else 1.0)

func _lane_score(lane: Array) -> float:
	var hp := _lowest_hp_share()
	var ep: float = State.ep
	var team_hp := 0.0
	for mon: Monster in State.mons:
		team_hp += mon.hp()
	var endless := Relics.works("endless_fire")
	var score := 0.0
	for node in lane:
		match node._type:
			Map.PATH_TYPE.COMBAT, Map.PATH_TYPE.BOSS:
				var loss := _expected_loss(node)
				var after := hp - loss
				var safe: float = LANE_SAFE_HP * (1.5 if node._type == Map.PATH_TYPE.BOSS else 1.0)
				if after < safe:
					score -= (safe - after) * LANE_RISK_WEIGHT * (1.5 if node._type == Map.PATH_TYPE.BOSS else 1.0)
				score += 0.6 + 0.3 * node._enemies.size()
				hp = maxf(after, 0.0)
				ep += LANE_EP_PER_ENEMY * node._enemies.size()
			Map.PATH_TYPE.CAMP, Map.PATH_TYPE.HUB:
				var heal: float = 1.0 if endless else ep * 5.0 / maxf(team_hp, 1.0) * State.mons.size()
				var healed := minf(1.0, hp + heal)
				ep = maxf(ep - (healed - hp) * team_hp / 5.0 / maxf(State.mons.size(), 1), 0.0) if not endless else ep
				score += 0.3 + (healed - hp) * 2.0 + (1.0 if node._type == Map.PATH_TYPE.HUB else 0.0)
				hp = healed
			Map.PATH_TYPE.SHOP, Map.PATH_TYPE.TRAINER:
				score += minf(ep / 40.0, 1.5)
			Map.PATH_TYPE.TREASURE:
				score += 1.0 if State.keys > 0 else 0.2
			Map.PATH_TYPE.GEM:
				score += 1.0
			Map.PATH_TYPE.JAILER:
				score += 2.0 if State.boss_shards > 0 and not _off.has("jailer") else 0.0
			_:
				score += 0.4
	# Biom-Boss am Ende (davor heilt meist ein Hub der Spur, sonst zählt der Stand)
	if hp < 0.8:
		score -= (0.8 - hp) * LANE_RISK_WEIGHT
	return score

## Gelernter Verlust pro Gegner: nach jedem gewonnenen Kampf nachführen
func _learn_loss(hp_before: float, enemies: Array, boss_field: bool) -> void:
	var weight := 0.0
	for emon: Monster in enemies:
		weight += 1.0 + 0.15 * Monmap.rarity_of(emon._name)
	if weight <= 0.0:
		return
	var loss := maxf(hp_before - _lowest_hp_share(), 0.0) / weight / (BOSS_FIELD_LOSS_FACTOR if boss_field else 1.0)
	_loss_per_enemy = 0.7 * _loss_per_enemy + 0.3 * loss

## Kommt in den nächsten zwei Reihen ein Boss-Feld (ganze Reihe, nicht zu umgehen), wird früher geheilt
const CAMP_WANTED_HP_BEFORE_BOSS := 0.8

func _boss_row_ahead() -> bool:
	var row: int = int(State.current_map_position.y) if State.current_map_position != State.NO_MAP_POSITION else -1
	for column in State.current_map:
		for node in column:
			if node != null and node._type == Map.PATH_TYPE.BOSS and node._pos.y > row + 1 and node._pos.y <= row + 3:
				return true
	return false

## Feld der nächsten Reihe nach Lage: mit wenig KP (schwächstes Monster) Lager und Hubs, keine Kämpfe;
## mit vollen KP Kämpfe (Erfahrung, Essenz). Shop und Trainer nach vorhandener Essenz.
func _choose_field(options: Array):
	if options.size() == 1:
		return options[0]
	var low := _lowest_hp_share()
	var wanted_hp: float = CAMP_WANTED_HP_BEFORE_BOSS if _boss_row_ahead() else CAMP_WANTED_HP
	var best = null
	var best_score := -INF
	for node in options:
		var score := randf() * 0.5
		match node._type:
			Map.PATH_TYPE.CAMP, Map.PATH_TYPE.HUB:
				score += 4.0 if low < wanted_hp else 0.5
			Map.PATH_TYPE.COMBAT:
				score += 2.0 if low >= 0.7 else -2.0
			Map.PATH_TYPE.SHOP, Map.PATH_TYPE.TRAINER:
				score += minf(State.ep / 35.0, 3.0)
			Map.PATH_TYPE.TREASURE:
				score += 1.5
			Map.PATH_TYPE.GEM:
				score += 1.0
			Map.PATH_TYPE.JAILER:
				score += 3.0 if State.boss_shards > 0 and not _off.has("jailer") else 0.0
			_:
				score += 0.5
		if score > best_score:
			best = node
			best_score = score
	return best

## KP-Anteil des am stärksten verletzten Monsters im Team
func _lowest_hp_share() -> float:
	var low := 1.0
	for mon: Monster in State.mons:
		low = minf(low, maxf(mon.hp() - mon._lost_hp, 0.0) / maxf(mon.hp(), 1.0))
	return low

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
		"relic_reward":
			_take_best_relic(overlay)
		"skill_reward", "gems", "potion_reward":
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

## Hub wie ein Spieler: zuerst voll heilen, dann Trainer (Fähigkeiten mit 2+ Elementen), dann Shop (Element-Trank,
## mit dem Rest Trophäen)
func _hub(map: Node, hub: Node) -> void:
	var stage: int = hub.get_meta("bot_stage", 0)
	hub.set_meta("bot_stage", stage + 1)
	var station: PackedScene = null
	match stage:
		0: station = HEAL_CAMP_SCENE if _lowest_hp_share() < HEAL_TARGET else null
		1: station = TRAINER_SCENE
		2: station = SHOP_SCENE
		3: station = HEAL_CAMP_SCENE if _lowest_hp_share() < HEAL_TARGET else null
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
	if not _shop_items:
		return
	for card in cards.filter(func(card): return card.drag.has("offer")):
		var item: Dictionary = shop._item_assortment[card.drag.offer].item
		if not _can_pay(shop, card) or _items_held(item.id) >= MAX_SAME_ITEMS:
			continue
		card.drag.on_drop.call()
		_pay(shop, card, "Item %s" % item.id)

## So oft liegt das Item schon in der Tasche oder an einem Monster
func _items_held(id: String) -> int:
	var count := State.bag.filter(func(item): return item != null and item.id == id).size()
	for mon: Monster in State.mons:
		count += mon._items.filter(func(item): return item != null and item.id == id).size()
	return count

func _can_pay(shop: Node, card) -> bool:
	return State.ep >= shop.price_of(card)

func _pay(shop: Node, card, label: String) -> void:
	_chron("Shop: %s für %d Essenz" % [label, shop.price_of(card)])
	shop.pay(card)
	_stats.bought.append(label)

## Bester Trank: früh ein zweites Element (Kombi-Fähigkeiten beim Trainer, Leihgaben), dazu das Element, das die
## meisten schlummernden Fähigkeiten weckt, beim Trainer die meisten Fähigkeiten freischaltet, gegen das nächste
## Biom stark ist oder dem Team noch fehlt
func _potion_pick() -> Dictionary:
	var best := {}
	var team_mask := 0
	for mon: Monster in State.mons:
		team_mask |= mon._type
	var pool: Array = Skills.trainer_skills(1)
	var next_biome: int = 0 if State.biome_path.is_empty() else State.biome_path[mini(State.map_level + 1, State.biome_path.size() - 1)]
	var combo_now := BattleBot.team_combo(State.mons)
	for mon: Monster in State.mons:
		for element in Treasure.ELEMENTS:
			if not mon.can_gain_element(element):
				continue
			var score := randf() * 0.1
			# Dreier-Kombos: das Element macht einen Zweier-Skill wach oder gibt dem Partner das fehlende dritte Element
			if BattleBot.triple_planning:
				var old_type := mon._type
				mon._type = ColorMap.add_element(mon._type, element)
				score += 8.0 * maxf(BattleBot.team_combo(State.mons) - combo_now, 0.0)
				mon._type = old_type
			if Map.count_elements(mon._type) == 1:
				score += 4.0
			for skill in mon._skills:
				if Skills.missing_elements(mon, skill).has(element):
					score += 3.0
			# Trainer-Fähigkeiten, denen nur dieses Element fehlt (vor allem Kombi-Elemente)
			var unlocked := pool.filter(func(skill): return Skills.missing_elements(mon, skill) == [element]).size()
			score += minf(unlocked * 0.1, 3.0)
			if next_biome != 0:
				score += 1.5 * maxf(Skills.element_score(element, next_biome), 0.0)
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

## Trainer: nur starke Fähigkeiten (2+ Elemente) wie ein Spieler, so lange die stärkste Verbesserung, wie die Essenz reicht
const TRAINER_MIN_ELEMENTS := 2
const FUSION_SKILL_BONUS := 1.3

## Ergibt skill mit einem Element eines Partners einen Kombi-Effekt? Name des Effekts oder ""
func _fusion_partner(mon: Monster, skill: Dictionary) -> String:
	if not Skills.is_damage_skill(skill):
		return ""
	for partner: Monster in State.mons:
		if partner == mon:
			continue
		for element in ElementGlyph.elements_of(partner._type):
			if skill.get("nature", 0) & element:
				continue
			var mask := ElementLoan.loan_nature(mon, Skills.learnable_copy(skill), element)
			if mask != 0:
				return BattleBot.tr_combo(mask)
	return ""
func _trainer(trainer: Node) -> void:
	while true:
		var best := {}
		for card in trainer._cards:
			if card.is_queued_for_deletion() or State.ep < trainer.price_of(card):
				continue
			var multi: bool = Map.count_elements(card.drag.skill.get("nature", 0)) >= TRAINER_MIN_ELEMENTS
			for mon: Monster in State.mons:
				# kleine Fähigkeit, die mit einem Element des Partners verschmilzt (Vulkan, Magma ...), zählt wie eine starke
				var fusion := _fusion_partner(mon, card.drag.skill)
				if not multi and fusion == "":
					continue
				var gain := BattleBot.learn_gain(mon, card.drag.skill)
				if gain.is_empty():
					continue
				var value: float = gain.gain * (FUSION_SKILL_BONUS if fusion != "" else 1.0)
				if best.is_empty() or value > best.gain:
					best = {"card": card, "mon": mon, "index": gain.index, "gain": value, "fusion": fusion}
		if best.is_empty():
			return
		_chron("Trainer: %s lernt %s (statt %s) für %d Essenz%s" % [_who(best.mon), _skill_label(best.mon, best.card.drag.skill),
			_skill_label(best.mon, best.mon._skills[best.index]) if best.index >= 0 else "freier Platz", trainer.price_of(best.card),
			", verschmilzt mit Partner zu %s" % best.fusion if best.fusion != "" else ""])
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
		_chron("Kerkermeister: Kette von %s gesprengt" % Helper.mon_display_name(target.mon_name))
		_stats.jailer.append({"name": target.mon_name, "rarity": Monmap.rarity_of(target.mon_name),
			"moves": Monster.BASE_MOVES + jailer.upgrade_level(target.mon_name), "in_team": team_names.has(target.mon_name)})

## Relikt-Wert für den Bot (höher = besser). Brutaler Schlag nur, wenn die magischen Angriffe des Teams gegen die
## nächsten Biome überwiegend stark sind (sonst machen schwache Treffer 0 Schaden)
const RELIC_SCORES := {
	"endless_fire": 10.0, "golden_idol": 8.0, "trophy_bonus": 7.0, "double_level": 7.0, "extra_move": 5.0,
	"lucky_charm": 5.0, "key_ring": 4.0, "treasure_hunter": 4.0, "finder": 4.0, "key_finder": 3.0,
	"slow_start": 2.0, "super_catcher": 2.0, "torch": 6.0,
}

func _relic_score(id: String) -> float:
	if id == "brutal_strike":
		return 8.0 if _team_element_edge() > 0.1 else 0.0
	return RELIC_SCORES.get(id, 1.0)

## Mittlerer Vorteil der magischen Angriffe des Teams gegen die nächsten Biome: > 0 überwiegend stark, < 0 schwach
func _team_element_edge() -> float:
	var total := 0.0
	var count := 0
	for mon: Monster in State.mons:
		for skill in mon._skills:
			if not Skills.is_damage_skill(skill) or Skills.is_physical(skill):
				continue
			for depth in [State.map_level, State.map_level + 1]:
				var biome: int = State.biome_path[mini(depth, State.biome_path.size() - 1)]
				total += signf(Skills.element_score(skill.nature, biome))
				count += 1
	return total / count if count > 0 else -1.0

## Relikt-Kiste: das Relikt mit dem höchsten Wert
func _take_best_relic(dialog: Node) -> void:
	var best = null
	var best_score := -1.0
	for card in dialog._takeable_cards():
		var id := _relic_id(card)
		var score := _relic_score(id) + randf() * 0.01
		if score > best_score:
			best = card
			best_score = score
	if best == null:
		dialog.close()
		return
	_stats.relic_picks.append(_relic_id(best))
	_chron("Relikt gewählt: %s" % tr(Relics.RELICS[_relic_id(best)].name) if _relic_id(best) != "" else "Relikt gewählt: ?")
	best.drag.on_drop.call()
	dialog._taken(best)

## Relikt-Id einer Karte über den übersetzten Namen (die Karte selbst kennt nur Titel und Callback)
func _relic_id(card) -> String:
	for id in Relics.RELICS:
		if tr(Relics.RELICS[id].name) == card.drag.title:
			return id
	return ""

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
	var ep_before := State.ep
	var hp_before := _lowest_hp_share()
	var missing := 0.0
	for mon: Monster in camp._lost_hp_after:
		missing = maxf(missing, camp._lost_hp_after[mon] - mon.hp() * (1.0 - HEAL_TARGET))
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
	_chron("Lager: heilt für %d Essenz (Endloses Feuer: %s), schwächstes Monster %d%% → bis %d%%" % [ep_before - State.ep,
		"ja" if endless else "nein", roundi(hp_before * 100), roundi(HEAL_TARGET * 100)])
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
	if _battle_open:
		_chron_battle_end("gewonnen" if State.run_won else "VERLOREN")
	_chron("Ende: %s, Biom %d" % ["Sieg" if State.run_won else status, State.map_level + 1])
	if not _trace.is_empty():
		_flush_trace("gewonnen" if State.run_won else "VERLOREN (%s)" % status)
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
		"relic_picks": _stats.relic_picks,
		"loans": _bot.loan_counts,
		"skills_played": _bot.skill_counts,
		"loadouts": State.mons.map(_loadout_info),
		"items_used": _bot.item_counts,
		"team_moves": State.mons.map(func(mon: Monster): return BattleBot.own_moves(mon)),
		"joined": _stats.joined,
		"caught": _stats.caught,
		"skipped": _stats.skipped,
		"last_will": _stats.last_will,
		"chronicle": _stats.chronicle,
		"level_gaps": _stats.level_gaps,
		"swaps": _stats.swaps,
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

func _load_results(path: String) -> void:
	var text := FileAccess.get_file_as_string(path)
	for line in text.split("\n"):
		var at := line.find("RUN|{")
		if at == -1:
			continue
		var parsed = JSON.parse_string(line.substr(at + 4))
		if parsed is Dictionary:
			_results.append(parsed)
	# JSON liefert Zahlen als float, der Bericht vergleicht mit int
	for i in _results.size():
		var r: Dictionary = _results[i]
		# Runs aus mehreren Prozessen: fortlaufend nummerieren
		r.run = i + 1
		r.biome_reached = int(r.biome_reached)
		for list in [r.caught, r.joined, r.jailer]:
			for m in list:
				m.moves = int(m.moves)
				m.rarity = int(m.rarity)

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
			if _meta:
				_report("  Art %s (%s): %dx verbessert, zuletzt %d Aktionen, erstes Mal in Run %d, danach in %d Runs im Team" % [
					mon_name, _rarity_name(e.rarity), e.count, e.moves, e.first_run, later])
			else:
				_report("  Art %s (%s): %dx verbessert (ohne --meta gilt das nur im jeweiligen Run)" % [
					mon_name, _rarity_name(e.rarity), e.count])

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
	_report_skills()
	var revives := 0
	var inherits := {}
	for r in _results:
		for entry: String in r.get("last_will", []):
			if entry.begins_with("belebt"):
				revives += 1
			else:
				var kind: String = entry.split(" vererbt ")[1].split(" ")[0]
				inherits[kind] = inherits.get(kind, 0) + 1
	_report("Letzter Wille: %d Wiederbelebungen, Erbe %s (Tode gesamt %d)" % [revives, JSON.stringify(inherits),
		_results.reduce(func(a, r): return a + r.deaths.size(), 0)])
	_report("Element-Leihgaben: %s (in %d Runs)" % [JSON.stringify(loans), _results.filter(func(r): return not r.loans.is_empty()).size()])
	_report("Items eingesetzt: " + JSON.stringify(items))
	var relics := {}
	for r in _results:
		for id in r.get("relic_picks", []):
			relics[id] = relics.get(id, 0) + 1
	_report("Relikte gewählt: " + JSON.stringify(relics))
	_report("Shop-Käufe: %s | Trainer: %d | Fähigkeiten übernommen: %d" % [JSON.stringify(bought),
		_results.reduce(func(a, r): return a + r.learned.size(), 0), _results.reduce(func(a, r): return a + r.absorbed.size(), 0)])
	_report_levels()
	_report("Ø Kämpfe pro Run: %.1f | Ø Essenz am Ende: %.1f" % [
		_results.reduce(func(a, r): return a + r.battles, 0) / maxf(n, 1), _results.reduce(func(a, r): return a + r.ep, 0) / maxf(n, 1)])
	_write_chronicles()
	_report("=================================================")

## Level-Rückstand (Ø Gegner minus Ø Team) und Abstand im Team pro Biom, Tausche im Judgement
func _report_levels() -> void:
	var per_biome := {}
	for r in _results:
		for g in r.get("level_gaps", []):
			var b := int(g.biome)
			var e: Dictionary = per_biome.get(b, {"n": 0, "gap": 0.0, "spread": 0.0, "spread10": 0})
			e.n += 1
			e.gap += float(g.gap)
			e.spread += float(g.spread)
			e.spread10 += 1 if int(g.spread) >= 10 else 0
			per_biome[b] = e
	var keys := per_biome.keys()
	keys.sort()
	_report("Level bei Kampfbeginn (Ø Gegner − Ø Team | Ø Abstand im Team | Kämpfe mit 10+ Abstand im Team):")
	for b in keys:
		var e: Dictionary = per_biome[b]
		_report("  Biom %d: %+.1f | %.1f | %s" % [b, e.gap / e.n, e.spread / e.n, _pct(e.spread10, e.n)])
	var swaps: Array = []
	for r in _results:
		swaps.append_array(r.get("swaps", []))
	var reasons := {}
	for sw in swaps:
		var key: String = String(sw.reason).split(" ")[0] + " " + String(sw.reason).split(" ")[1] if String(sw.reason).split(" ").size() > 1 else sw.reason
		reasons[key] = reasons.get(key, 0) + 1
	_report("Tausche im Judgement: %d (Ø %.1f pro Run), Starter raus: %d, auf Episch+: %d | Gründe %s" % [swaps.size(),
		float(swaps.size()) / maxf(_results.size(), 1), swaps.filter(func(sw): return sw.starter_out).size(),
		swaps.filter(func(sw): return int(sw.rarity_in) >= Enums.MON_RARITY.EPIC).size(), JSON.stringify(reasons)])

## Chronik jedes Runs als lesbare Textdatei (Bericht-Modus mit --chronicle-dir)
func _write_chronicles() -> void:
	if _chronicle_dir == "":
		return
	DirAccess.make_dir_recursive_absolute(_chronicle_dir)
	for r in _results:
		var result: String = "SIEG" if r.won else "biom%d" % r.biome_reached
		var path := "%s/run_%03d_%s_%s.txt" % [_chronicle_dir, r.run, result, Helper.mon_display_name(r.starter)]
		var file := FileAccess.open(path, FileAccess.WRITE)
		if file == null:
			continue
		for line in r.get("chronicle", []):
			file.store_line(line)
		file.close()
	_report("Chroniken: %s (%d Dateien)" % [_chronicle_dir, _results.size()])

func _log(text: String) -> void:
	print("SIM_LOG| ", text)

# ─────────────────────────
# Mitschrift einzelner Kämpfe (--trace)

func _start_trace(battle: Node, kind: String) -> void:
	_trace_kind = kind
	_pending_hit = {}
	_trace = ["═══ Run %d, Kampf %s (Biom %s, Zeile %d), Essenz %d, Relikte %s" % [_run + 1, kind,
		_element_name(State.biome_path[State.map_level]), int(State.current_map_position.y) + 1, State.ep, State.relics]]
	if not BossRelics.active.is_empty():
		_trace.append("Boss-Relikte: %s" % ", ".join(BossRelics.active.map(func(id): return tr(BossRelics.RELICS[id].name))))
	for mon: Monster in State.mons:
		_trace.append("Team   " + _trace_mon(mon))
	for mon: Monster in State.enemy_mons:
		_trace.append("Gegner " + _trace_mon(mon))
	if not State.relics.is_empty():
		_trace.append("Relikte: " + ", ".join(State.relics.map(func(id): return tr(Relics.RELICS[id].name) if Relics.RELICS.has(id) else str(id))))
	_trace_round = -1
	_bot.log_sink = _trace

func _flush_trace(result: String) -> void:
	_flush_pending_hit()
	_trace.append("═══ Ergebnis: %s" % result)
	if _trace_kinds.has(_trace_kind) and (_trace_all or not result.begins_with("gewonnen")):
		for line: String in _trace:
			print("TRACE|", line)
	_trace = []
	_bot.log_sink = null

func _element_name(mask: int) -> String:
	return tr(ColorMap.get_combo(mask).label)

func _trace_mon(mon: Monster) -> String:
	var skills: Array = mon._skills.map(func(skill): return "%s%s" % [tr(skill.get("name", "?")),
		" (CD%d)" % skill.cooldown if skill.get("cooldown", 0) > 0 else ""])
	var moves: int = BattleBot.own_moves(mon) if State.mons.has(mon) else mon._initial_moves
	var items: Array = mon._items.filter(func(item): return item != null).map(func(item): return Items.title(item))
	return "%s L%d %s [%s] x%d Akt. Typ %s | KP %d/%d Ang %d SpA %d Def %d Ini %d | %s%s" % [_who(mon), mon._level,
		_rarity_name(Monmap.rarity_of(mon._name)), BattleBot.role_label(mon), moves, Helper.type_name_by_mon(mon),
		maxf(mon.hp() - mon._lost_hp, 0), mon.hp(), mon.attack(), mon.s_attack(), mon.defense(), mon.speed(), ", ".join(skills),
		" | Items: " + ", ".join(items) if not items.is_empty() else ""]

func _who(mon: Monster) -> String:
	return "%s(%s)" % [Helper.mon_display_name(mon._name), mon._name]

func _trace_hp(mon: Monster) -> String:
	var shield := " +%d Schild" % mon.shield() if mon.shield() > 0 else ""
	return "%s%s %d/%d%s" % ["" if State.mons.has(mon) else "G:", _who(mon), maxf(mon.hp() - mon._lost_hp, 0), mon.hp(), shield]

func _trace_enemy_turn() -> void:
	if _trace.is_empty():
		return
	var battle := get_tree().current_scene
	var mon: Monster = battle.active_mon if battle != null and "active_mon" in battle else null
	if mon == null:
		return
	var plan: Array = mon._intent.map(func(action): return "%s -> %s" % [tr(action.skill.get("name", "?")),
		_who(action.target) if action.target != null else "-"])
	_flush_pending_hit()
	_trace.append("  ◆ Gegner %s am Zug (%d Akt.), plant: %s" % [_who(mon), mon._computed_moves, ", ".join(plan)])

func _trace_hit(mon: Monster, damage, multiplier, blocked) -> void:
	if _trace.is_empty():
		return
	_flush_pending_hit()
	_pending_hit = {"mon": mon, "damage": damage, "multiplier": multiplier, "blocked": blocked,
		"left": maxf(mon.hp() - mon._lost_hp - damage, 0)}

## Ein Treffer ohne Fähigkeit danach (Brand, Gift, Spiegelscherbe ...): als Effekt-Schaden
func _flush_pending_hit() -> void:
	if _pending_hit.is_empty():
		return
	var hit := _pending_hit
	_pending_hit = {}
	_trace.append("    %s nimmt %d Effekt-Schaden, noch %d" % [_side(hit.mon), hit.damage, hit.left])

## Wer gerade am Zug ist (Wirker der Fähigkeit)
func _active_mon() -> Monster:
	var battle := get_tree().current_scene
	return battle.active_mon if battle != null and "active_mon" in battle else null

func _trace_skill(target: Monster, skill: Dictionary, _blocked) -> void:
	if _trace.is_empty():
		return
	var from := _active_mon()
	var who := _side(from) if from != null else "?"
	var skill_name := tr(skill.get("name", "?"))
	if not _pending_hit.is_empty() and _pending_hit.mon == target:
		var hit := _pending_hit
		_pending_hit = {}
		var element := " x%s" % str(hit.multiplier) if float(hit.multiplier) != 1.0 else ""
		var block := ", %d vom Schild" % hit.blocked if float(hit.blocked) > 0.0 else ""
		_trace.append("    %s: %s → %s: %d Schaden%s%s, noch %d/%d" % [who, skill_name, _side(target), hit.damage, element, block,
			hit.left, target.hp()])
		return
	_flush_pending_hit()
	var what := ""
	if skill.get("effect", "") == "shield":
		what = ", Schild jetzt %d" % target.shield()
	elif Skills.is_damage_skill(skill):
		what = ", ausgewichen"
	_trace.append("    %s: %s → %s%s" % [who, skill_name, _side(target), what])

func _side(mon: Monster) -> String:
	return ("G:" if not State.mons.has(mon) else "") + Helper.mon_display_name(mon._name)

func _trace_faint(mon: Monster) -> void:
	if _trace.is_empty():
		return
	_flush_pending_hit()
	var killer: Monster = mon._last_hit_by
	var death := ""
	if State.mons.has(mon) and not State.run_deaths.is_empty() and State.run_deaths.back().victim == mon._name:
		var d: Dictionary = State.run_deaths.back()
		death = " durch %s L%d mit %s (%d Schaden, x%s)" % [d.killer_display, d.killer_level, tr(d.skill), d.damage, str(d.multiplier)]
	elif killer != null:
		death = " durch %s" % _side(killer)
	_trace.append("    ✝ %s L%d fällt%s" % [_side(mon), mon._level, death])

func _avg_level(mons: Array) -> float:
	return mons.reduce(func(a, m: Monster): return a + m._level, 0) / maxf(mons.size(), 1)

## Abstand höchstes zu niedrigstem Level im eigenen Team
func _level_spread() -> int:
	var levels: Array = State.mons.map(func(m: Monster): return m._level)
	return levels.max() - levels.min() if not levels.is_empty() else 0

# ─────────────────────────
# Fähigkeiten: was gespielt wird und wie die Sets am Run-Ende aussehen

## Set eines Monsters am Run-Ende: Elemente, Rolle (Tank?) und ob es Grundangriff bzw. Schild ohne Abklingzeit hat
func _loadout_info(mon: Monster) -> Dictionary:
	var physical_mon: bool = mon.attack() >= mon.s_attack()
	var basic := false
	var shield0 := false
	for skill in mon._skills:
		if skill.get("cooldown", 0) > 0 or not Skills.can_use(mon, skill):
			continue
		if Skills.is_damage_skill(skill) and Skills.is_physical(skill) == physical_mon:
			basic = true
		elif skill.get("effect", "") == "shield":
			shield0 = true
	return {"mon": mon._name, "elements": Map.count_elements(mon._type), "tank": mon == BattleBot.tank(),
		"basic0": basic, "shield0": shield0}

func _report_skills() -> void:
	var played := {}
	var total := 0
	for r in _results:
		for name in r.get("skills_played", {}):
			played[name] = played.get(name, 0) + int(r.skills_played[name])
			total += int(r.skills_played[name])
	var names: Array = played.keys()
	names.sort_custom(func(a, b): return played[a] > played[b])
	var top: Array = names.slice(0, 12).map(func(name): return "%s %d%%" % [tr(name), roundi(100.0 * played[name] / maxf(total, 1))])
	_report("Meistgespielte Fähigkeiten: " + ", ".join(top))
	var mons := 0
	var basic := 0
	var two_elements := 0
	var tanks := 0
	var tank_shield := 0
	for r in _results:
		for info in r.get("loadouts", []):
			mons += 1
			basic += 1 if info.basic0 else 0
			two_elements += 1 if int(info.elements) >= 2 else 0
			if info.tank and r.loadouts.size() > 1:
				tanks += 1
				tank_shield += 1 if info.shield0 else 0
	_report("Sets am Run-Ende: %d%% mit Grundangriff ohne CD (passend zum Angriffswert), %d%% mit 2+ Elementen, Tank mit Schild ohne CD in %d%% der 2er-Teams" % [
		roundi(100.0 * basic / maxf(mons, 1)), roundi(100.0 * two_elements / maxf(mons, 1)), roundi(100.0 * tank_shield / maxf(tanks, 1))])

# ─────────────────────────
# Letzter Wille (judgement.gd _farewell): einen Fang auf den Körper werfen belebt wieder (einmal pro Monster,
# 30 % KP, der Fang ist weg), sonst erbt ein Teammitglied oder ein neuer Fang eine Sache des Gefallenen

## Wiederbeleben, wenn das Team danach stärker ist (die zwei stärksten aus Team, Fängen und Gefallenem),
## geopfert wird der Fang, der am wenigsten fehlt. Der Gefallene zählt wegen der 30 % KP etwas weniger.
const REVIVE_POWER_FACTOR := 0.85
const LAST_WILL := preload("res://script/scenes/judgment/last_will_screen.gd")

func _last_will(judgement: Node, fallen: Monster) -> void:
	var pool: Array = judgement._pool.duplicate()
	var alive: Array = State.mons.filter(func(mon: Monster): return mon != fallen and mon.is_alive())
	if not fallen._revived and not pool.is_empty():
		var without := _top_two_power(alive + pool, null, 1.0)
		var best_sacrifice: Monster = null
		var best_score := without
		for sacrifice: Monster in pool:
			var rest: Array = alive + pool.filter(func(mon): return mon != sacrifice)
			var score := _top_two_power(rest + [fallen], fallen, REVIVE_POWER_FACTOR)
			if score > best_score:
				best_score = score
				best_sacrifice = sacrifice
		if best_sacrifice != null:
			judgement._remove(best_sacrifice)
			if not State.mons.has(fallen):
				State.mons.append(fallen)
			fallen.revive(judgement.REVIVE_HP_SHARE)
			_stats.last_will.append("belebt %s (opfert %s)" % [fallen._name, best_sacrifice._name])
			_chron("Letzter Wille: %s wird wiederbelebt (30%% KP), %s geopfert" % [_who(fallen), _who(best_sacrifice)])
			return
	# Erbe: das Erbstück mit dem größten Nutzen, Teammitglieder vor neuen Fängen
	var best := {}
	for heir: Monster in alive + pool:
		var weight := 1.0 if alive.has(heir) else 0.5
		for gift in LAST_WILL.gifts_of(fallen):
			if LAST_WILL.gift_reason(gift, heir) != "":
				continue
			var value := 0.0
			var replace := -1
			match gift.kind:
				"skill":
					var gain := BattleBot.learn_gain(heir, gift.skill, 1.0)
					if gain.is_empty():
						continue
					value = gain.gain
					replace = gain.index
				"element":
					value = 15.0 if Map.count_elements(heir._type) == 1 else 6.0
					for skill in heir._skills:
						if Skills.missing_elements(heir, skill) == [gift.element]:
							value += 10.0
				"gems":
					value = 4.0 * gift.count
			value *= weight
			if best.is_empty() or value > best.value:
				best = {"gift": gift, "target": heir, "replace": replace, "value": value}
	if best.is_empty():
		_chron("Letzter Wille: %s fällt, nichts zu vererben" % _who(fallen))
		return
	var gift_text: String = LAST_WILL.gift_name(best.gift)
	_chron("Letzter Wille: %s vererbt %s (%s) an %s" % [_who(fallen), gift_text, best.gift.kind, _who(best.target)])
	judgement._inherit(best)
	_stats.last_will.append("%s vererbt %s an %s" % [fallen._name, best.gift.kind, best.target._name])

## Summe der Stärke der zwei stärksten Monster (special zählt mit factor)
func _top_two_power(mons: Array, special: Monster, factor: float) -> float:
	var powers: Array = mons.map(func(mon: Monster): return BattleBot.power(mon) * (factor if mon == special else 1.0))
	powers.sort()
	powers.reverse()
	return powers.slice(0, 2).reduce(func(a, b): return a + b, 0.0)

# ─────────────────────────
# Chronik: lesbarer Ablauf jedes Runs (RUN-Feld "chronicle")

func _chron(text: String) -> void:
	if _stats.has("chronicle"):
		_stats.chronicle.append(text)

## "Dampfhorn L8 (Uncommon, Wasser+Feuer, 3 Aktionen)"
func _mon_label(mon: Monster) -> String:
	var rarity: String = Enums.MON_RARITY.keys()[Monmap.rarity_of(mon._name)].capitalize()
	var moves: int = BattleBot.own_moves(mon) if State.mons.has(mon) or mon == State.starter else mon._initial_moves
	return "%s L%d (%s, %s, %d Aktionen)" % [_who(mon), mon._level, rarity, _element_name(mon._type), moves]

## "Hydrolanze [Wasser, Angriff mag., CD2]"
func _skill_label(mon: Monster, skill: Dictionary) -> String:
	var kind := "Sonstiges"
	if Skills.is_passive(skill):
		kind = "Passiv"
	elif Skills.is_damage_skill(skill):
		kind = ("Fläche " if Skills.targets_team(skill) else "Angriff ") + ("phys." if Skills.is_physical(skill) else "mag.")
	elif skill.get("effect", "") == "shield":
		kind = "Schild" + (" Team" if Skills.targets_team(skill) else "")
	elif Skills.is_buff_skill(skill) or skill.get("effect", "") == "boon":
		kind = "Buff"
	var parts := [_element_name(skill.get("nature", 0)) if skill.get("nature", 0) != 0 else "neutral", kind]
	if skill.get("cooldown", 0) > 0:
		parts.append("CD%d" % skill.cooldown)
	if not Skills.can_use(mon, skill):
		parts.append("schlummert")
	return "%s [%s]" % [tr(skill.get("name", "?")), ", ".join(parts)]

func _chron_team(title: String) -> void:
	var tank := BattleBot.tank()
	for mon: Monster in State.mons:
		_chron("%s: %s%s, KP %d/%d, Ang %d, SpA %d, Def %d | %s" % [title, _mon_label(mon), " TANK" if mon == tank and State.mons.size() > 1 else "",
			maxf(mon.hp() - mon._lost_hp, 0), mon.hp(), mon.attack(), mon.s_attack(), mon.defense(),
			", ".join(mon._skills.map(func(skill): return _skill_label(mon, skill)))])

func _chron_battle_start(kind: String) -> void:
	_battle_open = true
	_bot.battle_usage = {}
	_bot.battle_catches = []
	var label: String = {"b": "Biom-Boss", "f": "Boss-Feld", "": "Kampf"}[kind]
	_chron("⚔ %s: %s gegen %s%s" % [label, ", ".join(State.mons.map(func(mon: Monster):
			return "%s L%d %d%% KP" % [_who(mon), mon._level, roundi(100.0 * maxf(mon.hp() - mon._lost_hp, 0) / mon.hp())])),
		", ".join(State.enemy_mons.map(func(mon: Monster): return "%s L%d (%s, %d Akt.)" % [_who(mon), mon._level,
			Enums.MON_RARITY.keys()[Monmap.rarity_of(mon._name)].capitalize(), mon._initial_moves])),
		" | Boss-Relikte: " + ", ".join(BossRelics.active.map(func(id): return tr(BossRelics.RELICS[id].name))) if not BossRelics.active.is_empty() else ""])

func _chron_battle_end(result: String) -> void:
	_battle_open = false
	_flush_pending_hit()
	for line: String in _trace.slice(1):
		_chron("   │ " + line)
	var per_mon := {}
	for key: String in _bot.battle_usage:
		var parts := key.split("|")
		if not per_mon.has(parts[0]):
			per_mon[parts[0]] = []
		per_mon[parts[0]].append("%s ×%d" % [parts[1], _bot.battle_usage[key]])
	for who in per_mon:
		_chron("   %s spielt: %s" % [who, ", ".join(per_mon[who])])
	for i in _bot.battle_catches.size():
		var attempt: Dictionary = _bot.battle_catches[i]
		# nur der letzte Versuch auf ein Monster kann der erfolgreiche sein
		var later: bool = _bot.battle_catches.slice(i + 1).any(func(other): return other.mon == attempt.mon)
		var caught: bool = not later and (State.catched_mons.has(attempt.mon) or State.mons.has(attempt.mon))
		_chron("   Fangversuch %s (%s, Chance %d%%) → %s" % [_who(attempt.mon),
			Enums.MON_RARITY.keys()[Monmap.rarity_of(attempt.mon._name)].capitalize(), roundi(attempt.chance * 100),
			"gefangen" if caught else "daneben"])
	_chron("   → %s" % result)
