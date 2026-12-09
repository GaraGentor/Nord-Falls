extends CanvasLayer

## Kampfbeginn: schwarzer Vorhang, der sich einmal spiralförmig öffnet (battle.gd _ready).
## Mittelpunkt liegt auf der Grenze zwischen Spielfeld und rechter UI-Leiste (vertikal mittig). Von dort läuft ein
## gerader Rand wie ein Uhrzeiger: er zeigt zuerst nach unten und dreht sich genau einmal im Uhrzeigersinn, bis alles
## offen ist (mit SWIRL > 0 wird daraus ein gebogener Spiralarm). So sind zuerst die eigenen Monster (unten links) zu sehen,
## dann die Gegner (oben links), dann das Zugrad (oben in der UI-Leiste), zuletzt der Rest rechts.
## Läuft in echter Zeit, die Kampfgeschwindigkeit (Engine.time_scale) beschleunigt sie nicht.

const SECONDS := 1.0
const LAYER := 121
## wie weit der Arm im Verhältnis zur Drehung wächst: 0 = gerader Rand wie ein Uhrzeiger,
## größer = gebogener Spiralarm, der sich eher von innen nach außen öffnet
const SWIRL := 0.0
## weiche Kante, Anteil der ganzen Öffnung
const EDGE := 0.03

const SHADER_CODE := """
shader_type canvas_item;
uniform vec2 rect_size = vec2(1920.0, 1080.0);
uniform vec2 origin = vec2(1340.0, 1080.0);
uniform float max_radius = 1500.0;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float swirl = 0.18;
uniform float edge = 0.04;

void fragment() {
	vec2 d = UV * rect_size - origin;
	// Winkel im Uhrzeigersinn ab unten: 0 = unten, 0.25 = links, 0.5 = oben, 0.75 = rechts
	float a = mod(atan(-d.x, d.y), 6.28318531) / 6.28318531;
	float r = length(d) / max_radius;
	// der Arm steht bei Winkel a im Abstand (progress * (1 + swirl) - a) / swirl vom Mittelpunkt
	float t = (a + r * swirl) / (1.0 + swirl);
	// progress läuft etwas über 1 hinaus, damit auch die weiche Kante ganz verschwindet
	float open = progress * (1.0 + edge);
	float alpha = smoothstep(open - edge, open, t);
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}
"""

var _rect: ColorRect
var _material: ShaderMaterial

## origin: Ursprung der Spirale in Bildschirmkoordinaten. Startet sofort komplett schwarz.
func _init(origin: Vector2, screen_size: Vector2) -> void:
	layer = LAYER
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("rect_size", screen_size)
	_material.set_shader_parameter("origin", origin)
	var corners := [Vector2.ZERO, Vector2(screen_size.x, 0), Vector2(0, screen_size.y), screen_size]
	var max_radius := 1.0
	for corner: Vector2 in corners:
		max_radius = maxf(max_radius, origin.distance_to(corner))
	_material.set_shader_parameter("max_radius", max_radius)
	_material.set_shader_parameter("swirl", SWIRL)
	_material.set_shader_parameter("edge", EDGE)
	_material.set_shader_parameter("progress", 0.0)
	_rect.material = _material
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Öffnet die Spirale und entfernt sich danach. Wartet bis zum Ende.
func play() -> void:
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_method(func(v: float): _material.set_shader_parameter("progress", v), 0.0, 1.0, SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	queue_free()
