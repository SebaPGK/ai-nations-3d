class_name WaveformWidget
extends Control

## Lightweight procedural sci-fi voice waveform indicator for the Broadcast Card.

var accent_color: Color = Color("#38BDF8")
var speaking: bool = false

var _phase: float = 0.0
var _energy: float = 0.25
const BAR_COUNT := 15


func _ready() -> void:
	custom_minimum_size = Vector2(78.0, 28.0)


func trigger_speech_pulse() -> void:
	speaking = true
	_energy = 1.0


func _process(delta: float) -> void:
	_phase += delta * (7.5 if speaking else 2.2)
	var target: float = 0.92 if speaking else 0.22
	_energy = lerpf(_energy, target, minf(1.0, delta * 3.5))
	queue_redraw()


func _draw() -> void:
	var w: float = size.x
	var h: float = size.y
	if w <= 2.0 or h <= 2.0:
		return
	var step: float = w / float(BAR_COUNT)
	var bar_w: float = maxf(2.0, step * 0.48)
	var mid_y: float = h * 0.5

	for i: int in range(BAR_COUNT):
		var norm: float = float(i) / float(BAR_COUNT - 1)
		var envelope: float = sin(norm * PI)
		var wave: float = 0.45 + 0.55 * absf(sin(_phase + float(i) * 0.72))
		var bar_h: float = maxf(3.0, h * 0.88 * envelope * wave * _energy)
		var x: float = float(i) * step + (step - bar_w) * 0.5
		var col := Color(accent_color.r, accent_color.g, accent_color.b, 0.35 + 0.65 * envelope)
		draw_rect(Rect2(x, mid_y - bar_h * 0.5, bar_w, bar_h), col, true)
