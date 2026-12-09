extends Node

## Hintergrundmusik in mehreren Stimmungen, beim Wechsel wird kurz übergeblendet:
##  MAIN     Soundtrack überall außer auf der Karte und im Kampf (Menüs, Laden, Trainer, Events, Belohnungen,
##           Judgement, Game Over / Sieg ...), Dauerschleife mit 3 Sekunden Stille zwischen zwei Durchläufen.
##  BIOME_*  auf der Karte (MAP_SCENE, auch mit Inventar oder Monster-Details, aber nicht mit offener Station),
##           im Kampf (BATTLE_SCENE) und im Letzten Willen (siehe hold), je nach Biom (State.map_level): Biom 1 BIOME_1,
##           Biom 2 und 3 BIOME_2, Biom 4 und 5 BIOME_3. Nahtlos in Schleife.
##  BOSS     im Kampf gegen den Endboss (State.is_final_boss), nahtlos in Schleife.
##  INTRO    zum Story-Intro (StoryIntro ruft play_intro / end_intro), einmal durch.
## Soundtrack und Biom-Lieder pausieren nur und machen später dort weiter, wo sie aufgehört haben; Boss und Intro
## beginnen jedes Mal von vorne. Die Stimmung schaltet sich beim Szenenwechsel selbst um.
## Beim allerersten Spielstart (Story-Intro noch nicht gesehen) läuft bis zum Intro gar nichts, damit dessen Lied das
## erste ist, das man hört; danach geht der Soundtrack ganz normal los.
## Stummschalten läuft über GameSettings.sound_muted (Master-Bus), umgeschaltet mit dem SoundButton.

enum Mood { MAIN, BIOME_1, BIOME_2, BIOME_3, BOSS, INTRO }

const TRACK := preload("res://assets/sound/track/Sketchbook 2024-11-07.ogg")
const BIOME_1_TRACK := preload("res://assets/sound/track/Sketchbook 2024-02-14_L01.ogg")
const BIOME_2_TRACK := preload("res://assets/sound/track/Sketchbook 2024-02-14_L02.ogg")
const BIOME_3_TRACK := preload("res://assets/sound/track/Sketchbook 2024-02-14_L03.ogg")
const BOSS_TRACK := preload("res://assets/sound/track/LVS04_08_Cursed_Forest_bpm100_loop.ogg")
const INTRO_TRACK := preload("res://assets/sound/track/Sketchbook 2025-12-17_SOFT.ogg")
const BATTLE_SCENE := "res://script/scenes/battle/battle.tscn"
const MAP_SCENE := "res://script/scenes/world_map/world_map.tscn"
## Lied pro Biom für Karte und Kampf (Index = State.map_level), tiefere Biome nehmen das letzte
const BIOME_MOODS := [Mood.BIOME_1, Mood.BIOME_2, Mood.BIOME_2, Mood.BIOME_3, Mood.BIOME_3]
## diese pausieren beim Wechsel nur, die anderen stoppen
const RESUMING_MOODS := [Mood.MAIN, Mood.BIOME_1, Mood.BIOME_2, Mood.BIOME_3]
## Pause zwischen zwei Durchläufen in Sekunden (nur Soundtrack)
const LOOP_GAP := 3.0
const VOLUME_DB := -6.0
## Überblenden beim Wechsel der Stimmung
const FADE_SECONDS := 0.6
const SILENT_DB := -50.0

var _players := {}
var _gap: Timer
var _mood := Mood.MAIN
## Stimmung, die vor dem Intro lief (danach geht es dahin zurück)
var _mood_before_intro := Mood.MAIN
var _fade: Tween
## Knoten, die gerade die Musik bestimmen (siehe hold): Knoten -> true = Biom-Lied, false = Soundtrack
var _holds := {}

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Soundtrack wiederholt sich selbst (wegen der Pause), Biom- und Boss-Lieder laufen in Schleife, Intro einmal
	_players[Mood.MAIN] = _make_player(TRACK, false)
	_players[Mood.BIOME_1] = _make_player(BIOME_1_TRACK, true)
	_players[Mood.BIOME_2] = _make_player(BIOME_2_TRACK, true)
	_players[Mood.BIOME_3] = _make_player(BIOME_3_TRACK, true)
	_players[Mood.BOSS] = _make_player(BOSS_TRACK, true)
	_players[Mood.INTRO] = _make_player(INTRO_TRACK, false)
	_gap = Timer.new()
	_gap.one_shot = true
	_gap.wait_time = LOOP_GAP
	# der Kampf beschleunigt über Engine.time_scale, die Pause bleibt trotzdem 3 echte Sekunden
	_gap.ignore_time_scale = true
	add_child(_gap)
	_players[Mood.MAIN].finished.connect(_gap.start)
	_gap.timeout.connect(_on_gap_timeout)
	get_tree().scene_changed.connect(_on_scene_changed)
	# erster Start: Stille bis zum Story-Intro
	if not SaveManager.save_data.get("story_intro_seen", false):
		_mood = Mood.INTRO
		_mood_before_intro = Mood.MAIN
		return
	_players[Mood.MAIN].volume_db = VOLUME_DB
	_players[Mood.MAIN].play()

func _make_player(track: AudioStream, loop: bool) -> AudioStreamPlayer:
	var stream: AudioStream = track.duplicate()
	if "loop" in stream:
		stream.loop = loop
	var player := AudioStreamPlayer.new()
	player.stream = stream
	player.volume_db = SILENT_DB
	add_child(player)
	return player

## Story-Intro beginnt: Intro-Lied von vorne
func play_intro() -> void:
	if _mood != Mood.INTRO:
		_mood_before_intro = _mood
	_switch(Mood.INTRO, true)

## Story-Intro vorbei (oder übersprungen): zurück zur Musik davor
func end_intro() -> void:
	if _mood == Mood.INTRO:
		_switch(_mood_before_intro)

## nach der Pause weiter, aber nur wenn gerade der Soundtrack dran ist (sonst später von vorne)
func _on_gap_timeout() -> void:
	if _mood == Mood.MAIN:
		_players[Mood.MAIN].play()

## Solange node im Baum hängt, bestimmt er die Musik statt der Szene: biome = Lied des Bioms, sonst Soundtrack.
## Die Karte meldet so ihre Stationen (Laden, Trainer, Belohnungen ...), das Judgement den Letzten Willen.
## Halten mehrere Knoten gleichzeitig, gewinnt das Biom-Lied.
func hold(node: Node, biome := false) -> void:
	_holds[node] = biome
	node.tree_exited.connect(func():
		_holds.erase(node)
		_refresh(), CONNECT_ONE_SHOT)
	_refresh()

func _on_scene_changed() -> void:
	_refresh()

func _refresh() -> void:
	# während des Intros entscheidet das Intro selbst (end_intro)
	if _mood == Mood.INTRO:
		return
	var scene := get_tree().current_scene
	if scene == null:
		return
	# Kampf neu gestartet (Wiederholen) oder Wechsel zwischen Szenen mit gleicher Stimmung: Musik läuft einfach weiter
	_switch(_mood_for_scene(scene.scene_file_path))

func _mood_for_scene(path: String) -> Mood:
	if not _holds.is_empty():
		return _biome_mood() if _holds.values().has(true) else Mood.MAIN
	if path != BATTLE_SCENE and path != MAP_SCENE:
		return Mood.MAIN
	if path == BATTLE_SCENE and (State.is_final_boss or State.is_world_eater_fight):
		return Mood.BOSS
	return _biome_mood()

func _biome_mood() -> Mood:
	return BIOME_MOODS[clampi(State.map_level, 0, BIOME_MOODS.size() - 1)]

## Blendet zur Stimmung mood über. Soundtrack und Biom-Lieder pausieren nur (machen später weiter), die anderen stoppen.
## restart: auch wenn mood schon läuft, von vorne beginnen
func _switch(mood: Mood, restart := false) -> void:
	if mood == _mood and not restart and _players[mood].playing:
		return
	_mood = mood
	if _fade:
		_fade.kill()
	_fade = create_tween().set_parallel()
	var incoming: AudioStreamPlayer = _players[mood]
	if RESUMING_MOODS.has(mood) and not restart:
		incoming.stream_paused = false
		if not incoming.playing and (mood != Mood.MAIN or _gap.is_stopped()):
			incoming.play()
	elif restart or not incoming.playing:
		incoming.stream_paused = false
		incoming.volume_db = SILENT_DB
		incoming.play()
	_fade.tween_property(incoming, "volume_db", VOLUME_DB, FADE_SECONDS)
	var outgoing: Array[AudioStreamPlayer] = []
	var paused_moods: Array = []
	for key in _players:
		if key != mood and (_players[key].playing or _players[key].stream_paused):
			outgoing.append(_players[key])
			if RESUMING_MOODS.has(key):
				paused_moods.append(_players[key])
			_fade.tween_property(_players[key], "volume_db", SILENT_DB, FADE_SECONDS)
	_fade.chain().tween_callback(func():
		for player in outgoing:
			if paused_moods.has(player):
				player.stream_paused = true
			else:
				player.stop())
