class_name BossTransition
extends RefCounted

## Dramatischer Wechsel von der Karte in einen Boss-Kampf (Boss-Feld und Biom-Boss):
## die Karte blendet nach Schwarz aus (fade_out_to), der Kampf blendet aus Schwarz ein (fade_in, battle.gd _ready).
## Der schwarze Vorhang liegt auf einer eigenen CanvasLayer über allem und schluckt Klicks, solange er zu sehen ist.

const OUT_SECONDS := 0.8
const IN_SECONDS := 1.0
## so lange bleibt es zwischen Aus- und Einblenden schwarz
const HOLD_SECONDS := 0.25
const LAYER := 120

## gesetzt von fade_out_to, verbraucht vom Kampf: nur dann startet er schwarz
static var _pending := false

## Blendet die aktuelle Szene aus und wechselt danach zu path (SceneLoader.change_scene)
static func fade_out_to(host: Node, path: String) -> void:
	var curtain := _curtain(host, 0.0)
	_pending = true
	var tween := curtain.create_tween()
	tween.tween_property(curtain.get_child(0), "color:a", 1.0, OUT_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN)
	tween.tween_interval(HOLD_SECONDS)
	tween.tween_callback(SceneLoader.change_scene.bind(path))

## Kampf: startet schwarz und blendet ein, falls von der Karte aus ausgeblendet wurde. Wartet bis zum Ende.
static func fade_in(host: Node) -> void:
	if not _pending:
		return
	_pending = false
	var curtain := _curtain(host, 1.0)
	var tween := curtain.create_tween()
	tween.tween_property(curtain.get_child(0), "color:a", 0.0, IN_SECONDS).set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_OUT)
	tween.tween_callback(curtain.queue_free)
	await tween.finished

## Kampf mit Vorhang (battle_intro_spiral.gd): der Vorhang deckt aus Schwarz auf, das Einblenden entfällt
static func consume_pending() -> void:
	_pending = false

static func _curtain(host: Node, alpha: float) -> CanvasLayer:
	var layer := CanvasLayer.new()
	layer.layer = LAYER
	var rect := ColorRect.new()
	rect.color = Color(0, 0, 0, alpha)
	rect.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(rect)
	rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	host.add_child(layer)
	return layer
