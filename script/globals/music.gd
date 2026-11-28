extends Node

## Hintergrundmusik in drei Stimmungen, beim Wechsel wird kurz übergeblendet:
##  MAIN    Soundtrack im ganzen Spiel, Dauerschleife mit 3 Sekunden Stille zwischen zwei Durchläufen. Macht nach Kampf
##          oder Intro dort weiter, wo er aufgehört hat.
##  BATTLE  im Kampf (BATTLE_SCENE), ohne Pause nahtlos in Schleife. Schaltet sich beim Szenenwechsel selbst um.
##  INTRO   zum Story-Intro (StoryIntro ruft play_intro / end_intro), einmal durch.
## Beim allerersten Spielstart (Story-Intro noch nicht gesehen) läuft bis zum Intro gar nichts, damit dessen Lied das
## erste ist, das man hört; danach geht der Soundtrack ganz normal los.
## Stummschalten läuft über GameSettings.sound_muted (Master-Bus), umgeschaltet mit dem SoundButton.

enum Mood { MAIN, BATTLE, INTRO }

const TRACK := preload("res://assets/sound/track/Sketchbook 2024-11-07.ogg")
const BATTLE_TRACK := preload("res://assets/sound/track/Sketchbook 2025-12-11_VERSE.ogg")
const INTRO_TRACK := preload("res://assets/sound/track/Sketchbook 2025-12-17_SOFT.ogg")
const BATTLE_SCENE := "res://script/scenes/battle/battle.tscn"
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

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	# Soundtrack wiederholt sich selbst (wegen der Pause), Kampfmusik läuft in Schleife, Intro einmal
	_players[Mood.MAIN] = _make_player(TRACK, false)
	_players[Mood.BATTLE] = _make_player(BATTLE_TRACK, true)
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

func _on_scene_changed() -> void:
	# während des Intros entscheidet das Intro selbst (end_intro)
	if _mood == Mood.INTRO:
		return
	var scene := get_tree().current_scene
	var battle := scene != null and scene.scene_file_path == BATTLE_SCENE
	# Kampf neu gestartet (Wiederholen) oder Wechsel zwischen zwei Nicht-Kampf-Szenen: Musik läuft einfach weiter
	_switch(Mood.BATTLE if battle else Mood.MAIN)

## Blendet zur Stimmung mood über. Der Soundtrack pausiert nur (macht später weiter), die anderen stoppen.
## restart: auch wenn mood schon läuft, von vorne beginnen
func _switch(mood: Mood, restart := false) -> void:
	if mood == _mood and not restart and _players[mood].playing:
		return
	_mood = mood
	if _fade:
		_fade.kill()
	_fade = create_tween().set_parallel()
	var incoming: AudioStreamPlayer = _players[mood]
	if mood == Mood.MAIN:
		incoming.stream_paused = false
		if not incoming.playing and _gap.is_stopped():
			incoming.play()
	elif restart or not incoming.playing:
		incoming.volume_db = SILENT_DB
		incoming.play()
	_fade.tween_property(incoming, "volume_db", VOLUME_DB, FADE_SECONDS)
	var outgoing: Array[AudioStreamPlayer] = []
	for key in _players:
		if key != mood and (_players[key].playing or _players[key].stream_paused):
			outgoing.append(_players[key])
			_fade.tween_property(_players[key], "volume_db", SILENT_DB, FADE_SECONDS)
	_fade.chain().tween_callback(func():
		for player in outgoing:
			if player == _players[Mood.MAIN]:
				player.stream_paused = true
			else:
				player.stop())
