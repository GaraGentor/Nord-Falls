extends Node

## Spielgefühl im Kampf: Bildschirmwackeln bei starken Treffern, kurzes Einfrieren (Hit-Stop) bei K.O. und kritischen
## Treffern. Hängt am Kampf (battle.gd _ready) und wackelt das Spielfeld (GameWindow: Hintergrund, Monster, Hand),
## die rechte UI-Leiste bleibt ruhig.
##
## Hit-Stop läuft über Engine.time_scale (wie die Kampfgeschwindigkeit, BattleControls): kurz fast auf 0, danach
## zurück auf den alten Wert. Hat in der Zwischenzeit jemand anders die Geschwindigkeit umgestellt (Zwischensequenz,
## Tempo-Knopf), bleibt dessen Wert stehen.

## Ab diesem Anteil der max. KP wackelt ein Treffer überhaupt
const SHAKE_MIN_SHARE := 0.12
## Treffer mit diesem Anteil der max. KP (oder mehr) wackeln voll
const SHAKE_FULL_SHARE := 0.5
const SHAKE_MAX_PIXELS := 14.0
const SHAKE_KILL_PIXELS := 18.0
## so viele Pixel pro Sekunde klingt das Wackeln ab (echte Zeit, auch während des Hit-Stops)
const SHAKE_DECAY := 60.0
## Element-Vorteil wackelt etwas mehr
const SUPER_EFFECTIVE_BONUS := 1.3

## Einfrieren in echten Sekunden
const HIT_STOP_CRIT := 0.09
const HIT_STOP_KILL := 0.16
## letzter Gegner fällt (Sieg): länger einfrieren, stärker wackeln und danach noch einmal nachwackeln
const HIT_STOP_FINAL := 0.32
const SHAKE_FINAL_PIXELS := 24.0
const SHAKE_AFTERSHOCK_PIXELS := 10.0
## Todes-Totem: kurzer Moment, bevor das Monster wieder aufsteht
const HIT_STOP_REVIVE := 0.12
const SHAKE_REVIVE_PIXELS := 8.0
const HIT_STOP_SCALE := 0.03
## der Treffer soll einfrieren, wenn der Effekt erscheint (MonsterScene.VFX_HIT_DELAY), nicht schon beim Rechnen
const IMPACT_DELAY := 0.1
## so weit muss der Hintergrund über das Spielfeld ragen, damit beim Wackeln kein Rand sichtbar wird
const BG_BLEED := SHAKE_FINAL_PIXELS + 2.0

var _field: Control
var _rest := Vector2.ZERO
var _shake := 0.0
var _last_ticks := 0

var _stopping := false
var _stop_until := 0
var _speed_before := 1.0

## der nächste Treffer des laufenden Angriffs ist kritisch (battle.gd _use_skill)
var crit_hits := false
## K.O.s, die schon beim Treffer eingefroren haben; alle anderen (Spiegelscherbe, Relikte, Status) bekommen den
## Hit-Stop erst, wenn das Monster fällt (Events.monster_faints)
var _handled_kills: Array[Monster] = []

func setup(field: Control, background: Control) -> void:
	_field = field
	if background:
		background.offset_left -= BG_BLEED
		background.offset_top -= BG_BLEED
		background.offset_right += BG_BLEED
		background.offset_bottom += BG_BLEED

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	Events.monster_hit_with_element.connect(_on_hit)
	Events.monster_faints.connect(_on_faint)
	Events.monster_revived.connect(_on_revived)
	_last_ticks = Time.get_ticks_msec()

func _exit_tree() -> void:
	if _stopping:
		_end_stop()
	if _field:
		_field.position = _rest

## Ein Treffer wird berechnet (Skills.deal_damage), _lost_hp ist da noch nicht abgezogen
func _on_hit(mon: Monster, damage: float, multiplier: float, _blocked: float = 0.0) -> void:
	if not is_inside_tree() or mon == null or damage <= 0.0:
		return
	var max_hp := maxf(mon.hp(), 1.0)
	var kills := mon.is_alive() and roundi(mon.hp() - mon._lost_hp - damage) <= 0
	var share := damage / max_hp
	if kills:
		_handled_kills.append(mon)
		_kill_juice(mon, IMPACT_DELAY)
	else:
		if share >= SHAKE_MIN_SHARE:
			var strength := clampf(inverse_lerp(SHAKE_MIN_SHARE, SHAKE_FULL_SHARE, share), 0.0, 1.0)
			var pixels := lerpf(SHAKE_MAX_PIXELS * 0.3, SHAKE_MAX_PIXELS, strength)
			if multiplier > 1.0:
				pixels *= SUPER_EFFECTIVE_BONUS
			shake(pixels)
		if crit_hits:
			shake(SHAKE_MAX_PIXELS * 0.6)
			hit_stop(HIT_STOP_CRIT)
	# ein vorhergesagter K.O., der ausbleibt (z. B. Übungskampf), soll später nicht den echten verschlucken
	if not kills:
		_handled_kills.erase(mon)

## K.O. ohne vorherigen Treffer-Hit-Stop: jetzt einfrieren
func _on_faint(mon: Monster) -> void:
	if not is_inside_tree() or mon == null:
		return
	if _handled_kills.has(mon):
		_handled_kills.erase(mon)
		return
	_kill_juice(mon, 0.0)

func _on_revived(mon: Monster) -> void:
	_handled_kills.erase(mon)
	if not is_inside_tree():
		return
	shake(SHAKE_REVIVE_PIXELS)
	hit_stop(HIT_STOP_REVIVE, 0.0)

## Der K.O., der den Kampf gewinnt (letzter Gegner, Helfer des Endboss-Relikts zählen nicht), bekommt mehr Wucht
func _kill_juice(mon: Monster, delay: float) -> void:
	if not _is_final_kill(mon):
		shake(SHAKE_KILL_PIXELS)
		hit_stop(HIT_STOP_KILL, delay)
		return
	shake(SHAKE_FINAL_PIXELS)
	await hit_stop(HIT_STOP_FINAL, delay)
	if is_inside_tree():
		shake(SHAKE_AFTERSHOCK_PIXELS)

func _is_final_kill(mon: Monster) -> bool:
	if not State.enemy_mons.has(mon) or mon._minion:
		return false
	return State.enemy_mons.all(func(other: Monster): return other == mon or other._minion or not other.is_alive())

## Wackeln starten bzw. verstärken (stärkerer Wert gewinnt)
func shake(pixels: float) -> void:
	if _field == null:
		return
	if _shake <= 0.0:
		_rest = _field.position
	_shake = maxf(_shake, minf(pixels, SHAKE_FINAL_PIXELS))

## Kurz einfrieren, startet erst nach delay (Kampfzeit). Kehrt erst zurück, wenn das Einfrieren vorbei ist.
func hit_stop(seconds: float, delay := IMPACT_DELAY) -> void:
	if delay > 0.0:
		await get_tree().create_timer(delay).timeout
	if not is_inside_tree():
		return
	# bei hoher Kampfgeschwindigkeit kürzer, sonst bremst es das Vorspulen aus
	var speed := Engine.time_scale if not _stopping else _speed_before
	var real := seconds / sqrt(maxf(speed, 1.0))
	_stop_until = maxi(_stop_until, Time.get_ticks_msec() + int(real * 1000.0))
	if not _stopping:
		_stopping = true
		_speed_before = Engine.time_scale
		Engine.time_scale = HIT_STOP_SCALE
	# echte Zeit, das Einfrieren selbst würde den Timer sonst mit einfrieren
	await get_tree().create_timer(real, true, false, true).timeout

func _end_stop() -> void:
	_stopping = false
	# nur zurückstellen, wenn niemand sonst die Geschwindigkeit inzwischen geändert hat
	if is_equal_approx(Engine.time_scale, HIT_STOP_SCALE):
		Engine.time_scale = _speed_before

func _process(_delta: float) -> void:
	var now := Time.get_ticks_msec()
	var real_delta := (now - _last_ticks) / 1000.0
	_last_ticks = now
	if _stopping and now >= _stop_until:
		_end_stop()
	if _field == null or _shake <= 0.0:
		return
	_shake = maxf(0.0, _shake - SHAKE_DECAY * real_delta)
	if _shake <= 0.0:
		_field.position = _rest
		return
	_field.position = _rest + Vector2(randf_range(-1, 1), randf_range(-1, 1)) * _shake
