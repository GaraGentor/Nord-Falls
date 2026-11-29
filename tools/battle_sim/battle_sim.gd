extends Node

## Kampf-Simulation: spielt viele Kämpfe mit der echten Kampfszene (battle.tscn), ohne Fenster und im Zeitraffer.
## Ein einfacher Bot spielt das eigene Team (bester Zug nach der Bewertung der Gegner-KI, battle.gd _score_action),
## die Gegner spielen wie im Spiel. Gefangen wird nicht, Items werden nicht eingesetzt.
## Start: tools/battle_sim/battle_sim.sh (dort stehen auch die Optionen). Gespeichert wird nichts (SaveManager.is_battle_sim).
##
## Ausgabe: Zeilen mit "SIM|" am Anfang (pro Kampf eine), am Ende eine Zusammenfassung "SIM_SUMMARY|".

const BATTLE_SCENE := preload("res://script/scenes/battle/battle.tscn")
const BattleBot := preload("res://tools/battle_sim/battle_bot.gd")
## Spielzeit pro Frame: --fixed-fps 60 und dieser Zeitraffer -> 1/6 s Spielzeit pro Frame
const TIME_SCALE := 10.0
## so lange (Spielzeit) wartet der Bot nach jeder Karte, bis Animationen und K.O.s durch sind
const ACTION_PAUSE := 1.2
## Notbremse: ein Kampf, der länger dauert (Spielzeit), gilt als hängengeblieben
const MAX_BATTLE_TIME := 1800.0
## Notbremse: so viele Runden höchstens
const MAX_ROUNDS := 60

var _battles := 20
var _depth := 0
var _level := -1
## das eigene Team hat im Spiel höchstens 2 Monster (judgement.gd MAX_TEAM)
const MAX_TEAM := 2
var _team_size := MAX_TEAM
var _team_names: Array = []
var _enemy_count := 0
var _boss := false
var _random_bot := false
var _seed := -1
var _verbose := false

var _battle: Node
var _index := 0
var _battle_time := 0.0
var _wait := 0.0
var _started_ms := 0
var _results: Array = []
var _team_at_start: Array = []
var _enemies_at_start: Array = []
var _bot: BattleBot

func _ready() -> void:
	_parse_args()
	if _seed >= 0:
		seed(_seed)
	Engine.time_scale = TIME_SCALE
	_log("start: %d Kämpfe, Tiefe %d, Stufe %s, Team %s, Bot %s" % [_battles, _depth + 1,
		str(_level) if _level > 0 else "auto", _team_names if not _team_names.is_empty() else "zufällig %d" % _team_size,
		"zufällig" if _random_bot else "gierig"])
	_start_next.call_deferred()

func _parse_args() -> void:
	for arg: String in OS.get_cmdline_user_args():
		var parts := arg.trim_prefix("--").split("=", true, 1)
		var key := parts[0]
		var value := parts[1] if parts.size() > 1 else ""
		match key:
			"battles": _battles = int(value)
			"depth": _depth = maxi(int(value) - 1, 0)
			"level": _level = int(value)
			"team-size": _team_size = clampi(int(value), 1, MAX_TEAM)
			"team": _team_names = Array(value.split(",", false)).slice(0, MAX_TEAM)
			"enemies": _enemy_count = int(value)
			"boss": _boss = true
			"random-bot": _random_bot = true
			"seed": _seed = int(value)
			"verbose": _verbose = true

# ─────────────────────────
# Aufbau eines Kampfs

func _start_next() -> void:
	if _index >= _battles:
		_finish()
		return
	_prepare_state()
	_battle_time = 0.0
	_wait = ACTION_PAUSE
	_bot = BattleBot.new()
	_bot.random_moves = _random_bot
	_bot.verbose = _verbose
	_started_ms = Time.get_ticks_msec()
	_battle = BATTLE_SCENE.instantiate()
	get_tree().root.add_child(_battle)
	get_tree().current_scene = _battle
	_team_at_start = State.mons.map(_describe)
	_enemies_at_start = State.enemy_mons.map(_describe)

func _prepare_state() -> void:
	State.reset()
	State.roll_mon_stats()
	State.biome_path = Map.generate_biome_path()
	Map.generate_biome_pools(State.biome_path)
	State.map_level = mini(_depth, State.biome_path.size() - 1)
	# kein Einstiegskampf (Map.is_easy_start)
	State.biome_fight_index = Map.EASY_START_FIGHTS + 2
	var ref_half: int = (_level - State.INITIAL_LEVEL) * 2 if _level > 0 else _auto_ref_half()
	Map.pending_ref_half = maxi(ref_half, 0)
	var level := Map.ref_level(Map.pending_ref_half)
	State.is_boss_fight = _boss
	if _boss:
		Map.boss_ref_half = Map.pending_ref_half
	State.mons = _make_team(level)
	State.starter = State.mons[0]
	State.starter_name = State.starter._name
	if _enemy_count > 0:
		DebugSettings.next_enemy_count = _enemy_count

## Stufe etwa wie im Spiel: pro Biom kommen ein paar Stufen dazu
func _auto_ref_half() -> int:
	return _depth * 10

func _make_team(level: int) -> Array[Monster]:
	var team: Array[Monster] = []
	if _team_names.is_empty():
		# verschiedene Arten aus dem Pool des Bioms, wie gefangene Monster
		var pool: Array = State.biome_pools[State.map_level].duplicate()
		pool.shuffle()
		for mon_name in pool.slice(0, _team_size):
			team.append_array(Helper.generate_mons({"count": 1, "level": level, "species": [mon_name]}))
	else:
		for mon_name in _team_names:
			team.append_array(Helper.generate_mons({"count": 1, "level": level, "species": [mon_name]}))
	# wie gefangene Monster: keine Gegner-Extras mehr
	for mon in team:
		mon._initial_moves = Monster.BASE_MOVES
		mon._computed_moves = Monster.BASE_MOVES
		mon._bounty = ""
		mon._is_boss = false
		mon.unlock_skills()
	return team

# ─────────────────────────
# Ablauf

func _process(delta: float) -> void:
	Engine.time_scale = TIME_SCALE
	if _battle == null or not is_instance_valid(_battle) or not _battle.is_inside_tree():
		return
	_battle_time += delta
	if _battle._battle_over or _all_down(State.mons) or _all_down(State.enemy_mons):
		_end_battle("ok")
		return
	if _battle_time > MAX_BATTLE_TIME or _battle.turn_wheel.round_number > MAX_ROUNDS:
		_end_battle("timeout")
		return
	_wait -= delta
	if _wait > 0.0:
		return
	_bot_step()

func _all_down(mons: Array) -> bool:
	return not mons.is_empty() and mons.all(func(mon: Monster): return not mon.is_alive())

func _bot_step() -> void:
	if _bot.step(_battle):
		_wait = ACTION_PAUSE

func _end_battle(status: String) -> void:
	var won := not _all_down(State.mons) and _all_down(State.enemy_mons)
	var result := {
		"index": _index,
		"status": status,
		"won": won,
		"rounds": _battle.turn_wheel.round_number,
		"cards": _bot.cards_played,
		"game_seconds": snappedf(_battle_time, 0.1),
		"real_ms": Time.get_ticks_msec() - _started_ms,
		"team": _team_at_start,
		"enemies": _enemies_at_start,
		"team_alive": State.mons.filter(func(mon: Monster): return mon.is_alive()).size(),
		"team_hp_left": snappedf(_hp_share(State.mons), 0.01),
		"enemy_hp_left": snappedf(_hp_share(State.enemy_mons), 0.01),
	}
	_results.append(result)
	print("SIM|", JSON.stringify(result))
	var old := _battle
	_battle = null
	get_tree().current_scene = null
	old.queue_free()
	_index += 1
	# einen Frame warten, bis die alte Szene weg ist (_exit_tree räumt Signale und Zustand auf)
	await get_tree().process_frame
	await get_tree().process_frame
	_start_next()

func _hp_share(mons: Array) -> float:
	var total := 0.0
	var left := 0.0
	for mon: Monster in mons:
		total += mon.hp()
		left += maxf(mon.hp() - mon._lost_hp, 0.0)
	return left / total if total > 0.0 else 0.0

func _describe(mon: Monster) -> String:
	return "%s L%d x%d" % [mon._name, mon._level, mon._initial_moves]

func _finish() -> void:
	var done := _results.filter(func(r): return r.status == "ok")
	var wins := done.filter(func(r): return r.won).size()
	var summary := {
		"battles": _results.size(),
		"timeouts": _results.size() - done.size(),
		"wins": wins,
		"winrate": snappedf(float(wins) / maxf(done.size(), 1), 0.001),
		"avg_rounds": snappedf(_avg(done, "rounds"), 0.1),
		"avg_team_hp_left_on_win": snappedf(_avg(done.filter(func(r): return r.won), "team_hp_left"), 0.01),
		"avg_real_ms": roundi(_avg(_results, "real_ms")),
	}
	print("SIM_SUMMARY|", JSON.stringify(summary))
	get_tree().quit()

func _avg(rows: Array, key: String) -> float:
	if rows.is_empty():
		return 0.0
	var total := 0.0
	for row in rows:
		total += float(row[key])
	return total / rows.size()

func _log(text: String) -> void:
	print("SIM_LOG| ", text)
