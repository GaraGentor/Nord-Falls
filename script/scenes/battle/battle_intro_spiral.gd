extends CanvasLayer

## Kampfbeginn: schwarzer Vorhang, der von unten nach oben aufdeckt (battle.gd _ready).
## Die weiche Kante wandert vom unteren zum oberen Bildschirmrand: so sind zuerst die eigenen Monster (unten) zu sehen,
## dann die Gegner (oben). Läuft in echter Zeit, die Kampfgeschwindigkeit (Engine.time_scale) beschleunigt sie nicht.

const SECONDS := 0.8
const LAYER := 121
## weiche Kante, Anteil der Bildschirmhöhe
const EDGE := 0.08

const SHADER_CODE := """
shader_type canvas_item;
uniform float progress : hint_range(0.0, 1.0) = 0.0;
uniform float edge = 0.08;

void fragment() {
	// 0 = unterer Rand, 1 = oberer Rand
	float h = 1.0 - UV.y;
	// progress läuft etwas über 1 hinaus, damit auch die weiche Kante ganz verschwindet
	float open = progress * (1.0 + edge);
	float alpha = smoothstep(open - edge, open, h);
	COLOR = vec4(0.0, 0.0, 0.0, alpha);
}
"""

var _rect: ColorRect
var _material: ShaderMaterial

## Startet sofort komplett schwarz.
func _init() -> void:
	layer = LAYER
	_rect = ColorRect.new()
	_rect.mouse_filter = Control.MOUSE_FILTER_STOP
	var shader := Shader.new()
	shader.code = SHADER_CODE
	_material = ShaderMaterial.new()
	_material.shader = shader
	_material.set_shader_parameter("edge", EDGE)
	_material.set_shader_parameter("progress", 0.0)
	_rect.material = _material
	add_child(_rect)
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

## Deckt von unten nach oben auf und entfernt sich danach. Wartet bis zum Ende.
func play() -> void:
	var tween := create_tween().set_ignore_time_scale(true)
	tween.tween_method(func(v: float): _material.set_shader_parameter("progress", v), 0.0, 1.0, SECONDS) \
		.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
	await tween.finished
	queue_free()
