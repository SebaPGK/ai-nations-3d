class_name SciFiTheme
extends RefCounted

## Minimalist dark-glass sci-fi telemetry UI theme & StyleBoxFlat factory
## matching the AI Nations 3D 16:9 (YouTube) and 9:16 (TikTok/Shorts) broadcast designs.

const BG_GLASS := Color(0.047, 0.075, 0.137, 0.84)
const BG_PILL := Color(0.039, 0.063, 0.118, 0.88)
const BG_TICKER := Color(0.031, 0.051, 0.098, 0.90)
const BORDER_DEFAULT := Color(0.32, 0.56, 0.80, 0.38)
const TEXT_PRIMARY := Color(0.93, 0.96, 1.0, 1.0)
const TEXT_MUTED := Color(0.62, 0.72, 0.84, 1.0)

const COLOR_CLAUDE := Color("#D97757")
const COLOR_CHATGPT := Color("#10A37F")
const COLOR_GEMINI := Color("#4285F4")
const COLOR_CYAN := Color("#38BDF8")
const COLOR_CRISIS := Color("#EF4444")
const COLOR_BUILD := Color("#38BDF8")
const COLOR_MOON := Color("#F59E0B")
const COLOR_TREATY := Color("#10B981")
const COLOR_SPEECH := Color("#A78BFA")

static var _font_oxanium_bold: Font
static var _font_oxanium_semi: Font
static var _font_exo_medium: Font
static var _font_exo_semi: Font
static var _font_mono: Font


static func _make_variation(path: String, weight: int) -> Font:
	if not ResourceLoader.exists(path):
		return ThemeDB.fallback_font
	var base_font: FontFile = load(path) as FontFile
	if base_font == null:
		return ThemeDB.fallback_font
	var fv := FontVariation.new()
	fv.base_font = base_font
	fv.variation_opentype = {&"wght": weight}
	return fv


static func font_display_bold() -> Font:
	if _font_oxanium_bold == null:
		_font_oxanium_bold = _make_variation("res://fonts/Oxanium-Variable.ttf", 700)
	return _font_oxanium_bold


static func font_display_semi() -> Font:
	if _font_oxanium_semi == null:
		_font_oxanium_semi = _make_variation("res://fonts/Oxanium-Variable.ttf", 600)
	return _font_oxanium_semi


static func font_ui_medium() -> Font:
	if _font_exo_medium == null:
		_font_exo_medium = _make_variation("res://fonts/Exo2-Variable.ttf", 500)
	return _font_exo_medium


static func font_ui_semi() -> Font:
	if _font_exo_semi == null:
		_font_exo_semi = _make_variation("res://fonts/Exo2-Variable.ttf", 600)
	return _font_exo_semi


static func font_mono() -> Font:
	if _font_mono == null:
		_font_mono = _make_variation("res://fonts/JetBrainsMono-Variable.ttf", 500)
	return _font_mono


static func planet_accent(planet_id: String) -> Color:
	match planet_id:
		"planet_claude":
			return COLOR_CLAUDE
		"planet_chatgpt":
			return COLOR_CHATGPT
		"planet_gemini":
			return COLOR_GEMINI
		"moon_selene":
			return Color("#7DD3FC")
		"moon_kestrel":
			return COLOR_MOON
		_:
			return COLOR_CYAN


static func glass_panel(
	border_color: Color = BORDER_DEFAULT,
	radius: int = 10,
	pad_h: int = 14,
	pad_v: int = 10,
) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_GLASS
	sb.border_color = border_color
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(radius)
	sb.content_margin_left = pad_h
	sb.content_margin_right = pad_h
	sb.content_margin_top = pad_v
	sb.content_margin_bottom = pad_v
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.34)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0.0, 3.0)
	return sb


static func status_pill() -> StyleBoxFlat:
	var sb := glass_panel(Color(0.35, 0.62, 0.88, 0.45), 18, 18, 7)
	sb.bg_color = BG_PILL
	return sb


static func faction_card(accent: Color, active: bool) -> StyleBoxFlat:
	var border_col: Color = Color(accent.r, accent.g, accent.b, 0.95 if active else 0.42)
	var sb := glass_panel(border_col, 9, 10, 7)
	sb.bg_color = Color(accent.r * 0.14 + 0.04, accent.g * 0.14 + 0.06, accent.b * 0.14 + 0.11, 0.88) if active else BG_GLASS
	sb.set_border_width_all(2 if active else 1)
	if active:
		sb.shadow_color = Color(accent.r, accent.g, accent.b, 0.35)
		sb.shadow_size = 12
	return sb


static func broadcast_card(accent: Color) -> StyleBoxFlat:
	var sb := glass_panel(Color(accent.r, accent.g, accent.b, 0.42), 10, 18, 12)
	sb.bg_color = Color(0.043, 0.070, 0.132, 0.88)
	sb.border_width_left = 5
	sb.border_color = accent
	sb.shadow_color = Color(0.0, 0.0, 0.0, 0.42)
	sb.shadow_size = 14
	return sb


static func ticker_bar() -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = BG_TICKER
	sb.border_color = Color(0.30, 0.52, 0.78, 0.30)
	sb.border_width_top = 1
	sb.content_margin_left = 18
	sb.content_margin_right = 18
	sb.content_margin_top = 5
	sb.content_margin_bottom = 5
	return sb


static func event_badge(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.22)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.80)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(4)
	sb.content_margin_left = 6
	sb.content_margin_right = 6
	sb.content_margin_top = 2
	sb.content_margin_bottom = 2
	return sb


static func poll_bar_bg(accent: Color) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color(accent.r, accent.g, accent.b, 0.14)
	sb.border_color = Color(accent.r, accent.g, accent.b, 0.55)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(6)
	sb.content_margin_left = 8
	sb.content_margin_right = 8
	sb.content_margin_top = 4
	sb.content_margin_bottom = 4
	return sb


static func sci_fi_button(hover: bool = false, pressed: bool = false, accent: Color = COLOR_CYAN) -> StyleBoxFlat:
	var sb := StyleBoxFlat.new()
	if pressed:
		sb.bg_color = Color(accent.r, accent.g, accent.b, 0.30)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.95)
	elif hover:
		sb.bg_color = Color(accent.r, accent.g, accent.b, 0.18)
		sb.border_color = Color(accent.r, accent.g, accent.b, 0.78)
	else:
		sb.bg_color = Color(0.055, 0.090, 0.165, 0.84)
		sb.border_color = Color(0.32, 0.56, 0.80, 0.42)
	sb.set_border_width_all(1)
	sb.set_corner_radius_all(7)
	sb.content_margin_left = 11
	sb.content_margin_right = 11
	sb.content_margin_top = 6
	sb.content_margin_bottom = 6
	return sb


static func build_global_theme() -> Theme:
	var theme := Theme.new()
	theme.default_font = font_ui_medium()
	theme.default_font_size = 14

	theme.set_color("font_color", "Label", TEXT_PRIMARY)
	theme.set_color("font_color", "Button", TEXT_PRIMARY)
	theme.set_color("font_hover_color", "Button", Color.WHITE)
	theme.set_color("font_pressed_color", "Button", Color.WHITE)
	theme.set_font("font", "Button", font_ui_semi())
	theme.set_font_size("font_size", "Button", 13)

	theme.set_stylebox("normal", "Button", sci_fi_button(false, false))
	theme.set_stylebox("hover", "Button", sci_fi_button(true, false))
	theme.set_stylebox("pressed", "Button", sci_fi_button(false, true))
	theme.set_stylebox("focus", "Button", sci_fi_button(true, false))
	theme.set_stylebox("panel", "PanelContainer", glass_panel())

	var sep := StyleBoxFlat.new()
	sep.bg_color = Color(0.32, 0.56, 0.80, 0.25)
	sep.content_margin_top = 1
	sep.content_margin_bottom = 1
	theme.set_stylebox("separator", "HSeparator", sep)
	return theme
