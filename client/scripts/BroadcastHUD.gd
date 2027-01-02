class_name BroadcastHUD
extends Control

## Dual-layout Sci-Fi Broadcast HUD for AI Nations 3D:
##   - 16:9 YouTube Live / Desktop Layout (Standings, Live Pill, Live Feed, Broadcast Card, Ticker)
##   - 9:16 TikTok Live / Shorts Vertical Layout (Top Faction Cards, Center 3D, Broadcast + Poll)
##   - Toggleable Admin Control Bar ([B] Broadcast Mode, [V] 9:16 Vertical, [A] Auto-Director, [H] Hide HUD)

signal view_requested(target_id: String)
signal step_requested
signal leader_turn_requested
signal crisis_requested(crisis_type: String)
signal broadcast_toggled(enabled: bool)
signal vertical_toggled(enabled: bool)
signal auto_director_toggled(enabled: bool)
signal auto_sim_toggled(enabled: bool)

var broadcast_mode: bool = false
var vertical_mode: bool = false
var auto_director_enabled: bool = false
var auto_sim_running: bool = false
var reasoning_open: bool = false

# Landscape 16:9 widgets
var _landscape_root: Control
var _status_pill_label: Label
var _live_dot: ColorRect
var _standings_rows: Dictionary = {}
var _feed_vbox: VBoxContainer
var _broadcast_wrap: Control
var _broadcast_card: PanelContainer
var _broadcast_icon_panel: PanelContainer
var _broadcast_leader_label: Label
var _broadcast_quote_label: Label
var _broadcast_waveform: WaveformWidget
var _ticker_label: Label

# Vertical 9:16 widgets
var _vertical_root: Control
var _vertical_frame: Control
var _vertical_pill_label: Label
var _v_live_dot: ColorRect
var _vertical_cards: Dictionary = {}
var _v_low_vb: VBoxContainer
var _v_broadcast_card: PanelContainer
var _v_leader_label: Label
var _v_quote_label: Label
var _v_waveform: WaveformWidget
var _v_poll_timer_label: Label
var _v_poll_bars: Array = []

# Admin overlay widgets
var _admin_root: Control
var _reasoning_drawer: PanelContainer
var _reasoning_title: Label
var _reasoning_body: Label
var _feedback_label: Label
var _btn_auto_cam: Button
var _btn_auto_sim: Button
var _btn_broadcast: Button
var _btn_vertical: Button
var _btn_mind: Button

var _pulse_time: float = 0.0
var _feed_entries: Array[Dictionary] = []
var _last_speech_text: String = ""

const PLANET_ORDER := ["planet_claude", "planet_chatgpt", "planet_gemini"]
const PLANET_SHORT := {
	"planet_claude": "Claude",
	"planet_chatgpt": "ChatGPT",
	"planet_gemini": "Gemini",
}
const LEADER_TITLES := {
	"planet_claude": "CHANCELLOR CLAUDE",
	"planet_chatgpt": "DIRECTOR CHATGPT",
	"planet_gemini": "ARCHON GEMINI",
}


func _ready() -> void:
	_make_full_rect(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = SciFiTheme.build_global_theme()

	_build_landscape_hud()
	_build_vertical_hud()
	_build_admin_overlay()

	get_viewport().size_changed.connect(_layout_vertical_frame)
	push_event("SYSTEM", "AI Nations 3D telemetry link online")
	_apply_mode_visibility()
	call_deferred("_layout_vertical_frame")


static func _make_full_rect(ctrl: Control) -> void:
	ctrl.anchor_left = 0.0
	ctrl.anchor_top = 0.0
	ctrl.anchor_right = 1.0
	ctrl.anchor_bottom = 1.0
	ctrl.offset_left = 0.0
	ctrl.offset_top = 0.0
	ctrl.offset_right = 0.0
	ctrl.offset_bottom = 0.0


func _process(delta: float) -> void:
	_pulse_time += delta
	var live_alpha: float = 0.55 + 0.45 * sin(_pulse_time * 3.8)
	if _live_dot != null:
		_live_dot.modulate.a = live_alpha
	if _v_live_dot != null:
		_v_live_dot.modulate.a = live_alpha


func set_modes(p_broadcast: bool, p_vertical: bool, p_auto_director: bool) -> void:
	broadcast_mode = p_broadcast
	vertical_mode = p_vertical
	auto_director_enabled = p_auto_director
	_apply_mode_visibility()


func set_feedback(text: String) -> void:
	if _feedback_label != null:
		_feedback_label.text = text


func push_event(tag: String, headline: String) -> void:
	var entry := {"tag": tag.to_upper(), "text": headline}
	if not _feed_entries.is_empty():
		var top: Dictionary = _feed_entries[0]
		if top["tag"] == entry["tag"] and top["text"] == entry["text"]:
			return
	_feed_entries.push_front(entry)
	if _feed_entries.size() > 5:
		_feed_entries.resize(5)
	_render_feed()


func sync_backend_events(events: Array) -> void:
	if events.is_empty():
		return
	var next_entries: Array[Dictionary] = []
	var start_idx: int = maxi(0, events.size() - 5)
	for i: int in range(events.size() - 1, start_idx - 1, -1):
		var ev_var: Variant = events[i]
		if typeof(ev_var) != TYPE_DICTIONARY:
			continue
		var ev: Dictionary = ev_var
		next_entries.append({
			"tag": str(ev.get("tag", "EVENT")).to_upper(),
			"text": str(ev.get("headline", "")),
		})
	if not next_entries.is_empty():
		_feed_entries = next_entries
		_render_feed()


func set_auto_sim_running(running: bool) -> void:
	auto_sim_running = running
	if _btn_auto_sim != null:
		_btn_auto_sim.text = "Auto-Sim: ON" if auto_sim_running else "Auto-Sim: OFF"


func update_state(
	world: Dictionary,
	budget: Dictionary,
	active_view: String,
	view_title: String,
	next_turn_label: String,
) -> void:
	var day: int = int(world.get("day", 1))
	var hour: int = int(float(world.get("hour", 8.0)))
	var mode_tag: String = "AUTO-DIRECTOR" if auto_director_enabled else "FREE CAM"
	var short_view: String = view_title.split("—")[0].strip_edges().to_upper()

	_status_pill_label.text = "LIVE   DAY %d · %02d:00   |   %s   |   %s" % [
		day, hour, short_view, mode_tag,
	]
	_vertical_pill_label.text = "LIVE   |   DAY %d · %02d:00   |   AI NATIONS 3D" % [day, hour]

	var planets: Dictionary = world.get("planets", {})
	var agents: Dictionary = world.get("agents", {})
	var moons: Dictionary = world.get("moons", {})

	# Count claimed moons per planet
	var moon_counts: Dictionary = {}
	for m_var: Variant in moons.values():
		if typeof(m_var) == TYPE_DICTIONARY:
			var owner_id: String = str((m_var as Dictionary).get("claimed_by_planet_id", ""))
			if not owner_id.is_empty():
				moon_counts[owner_id] = int(moon_counts.get(owner_id, 0)) + 1

	# Aggregate citizen approval + leader speech/reasoning per planet
	var approvals: Dictionary = {}
	var speeches: Dictionary = {}
	var reasonings: Dictionary = {}
	for pid: String in PLANET_ORDER:
		var sum_app: float = 0.0
		var cnt: int = 0
		for a_var: Variant in agents.values():
			if typeof(a_var) != TYPE_DICTIONARY:
				continue
			var a: Dictionary = a_var
			if str(a.get("planet_id", "")) != pid:
				continue
			if str(a.get("role", "")) == "leader":
				speeches[pid] = str(a.get("last_speech", ""))
				reasonings[pid] = str(a.get("last_reasoning", ""))
			else:
				cnt += 1
				sum_app += float(a.get("approval", 70.0))
		approvals[pid] = sum_app / float(maxi(1, cnt)) if cnt > 0 else 72.0

	# Update 16:9 Standings & 9:16 Faction Cards
	for pid: String in PLANET_ORDER:
		var p: Dictionary = planets.get(pid, {})
		var cr: int = int(float(p.get("treasury", 0.0)))
		var app: int = int(roundf(float(approvals.get(pid, 72.0))))
		var m_cnt: int = int(moon_counts.get(pid, 0))
		var b_cnt: int = (p.get("buildings", []) as Array).size()
		var is_active: bool = (active_view == pid)
		var accent: Color = SciFiTheme.planet_accent(pid)

		if _standings_rows.has(pid):
			var row: Dictionary = _standings_rows[pid]
			(row["credits"] as Label).text = "%s cr" % _format_int(cr)
			var app_lbl: Label = row["approval"]
			app_lbl.text = "%d%%" % app
			app_lbl.add_theme_color_override(
				"font_color",
				Color("#34D399") if app >= 65 else (Color("#FBBF24") if app >= 42 else Color("#F87171")),
			)
			(row["meta"] as Label).text = "%dM · %dB" % [m_cnt, b_cnt]
			var panel: PanelContainer = row["panel"]
			var sb := StyleBoxFlat.new()
			sb.bg_color = Color(accent.r, accent.g, accent.b, 0.16) if is_active else Color(0, 0, 0, 0)
			sb.border_color = Color(accent.r, accent.g, accent.b, 0.55) if is_active else Color(0, 0, 0, 0)
			sb.set_border_width_all(1 if is_active else 0)
			sb.set_corner_radius_all(6)
			sb.content_margin_left = 6
			sb.content_margin_right = 6
			sb.content_margin_top = 4
			sb.content_margin_bottom = 4
			panel.add_theme_stylebox_override("panel", sb)

		if _vertical_cards.has(pid):
			var vcard: Dictionary = _vertical_cards[pid]
			(vcard["panel"] as PanelContainer).add_theme_stylebox_override(
				"panel", SciFiTheme.faction_card(accent, is_active)
			)
			(vcard["dot"] as ColorRect).visible = is_active
			(vcard["stats"] as Label).text = "%s cr · %d%%" % [_format_int(cr), app]

	# Update Broadcast Card (active planet, or Gemini/most-recent speaker in System view)
	var focus_pid: String = active_view if PLANET_ORDER.has(active_view) else "planet_gemini"
	if not PLANET_ORDER.has(active_view):
		for pid: String in PLANET_ORDER:
			if not str(speeches.get(pid, "")).is_empty():
				focus_pid = pid
				break

	var focus_accent: Color = SciFiTheme.planet_accent(focus_pid)
	var leader_title: String = str(LEADER_TITLES.get(focus_pid, "PLANETARY LEADER"))
	var speech_txt: String = str(speeches.get(focus_pid, "")).strip_edges()
	var reasoning_txt: String = str(reasonings.get(focus_pid, "")).strip_edges()

	if speech_txt.is_empty():
		speech_txt = "Standing by on %s — awaiting next policy directive or crisis." % str(
			planets.get(focus_pid, {}).get("name", focus_pid)
		)
	elif speech_txt != _last_speech_text:
		_last_speech_text = speech_txt
		_broadcast_waveform.trigger_speech_pulse()
		_v_waveform.trigger_speech_pulse()

	_broadcast_card.add_theme_stylebox_override("panel", SciFiTheme.broadcast_card(focus_accent))
	_broadcast_icon_panel.add_theme_stylebox_override(
		"panel", SciFiTheme.event_badge(focus_accent)
	)
	_broadcast_leader_label.text = leader_title
	_broadcast_leader_label.add_theme_color_override("font_color", focus_accent)
	_broadcast_quote_label.text = "\"%s\"" % speech_txt
	_broadcast_waveform.accent_color = focus_accent

	_v_broadcast_card.add_theme_stylebox_override("panel", SciFiTheme.broadcast_card(focus_accent))
	_v_leader_label.text = leader_title
	_v_leader_label.add_theme_color_override("font_color", focus_accent)
	_v_quote_label.text = "\"%s\"" % speech_txt
	_v_waveform.accent_color = focus_accent

	# Update Private Reasoning Drawer
	_reasoning_title.text = "%s — INNER MONOLOGUE" % leader_title
	_reasoning_title.add_theme_color_override("font_color", focus_accent)
	_reasoning_body.text = reasoning_txt if not reasoning_txt.is_empty() else "(No AI turn executed yet — click 'Run AI Turn' to inspect private chain-of-thought.)"

	# Update Bottom Telemetry Ticker
	var daily_spend: float = float(budget.get("daily_spend_usd", 0.0))
	var daily_cap: float = float(budget.get("daily_cap_usd", 0.60))
	var b_mode: String = str(budget.get("mode", "active")).to_upper()
	var calls: int = int(budget.get("calls_today", 0))
	_ticker_label.text = (
		"LIVE AI BUDGET: $%.4f / $%.2f [%s]   ·   CALLS: %d   ·   %s   ·   [B] BROADCAST   [V] 9:16   [A] AUTO-CAM   [H] HIDE HUD"
		% [daily_spend, daily_cap, b_mode, calls, next_turn_label]
	)


func _apply_mode_visibility() -> void:
	_landscape_root.visible = not vertical_mode
	_vertical_root.visible = vertical_mode
	_admin_root.visible = not broadcast_mode
	_reasoning_drawer.visible = (not broadcast_mode) and reasoning_open and (not vertical_mode)

	# Keep Broadcast Card bottom-center in clean Broadcast Mode, bottom-right in Admin Mode (zero overlap at 1280px)
	if _broadcast_wrap != null:
		if broadcast_mode:
			_broadcast_wrap.anchor_left = 0.0
			_broadcast_wrap.anchor_right = 1.0
			_broadcast_wrap.anchor_top = 1.0
			_broadcast_wrap.anchor_bottom = 1.0
			_broadcast_wrap.offset_left = 0.0
			_broadcast_wrap.offset_right = 0.0
			_broadcast_wrap.offset_top = -124.0
			_broadcast_wrap.offset_bottom = -38.0
			_broadcast_card.custom_minimum_size = Vector2(580.0, 74.0)
		else:
			_broadcast_wrap.anchor_left = 1.0
			_broadcast_wrap.anchor_right = 1.0
			_broadcast_wrap.anchor_top = 1.0
			_broadcast_wrap.anchor_bottom = 1.0
			_broadcast_wrap.offset_left = -548.0
			_broadcast_wrap.offset_right = -18.0
			_broadcast_wrap.offset_top = -124.0
			_broadcast_wrap.offset_bottom = -38.0
			_broadcast_card.custom_minimum_size = Vector2(530.0, 74.0)

	if _btn_auto_cam != null:
		_btn_auto_cam.text = "Auto: ON" if auto_director_enabled else "Auto: OFF"
	if _btn_broadcast != null:
		_btn_broadcast.text = "Broadcast [B]"
	if _btn_vertical != null:
		_btn_vertical.text = "16:9 [V]" if vertical_mode else "9:16 [V]"
	if _btn_mind != null:
		_btn_mind.text = "Hide Mind" if reasoning_open else "Mind"


func _build_landscape_hud() -> void:
	_landscape_root = Control.new()
	_make_full_rect(_landscape_root)
	_landscape_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_landscape_root)

	# --- TOP-LEFT: Brand Badge + Standings Card ---
	var tl_vbox := VBoxContainer.new()
	tl_vbox.position = Vector2(18.0, 16.0)
	tl_vbox.custom_minimum_size = Vector2(308.0, 0.0)
	tl_vbox.add_theme_constant_override("separation", 10)
	_landscape_root.add_child(tl_vbox)

	var brand_panel := PanelContainer.new()
	brand_panel.add_theme_stylebox_override(
		"panel", SciFiTheme.glass_panel(Color(0.22, 0.74, 0.97, 0.65), 10, 14, 8)
	)
	tl_vbox.add_child(brand_panel)

	var brand_hbox := HBoxContainer.new()
	brand_hbox.add_theme_constant_override("separation", 10)
	brand_panel.add_child(brand_hbox)

	var emblem := ColorRect.new()
	emblem.custom_minimum_size = Vector2(10.0, 10.0)
	emblem.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	emblem.color = SciFiTheme.COLOR_CYAN
	brand_hbox.add_child(emblem)

	var brand_lbl := Label.new()
	brand_lbl.text = "AI NATIONS 3D"
	brand_lbl.add_theme_font_override("font", SciFiTheme.font_display_bold())
	brand_lbl.add_theme_font_size_override("font_size", 19)
	brand_lbl.add_theme_color_override("font_color", Color("#7DD3FC"))
	brand_hbox.add_child(brand_lbl)

	var standings_panel := PanelContainer.new()
	standings_panel.add_theme_stylebox_override("panel", SciFiTheme.glass_panel())
	tl_vbox.add_child(standings_panel)

	var st_vbox := VBoxContainer.new()
	st_vbox.add_theme_constant_override("separation", 6)
	standings_panel.add_child(st_vbox)

	var st_hdr := Label.new()
	st_hdr.text = "STANDINGS"
	st_hdr.add_theme_font_override("font", SciFiTheme.font_display_bold())
	st_hdr.add_theme_font_size_override("font_size", 13)
	st_hdr.add_theme_color_override("font_color", SciFiTheme.TEXT_MUTED)
	st_vbox.add_child(st_hdr)

	st_vbox.add_child(HSeparator.new())

	for pid: String in PLANET_ORDER:
		var accent: Color = SciFiTheme.planet_accent(pid)
		var row_panel := PanelContainer.new()
		row_panel.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		row_panel.gui_input.connect(_on_standing_row_input.bind(pid))
		st_vbox.add_child(row_panel)

		var row_hb := HBoxContainer.new()
		row_hb.add_theme_constant_override("separation", 8)
		row_panel.add_child(row_hb)

		var dot := ColorRect.new()
		dot.custom_minimum_size = Vector2(9.0, 9.0)
		dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		dot.color = accent
		row_hb.add_child(dot)

		var name_lbl := Label.new()
		name_lbl.text = str(PLANET_SHORT[pid])
		name_lbl.custom_minimum_size = Vector2(76.0, 0.0)
		name_lbl.add_theme_font_override("font", SciFiTheme.font_ui_semi())
		name_lbl.add_theme_font_size_override("font_size", 14)
		row_hb.add_child(name_lbl)

		var cr_lbl := Label.new()
		cr_lbl.text = "1,000 cr"
		cr_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		cr_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		cr_lbl.add_theme_font_override("font", SciFiTheme.font_mono())
		cr_lbl.add_theme_font_size_override("font_size", 13)
		row_hb.add_child(cr_lbl)

		var app_lbl := Label.new()
		app_lbl.text = "72%"
		app_lbl.custom_minimum_size = Vector2(40.0, 0.0)
		app_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		app_lbl.add_theme_font_override("font", SciFiTheme.font_mono())
		app_lbl.add_theme_font_size_override("font_size", 13)
		row_hb.add_child(app_lbl)

		var meta_lbl := Label.new()
		meta_lbl.text = "0M · 7B"
		meta_lbl.custom_minimum_size = Vector2(58.0, 0.0)
		meta_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		meta_lbl.add_theme_font_override("font", SciFiTheme.font_mono())
		meta_lbl.add_theme_font_size_override("font_size", 12)
		meta_lbl.add_theme_color_override("font_color", SciFiTheme.TEXT_MUTED)
		row_hb.add_child(meta_lbl)

		_standings_rows[pid] = {
			"panel": row_panel,
			"credits": cr_lbl,
			"approval": app_lbl,
			"meta": meta_lbl,
		}

	# --- TOP-CENTER: Slim Live Status Pill ---
	var pill_wrap := CenterContainer.new()
	pill_wrap.anchor_left = 0.0
	pill_wrap.anchor_right = 1.0
	pill_wrap.anchor_top = 0.0
	pill_wrap.anchor_bottom = 0.0
	pill_wrap.offset_left = 0.0
	pill_wrap.offset_right = 0.0
	pill_wrap.offset_top = 16.0
	pill_wrap.offset_bottom = 52.0
	pill_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_landscape_root.add_child(pill_wrap)

	var pill := PanelContainer.new()
	pill.add_theme_stylebox_override("panel", SciFiTheme.status_pill())
	pill_wrap.add_child(pill)

	var pill_hb := HBoxContainer.new()
	pill_hb.add_theme_constant_override("separation", 8)
	pill.add_child(pill_hb)

	_live_dot = ColorRect.new()
	_live_dot.custom_minimum_size = Vector2(9.0, 9.0)
	_live_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_live_dot.color = SciFiTheme.COLOR_CRISIS
	pill_hb.add_child(_live_dot)

	_status_pill_label = Label.new()
	_status_pill_label.text = "LIVE   DAY 1 · 08:00   |   SOLAR SYSTEM   |   FREE CAM"
	_status_pill_label.add_theme_font_override("font", SciFiTheme.font_display_semi())
	_status_pill_label.add_theme_font_size_override("font_size", 13)
	pill_hb.add_child(_status_pill_label)

	# --- TOP-RIGHT: Compact Live Event Feed ---
	var feed_panel := PanelContainer.new()
	feed_panel.anchor_left = 1.0
	feed_panel.anchor_right = 1.0
	feed_panel.anchor_top = 0.0
	feed_panel.anchor_bottom = 0.0
	feed_panel.offset_left = -362.0
	feed_panel.offset_top = 16.0
	feed_panel.offset_right = -18.0
	feed_panel.offset_bottom = 196.0
	feed_panel.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	feed_panel.add_theme_stylebox_override("panel", SciFiTheme.glass_panel())
	_landscape_root.add_child(feed_panel)

	var feed_outer := VBoxContainer.new()
	feed_outer.add_theme_constant_override("separation", 6)
	feed_panel.add_child(feed_outer)

	var feed_hdr := Label.new()
	feed_hdr.text = "LIVE FEED"
	feed_hdr.add_theme_font_override("font", SciFiTheme.font_display_bold())
	feed_hdr.add_theme_font_size_override("font_size", 13)
	feed_hdr.add_theme_color_override("font_color", SciFiTheme.TEXT_MUTED)
	feed_outer.add_child(feed_hdr)
	feed_outer.add_child(HSeparator.new())

	_feed_vbox = VBoxContainer.new()
	_feed_vbox.add_theme_constant_override("separation", 6)
	feed_outer.add_child(_feed_vbox)

	# --- BOTTOM-CENTER (Broadcast) / BOTTOM-RIGHT (Admin): Leader Broadcast Card ---
	_broadcast_wrap = CenterContainer.new()
	_broadcast_wrap.set_anchors_preset(Control.PRESET_BOTTOM_WIDE)
	_broadcast_wrap.offset_top = -124.0
	_broadcast_wrap.offset_bottom = -38.0
	_broadcast_wrap.grow_horizontal = Control.GROW_DIRECTION_BEGIN
	_broadcast_wrap.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_broadcast_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_landscape_root.add_child(_broadcast_wrap)

	_broadcast_card = PanelContainer.new()
	_broadcast_card.custom_minimum_size = Vector2(560.0, 74.0)
	_broadcast_card.add_theme_stylebox_override("panel", SciFiTheme.broadcast_card(SciFiTheme.COLOR_GEMINI))
	_broadcast_wrap.add_child(_broadcast_card)

	var bc_hb := HBoxContainer.new()
	bc_hb.add_theme_constant_override("separation", 14)
	_broadcast_card.add_child(bc_hb)

	_broadcast_icon_panel = PanelContainer.new()
	_broadcast_icon_panel.custom_minimum_size = Vector2(40.0, 40.0)
	_broadcast_icon_panel.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_broadcast_icon_panel.add_theme_stylebox_override("panel", SciFiTheme.event_badge(SciFiTheme.COLOR_GEMINI))
	bc_hb.add_child(_broadcast_icon_panel)

	var ai_glyph := Label.new()
	ai_glyph.text = "AI"
	ai_glyph.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	ai_glyph.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	ai_glyph.add_theme_font_override("font", SciFiTheme.font_display_bold())
	ai_glyph.add_theme_font_size_override("font_size", 15)
	_broadcast_icon_panel.add_child(ai_glyph)

	var bc_text_vb := VBoxContainer.new()
	bc_text_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	bc_text_vb.add_theme_constant_override("separation", 3)
	bc_hb.add_child(bc_text_vb)

	_broadcast_leader_label = Label.new()
	_broadcast_leader_label.text = "ARCHON GEMINI"
	_broadcast_leader_label.add_theme_font_override("font", SciFiTheme.font_display_bold())
	_broadcast_leader_label.add_theme_font_size_override("font_size", 15)
	_broadcast_leader_label.add_theme_color_override("font_color", SciFiTheme.COLOR_GEMINI)
	bc_text_vb.add_child(_broadcast_leader_label)

	_broadcast_quote_label = Label.new()
	_broadcast_quote_label.text = "\"Standing by for live policy directive.\""
	_broadcast_quote_label.custom_minimum_size = Vector2(340.0, 0.0)
	_broadcast_quote_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_broadcast_quote_label.max_lines_visible = 2
	_broadcast_quote_label.add_theme_font_override("font", SciFiTheme.font_ui_medium())
	_broadcast_quote_label.add_theme_font_size_override("font_size", 14)
	bc_text_vb.add_child(_broadcast_quote_label)

	_broadcast_waveform = WaveformWidget.new()
	_broadcast_waveform.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	bc_hb.add_child(_broadcast_waveform)

	# --- VERY BOTTOM: Slim Telemetry Ticker ---
	var ticker := PanelContainer.new()
	ticker.anchor_left = 0.0
	ticker.anchor_right = 1.0
	ticker.anchor_top = 1.0
	ticker.anchor_bottom = 1.0
	ticker.offset_left = 0.0
	ticker.offset_right = 0.0
	ticker.offset_top = -30.0
	ticker.offset_bottom = 0.0
	ticker.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ticker.add_theme_stylebox_override("panel", SciFiTheme.ticker_bar())
	_landscape_root.add_child(ticker)

	_ticker_label = Label.new()
	_ticker_label.text = "LIVE AI BUDGET: $0.0000 / $0.60 [ACTIVE]   ·   [B] BROADCAST   [V] 9:16   [A] AUTO-CAM   [H] HIDE HUD"
	_ticker_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_ticker_label.add_theme_font_override("font", SciFiTheme.font_mono())
	_ticker_label.add_theme_font_size_override("font_size", 11)
	_ticker_label.add_theme_color_override("font_color", SciFiTheme.TEXT_MUTED)
	ticker.add_child(_ticker_label)


func _build_vertical_hud() -> void:
	_vertical_root = Control.new()
	_make_full_rect(_vertical_root)
	_vertical_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vertical_root.visible = false
	add_child(_vertical_root)

	_vertical_frame = Control.new()
	_make_full_rect(_vertical_frame)
	_vertical_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vertical_root.add_child(_vertical_frame)

	# Subtle 9:16 crop outline when previewing on a landscape screen
	var frame_border := Panel.new()
	_make_full_rect(frame_border)
	frame_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var f_sb := StyleBoxFlat.new()
	f_sb.bg_color = Color(0, 0, 0, 0)
	f_sb.border_color = Color(0.32, 0.56, 0.80, 0.28)
	f_sb.set_border_width_all(1)
	frame_border.add_theme_stylebox_override("panel", f_sb)
	_vertical_frame.add_child(frame_border)

	# Top Header: Live Pill + 3 Side-by-Side Faction Cards
	var top_vb := VBoxContainer.new()
	top_vb.anchor_left = 0.0
	top_vb.anchor_right = 1.0
	top_vb.anchor_top = 0.0
	top_vb.anchor_bottom = 0.0
	top_vb.offset_left = 14.0
	top_vb.offset_top = 18.0
	top_vb.offset_right = -14.0
	top_vb.offset_bottom = 128.0
	top_vb.add_theme_constant_override("separation", 10)
	_vertical_frame.add_child(top_vb)

	var v_pill_center := CenterContainer.new()
	top_vb.add_child(v_pill_center)
	var v_pill := PanelContainer.new()
	v_pill.add_theme_stylebox_override("panel", SciFiTheme.status_pill())
	v_pill_center.add_child(v_pill)

	var v_pill_hb := HBoxContainer.new()
	v_pill_hb.add_theme_constant_override("separation", 8)
	v_pill.add_child(v_pill_hb)

	_v_live_dot = ColorRect.new()
	_v_live_dot.custom_minimum_size = Vector2(9.0, 9.0)
	_v_live_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	_v_live_dot.color = SciFiTheme.COLOR_CRISIS
	v_pill_hb.add_child(_v_live_dot)

	_vertical_pill_label = Label.new()
	_vertical_pill_label.text = "LIVE   |   DAY 1   |   AI NATIONS 3D"
	_vertical_pill_label.add_theme_font_override("font", SciFiTheme.font_display_semi())
	_vertical_pill_label.add_theme_font_size_override("font_size", 15)
	v_pill_hb.add_child(_vertical_pill_label)

	var cards_hb := HBoxContainer.new()
	cards_hb.add_theme_constant_override("separation", 10)
	top_vb.add_child(cards_hb)

	for pid: String in PLANET_ORDER:
		var accent: Color = SciFiTheme.planet_accent(pid)
		var card := PanelContainer.new()
		card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		card.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
		card.gui_input.connect(_on_standing_row_input.bind(pid))
		card.add_theme_stylebox_override("panel", SciFiTheme.faction_card(accent, false))
		cards_hb.add_child(card)

		var cvb := VBoxContainer.new()
		cvb.add_theme_constant_override("separation", 4)
		card.add_child(cvb)

		var top_row := HBoxContainer.new()
		cvb.add_child(top_row)

		var title := Label.new()
		title.text = str(PLANET_SHORT[pid]).to_upper()
		title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		title.add_theme_font_override("font", SciFiTheme.font_display_bold())
		title.add_theme_font_size_override("font_size", 15)
		title.add_theme_color_override("font_color", accent.lightened(0.22))
		top_row.add_child(title)

		var active_dot := ColorRect.new()
		active_dot.custom_minimum_size = Vector2(9.0, 9.0)
		active_dot.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		active_dot.color = accent
		active_dot.visible = false
		top_row.add_child(active_dot)

		var stats := Label.new()
		stats.text = "1,000 cr · 72%"
		stats.add_theme_font_override("font", SciFiTheme.font_mono())
		stats.add_theme_font_size_override("font_size", 13)
		cvb.add_child(stats)

		_vertical_cards[pid] = {"panel": card, "dot": active_dot, "stats": stats}

	# Lower-Middle: Leader Broadcast Card + Chat Poll Bar (positioned proportionally above bottom safe zone)
	_v_low_vb = VBoxContainer.new()
	_v_low_vb.anchor_left = 0.0
	_v_low_vb.anchor_right = 1.0
	_v_low_vb.anchor_top = 1.0
	_v_low_vb.anchor_bottom = 1.0
	_v_low_vb.offset_left = 14.0
	_v_low_vb.offset_right = -34.0
	_v_low_vb.offset_top = -255.0
	_v_low_vb.offset_bottom = -82.0
	_v_low_vb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_v_low_vb.add_theme_constant_override("separation", 8)
	_vertical_frame.add_child(_v_low_vb)

	_v_broadcast_card = PanelContainer.new()
	_v_broadcast_card.add_theme_stylebox_override("panel", SciFiTheme.broadcast_card(SciFiTheme.COLOR_GEMINI))
	_v_low_vb.add_child(_v_broadcast_card)

	var vbc_vb := VBoxContainer.new()
	vbc_vb.add_theme_constant_override("separation", 5)
	_v_broadcast_card.add_child(vbc_vb)

	var vbc_hdr := HBoxContainer.new()
	vbc_vb.add_child(vbc_hdr)

	_v_leader_label = Label.new()
	_v_leader_label.text = "ARCHON GEMINI"
	_v_leader_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_v_leader_label.add_theme_font_override("font", SciFiTheme.font_display_bold())
	_v_leader_label.add_theme_font_size_override("font_size", 17)
	_v_leader_label.add_theme_color_override("font_color", SciFiTheme.COLOR_GEMINI.lightened(0.2))
	vbc_hdr.add_child(_v_leader_label)

	_v_waveform = WaveformWidget.new()
	_v_waveform.custom_minimum_size = Vector2(64.0, 24.0)
	vbc_hdr.add_child(_v_waveform)

	_v_quote_label = Label.new()
	_v_quote_label.text = "\"Standing by for live policy directive.\""
	_v_quote_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_v_quote_label.max_lines_visible = 3
	_v_quote_label.add_theme_font_override("font", SciFiTheme.font_ui_medium())
	_v_quote_label.add_theme_font_size_override("font_size", 15)
	vbc_vb.add_child(_v_quote_label)

	# Chat Poll Preview Card (ready for Milestone 9 live chat voting)
	var poll_card := PanelContainer.new()
	poll_card.add_theme_stylebox_override("panel", SciFiTheme.glass_panel(SciFiTheme.BORDER_DEFAULT, 10, 12, 8))
	_v_low_vb.add_child(poll_card)

	var poll_vb := VBoxContainer.new()
	poll_vb.add_theme_constant_override("separation", 6)
	poll_card.add_child(poll_vb)

	_v_poll_timer_label = Label.new()
	_v_poll_timer_label.text = "CHAT POLL · LIVE VOTING PREVIEW"
	_v_poll_timer_label.add_theme_font_override("font", SciFiTheme.font_display_semi())
	_v_poll_timer_label.add_theme_font_size_override("font_size", 12)
	_v_poll_timer_label.add_theme_color_override("font_color", SciFiTheme.TEXT_MUTED)
	poll_vb.add_child(_v_poll_timer_label)

	var poll_hb := HBoxContainer.new()
	poll_hb.add_theme_constant_override("separation", 6)
	poll_vb.add_child(poll_hb)

	var poll_opts := [
		["!1 Solar Flare", "46%", SciFiTheme.COLOR_MOON],
		["!2 Ore Meteor", "34%", SciFiTheme.COLOR_CYAN],
		["!3 Revolt", "20%", Color("#EC4899")],
	]
	for opt: Array in poll_opts:
		var p_box := PanelContainer.new()
		p_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		p_box.add_theme_stylebox_override("panel", SciFiTheme.poll_bar_bg(opt[2] as Color))
		poll_hb.add_child(p_box)

		var p_lbl := Label.new()
		p_lbl.text = "%s %s" % [str(opt[0]), str(opt[1])]
		p_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		p_lbl.add_theme_font_override("font", SciFiTheme.font_ui_semi())
		p_lbl.add_theme_font_size_override("font_size", 11)
		p_box.add_child(p_lbl)
		_v_poll_bars.append(p_lbl)


func _layout_vertical_frame() -> void:
	if _vertical_frame == null:
		return
	var vp: Vector2 = get_viewport().get_visible_rect().size
	if vp.y <= 1.0:
		return
	var safe_bottom: float = clampf(vp.y * 0.11, 68.0, 180.0)
	if _v_low_vb != null:
		_v_low_vb.offset_bottom = -safe_bottom
		_v_low_vb.offset_top = -(safe_bottom + 210.0)
	if vp.x <= vp.y * 0.65:
		# Native portrait canvas (TikTok / mobile): fill 100% edge-to-edge
		_make_full_rect(_vertical_frame)
	else:
		# Landscape desktop preview: center a clean 9:16 vertical crop frame
		var target_w: float = minf(vp.x, vp.y * 9.0 / 16.0)
		var half_w: float = target_w * 0.5
		_vertical_frame.anchor_left = 0.5
		_vertical_frame.anchor_right = 0.5
		_vertical_frame.anchor_top = 0.0
		_vertical_frame.anchor_bottom = 1.0
		_vertical_frame.offset_left = -half_w
		_vertical_frame.offset_right = half_w
		_vertical_frame.offset_top = 0.0
		_vertical_frame.offset_bottom = 0.0


func _build_admin_overlay() -> void:
	_admin_root = Control.new()
	_make_full_rect(_admin_root)
	_admin_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_admin_root)

	# Collapsible Leader Private Reasoning Drawer (left side below Standings)
	_reasoning_drawer = PanelContainer.new()
	_reasoning_drawer.position = Vector2(18.0, 250.0)
	_reasoning_drawer.custom_minimum_size = Vector2(308.0, 0.0)
	_reasoning_drawer.size = Vector2(308.0, 240.0)
	_reasoning_drawer.add_theme_stylebox_override("panel", SciFiTheme.glass_panel())
	_reasoning_drawer.visible = false
	_admin_root.add_child(_reasoning_drawer)

	var r_vb := VBoxContainer.new()
	r_vb.add_theme_constant_override("separation", 6)
	_reasoning_drawer.add_child(r_vb)

	_reasoning_title = Label.new()
	_reasoning_title.text = "LEADER INNER MONOLOGUE"
	_reasoning_title.add_theme_font_override("font", SciFiTheme.font_display_bold())
	_reasoning_title.add_theme_font_size_override("font_size", 12)
	r_vb.add_child(_reasoning_title)
	r_vb.add_child(HSeparator.new())

	_reasoning_body = Label.new()
	_reasoning_body.custom_minimum_size = Vector2(278.0, 0.0)
	_reasoning_body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_reasoning_body.add_theme_font_override("font", SciFiTheme.font_ui_medium())
	_reasoning_body.add_theme_font_size_override("font_size", 12)
	_reasoning_body.add_theme_color_override("font_color", SciFiTheme.TEXT_PRIMARY)
	r_vb.add_child(_reasoning_body)

	# Sleek Bottom-Left Control Bar (two compact rows above the bottom ticker)
	var ctrl_vb := VBoxContainer.new()
	ctrl_vb.anchor_left = 0.0
	ctrl_vb.anchor_right = 0.0
	ctrl_vb.anchor_top = 1.0
	ctrl_vb.anchor_bottom = 1.0
	ctrl_vb.offset_left = 18.0
	ctrl_vb.offset_right = 680.0
	ctrl_vb.offset_top = -126.0
	ctrl_vb.offset_bottom = -38.0
	ctrl_vb.grow_vertical = Control.GROW_DIRECTION_BEGIN
	ctrl_vb.add_theme_constant_override("separation", 6)
	_admin_root.add_child(ctrl_vb)

	_feedback_label = Label.new()
	_feedback_label.text = "Interactive Mode — Right-drag orbit | Scroll zoom | [B] Clean Broadcast"
	_feedback_label.add_theme_font_override("font", SciFiTheme.font_mono())
	_feedback_label.add_theme_font_size_override("font_size", 11)
	_feedback_label.add_theme_color_override("font_color", Color("#93C5FD"))
	ctrl_vb.add_child(_feedback_label)

	var nav_hb := HBoxContainer.new()
	nav_hb.add_theme_constant_override("separation", 6)
	ctrl_vb.add_child(nav_hb)

	var nav_items := [
		["system", "[0] System"],
		["planet_claude", "[1] Claude"],
		["planet_chatgpt", "[2] ChatGPT"],
		["planet_gemini", "[3] Gemini"],
		["moon_selene", "[4] Selene"],
		["moon_kestrel", "[5] Kestrel"],
	]
	for item: Array in nav_items:
		var btn := Button.new()
		btn.text = str(item[1])
		btn.pressed.connect(func() -> void: view_requested.emit(str(item[0])))
		nav_hb.add_child(btn)

	var act_hb := HBoxContainer.new()
	act_hb.add_theme_constant_override("separation", 6)
	ctrl_vb.add_child(act_hb)

	var btn_step := Button.new()
	btn_step.text = "Step +4h"
	btn_step.pressed.connect(func() -> void: step_requested.emit())
	act_hb.add_child(btn_step)

	var btn_turn := Button.new()
	btn_turn.text = "Run AI Turn"
	btn_turn.add_theme_stylebox_override("normal", SciFiTheme.sci_fi_button(false, false, SciFiTheme.COLOR_GEMINI))
	btn_turn.pressed.connect(func() -> void: leader_turn_requested.emit())
	act_hb.add_child(btn_turn)

	var btn_fam := Button.new()
	btn_fam.text = "Famine"
	btn_fam.add_theme_stylebox_override("normal", SciFiTheme.sci_fi_button(false, false, SciFiTheme.COLOR_CRISIS))
	btn_fam.pressed.connect(func() -> void: crisis_requested.emit("famine"))
	act_hb.add_child(btn_fam)

	var btn_rev := Button.new()
	btn_rev.text = "Revolt"
	btn_rev.add_theme_stylebox_override("normal", SciFiTheme.sci_fi_button(false, false, SciFiTheme.COLOR_MOON))
	btn_rev.pressed.connect(func() -> void: crisis_requested.emit("revolt"))
	act_hb.add_child(btn_rev)

	_btn_mind = Button.new()
	_btn_mind.text = "Leader Mind"
	_btn_mind.pressed.connect(func() -> void:
		reasoning_open = not reasoning_open
		_apply_mode_visibility()
	)
	act_hb.add_child(_btn_mind)

	_btn_auto_cam = Button.new()
	_btn_auto_cam.text = "Auto: OFF"
	_btn_auto_cam.pressed.connect(func() -> void:
		auto_director_enabled = not auto_director_enabled
		_apply_mode_visibility()
		auto_director_toggled.emit(auto_director_enabled)
	)
	act_hb.add_child(_btn_auto_cam)

	_btn_auto_sim = Button.new()
	_btn_auto_sim.text = "Auto-Sim: OFF"
	_btn_auto_sim.add_theme_stylebox_override("normal", SciFiTheme.sci_fi_button(false, false, SciFiTheme.COLOR_TREATY))
	_btn_auto_sim.pressed.connect(func() -> void:
		auto_sim_toggled.emit(not auto_sim_running)
	)
	act_hb.add_child(_btn_auto_sim)

	_btn_broadcast = Button.new()
	_btn_broadcast.text = "Broadcast [B]"
	_btn_broadcast.pressed.connect(func() -> void:
		broadcast_mode = not broadcast_mode
		_apply_mode_visibility()
		broadcast_toggled.emit(broadcast_mode)
	)
	act_hb.add_child(_btn_broadcast)

	_btn_vertical = Button.new()
	_btn_vertical.text = "9:16 [V]"
	_btn_vertical.pressed.connect(func() -> void:
		vertical_mode = not vertical_mode
		_apply_mode_visibility()
		vertical_toggled.emit(vertical_mode)
	)
	act_hb.add_child(_btn_vertical)


func _render_feed() -> void:
	for child: Node in _feed_vbox.get_children():
		child.queue_free()

	for entry: Dictionary in _feed_entries:
		var hb := HBoxContainer.new()
		hb.add_theme_constant_override("separation", 8)
		_feed_vbox.add_child(hb)

		var tag_str: String = str(entry.get("tag", "INFO"))
		var tag_col: Color = _tag_color(tag_str)

		var badge := PanelContainer.new()
		badge.custom_minimum_size = Vector2(58.0, 0.0)
		badge.add_theme_stylebox_override("panel", SciFiTheme.event_badge(tag_col))
		hb.add_child(badge)

		var tag_lbl := Label.new()
		tag_lbl.text = tag_str
		tag_lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		tag_lbl.add_theme_font_override("font", SciFiTheme.font_display_bold())
		tag_lbl.add_theme_font_size_override("font_size", 10)
		tag_lbl.add_theme_color_override("font_color", tag_col.lightened(0.25))
		badge.add_child(tag_lbl)

		var msg_lbl := Label.new()
		msg_lbl.text = str(entry.get("text", ""))
		msg_lbl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		msg_lbl.clip_text = true
		msg_lbl.add_theme_font_override("font", SciFiTheme.font_ui_medium())
		msg_lbl.add_theme_font_size_override("font_size", 12)
		hb.add_child(msg_lbl)


func _tag_color(tag: String) -> Color:
	match tag:
		"CRISIS":
			return SciFiTheme.COLOR_CRISIS
		"BUILD":
			return SciFiTheme.COLOR_BUILD
		"MOON":
			return SciFiTheme.COLOR_MOON
		"TREATY":
			return SciFiTheme.COLOR_TREATY
		"SPEECH":
			return SciFiTheme.COLOR_SPEECH
		_:
			return SciFiTheme.COLOR_CYAN


func _on_standing_row_input(event: InputEvent, pid: String) -> void:
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_LEFT and mb.pressed:
			view_requested.emit(pid)


func _format_int(val: int) -> String:
	var s: String = str(abs(val))
	var out: String = ""
	var count: int = 0
	for i: int in range(s.length() - 1, -1, -1):
		if count > 0 and count % 3 == 0:
			out = "," + out
		out = s[i] + out
		count += 1
	return ("-" + out) if val < 0 else out
