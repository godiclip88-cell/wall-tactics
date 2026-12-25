# ModesScreen — game mode selection before a match (v0.6.1 redesign).
#
# One page decides EVERYTHING (the directive's flow: menu -> Play -> mode ->
# opponent -> difficulty -> Start), so there is no second modal step where a
# match could silently die:
#   1) three board-mode cards — Classic / Corner / Center (exactly one is
#      selected), each with icon, description, difference-from-classic note
#      and a clear selected state;
#   2) two independent feature TICKS (on/off checkboxes) — Preplaced Walls
#      and Wall Breaker. v0.6.1 directive: the three board modes stay a
#      single choice and the ticks are NO LONGER separate modes — each tick
#      that is turned on runs INSIDE the selected board mode (e.g. the
#      Wall Breaker tick applies on a Corner or Center board too);
#   3) opponent chips (vs computer / two players);
#   4) difficulty chips Easy / Normal / Hard — only when fighting the
#      computer (hidden for a two-player hot-seat match);
#   5) the seed field (visible whenever the Preplaced tick is on, any mode);
#   6) a big Start button FIXED at the bottom of the page (outside the
#      scroll area — always visible and tappable on a phone).
# The emitted options drive the real engine: start_requested -> MainController
# -> GameManager.start_match -> QuoridorRules.create_game, so the match really
# runs with the chosen board mode + the enabled feature ticks (the engine
# already supports every combination: board_mode, preplaced, hammer).
class_name ModesScreen
extends Control

signal back_requested
signal start_requested(options: Dictionary)

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")
const Rules := preload("res://scripts/game/QuoridorRules.gd")

# UI-level board modes -> engine options. The three board modes of the
# directive (one of them must be selected; ticks combine on top of it).
const MODE_SPECS := [
        {"id": "classic", "icon": W.Icon.GRID, "name": "gmode_classic",
                "desc": "gmode_classic_desc", "diff": "gmode_classic_diff"},
        {"id": "corner", "icon": W.Icon.STAR, "name": "gmode_corner",
                "desc": "gmode_corner_desc", "diff": "gmode_corner_diff"},
        {"id": "center", "icon": W.Icon.PAWN, "name": "gmode_center",
                "desc": "gmode_center_desc", "diff": "gmode_center_diff"},
]

# Optional feature ticks — independent on/off switches that combine with ANY
# board mode above. Their ids map to the emitted option keys below.
const FEATURE_SPECS := [
        {"id": "preplaced", "icon": W.Icon.WALL, "name": "gmode_preplaced",
                "desc": "gmode_preplaced_desc"},
        {"id": "breaker", "icon": W.Icon.HAMMER, "name": "gmode_breaker",
                "desc": "gmode_breaker_desc"},
]

var selected_mode := "classic"
var preplaced_on := false  # feature tick: black system walls on start
var breaker_on := false    # feature tick: Wall Breaker hammer per player
var opponent := "ai"        # "ai" / "local"
var difficulty := "medium"  # "easy" / "medium" (shown as Normal) / "hard"

var _cards := {}            # board mode id -> PanelContainer
var _toggle_cards := {}     # feature id -> PanelContainer
var _chip_ai: Button
var _chip_local: Button
var _diff_chips := {}       # difficulty -> Button
var _diff_row: VBoxContainer
var _seed_edit: LineEdit
var _seed_msg: Label
var _seed_box: VBoxContainer


func _ready() -> void:
        theme = TB.shared()
        _build()
        var l := get_node_or_null("/root/L")
        if l != null and l.has_signal("locale_changed"):
                l.locale_changed.connect(func(_locale: String) -> void: call_deferred("_build"))


func _build() -> void:
        for child in get_children():
                child.queue_free()

        var margin := MarginContainer.new()
        margin.set_anchors_preset(Control.PRESET_FULL_RECT)
        margin.add_theme_constant_override("margin_left", 24)
        margin.add_theme_constant_override("margin_right", 24)
        margin.add_theme_constant_override("margin_top", 16)
        margin.add_theme_constant_override("margin_bottom", 18)
        add_child(margin)

        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 10)
        margin.add_child(vb)

        # ---- header
        var head := HBoxContainer.new()
        head.add_theme_constant_override("separation", 12)
        vb.add_child(head)
        var back := W.icon_button(W.Icon.BACK, 52)
        back.pressed.connect(func() -> void: back_requested.emit())
        head.add_child(back)
        var title := W.label(_loc("modes_title"), "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        head.add_child(title)

        # ---- scrollable content (cards + ticks + options)
        var scroll := ScrollContainer.new()
        scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
        scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        vb.add_child(scroll)

        var content := VBoxContainer.new()
        content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        content.add_theme_constant_override("separation", 10)
        scroll.add_child(content)

        # ---- the three board-mode cards (one of three)
        content.add_child(W.label(_loc("modes_board_title"), "Caption",
                HORIZONTAL_ALIGNMENT_LEFT))
        for spec in MODE_SPECS:
                content.add_child(_mode_card(spec))
                _cards[str(spec["id"])] = content.get_child(content.get_child_count() - 1)
        _apply_card_selection()

        content.add_child(W.spacer(true, 4))

        # ---- the two feature ticks (independent, combinable with any mode)
        content.add_child(W.label(_loc("modes_features_title"), "Caption",
                HORIZONTAL_ALIGNMENT_LEFT))
        for spec in FEATURE_SPECS:
                content.add_child(_toggle_card(spec))
                _toggle_cards[str(spec["id"])] = content.get_child(content.get_child_count() - 1)
        _apply_feature_state()

        content.add_child(W.spacer(true, 4))

        # ---- opponent chips
        content.add_child(W.label(_loc("opponent_title"), "Caption", HORIZONTAL_ALIGNMENT_LEFT))
        var opp_row := HBoxContainer.new()
        opp_row.add_theme_constant_override("separation", 10)
        content.add_child(opp_row)
        _chip_ai = _chip(_loc("menu_play_ai"))
        _chip_local = _chip(_loc("menu_two_players"))
        opp_row.add_child(_chip_ai)
        opp_row.add_child(_chip_local)
        _chip_ai.pressed.connect(func() -> void:
                opponent = "ai"
                _refresh_chips())
        _chip_local.pressed.connect(func() -> void:
                opponent = "local"
                _refresh_chips())

        # ---- difficulty chips (vs computer only; hidden for two players)
        _diff_row = VBoxContainer.new()
        _diff_row.add_theme_constant_override("separation", 6)
        content.add_child(_diff_row)
        _diff_row.add_child(W.label(_loc("difficulty_title"), "Caption", HORIZONTAL_ALIGNMENT_LEFT))
        var diff_grid := HBoxContainer.new()
        diff_grid.add_theme_constant_override("separation", 10)
        _diff_row.add_child(diff_grid)
        var diff_specs := [
                ["easy", "difficulty_easy"],
                ["medium", "difficulty_normal"],
                ["hard", "difficulty_hard"],
        ]
        for spec in diff_specs:
                var chip := _chip(_loc(str(spec[1])))
                chip.pressed.connect(func() -> void:
                        difficulty = str(spec[0])
                        _refresh_chips())
                diff_grid.add_child(chip)
                _diff_chips[str(spec[0])] = chip

        # ---- seed input (relevant whenever the Preplaced tick is ON — any
        # board mode; the generator is mode-aware and keeps both paths open)
        var seed_box := VBoxContainer.new()
        seed_box.add_theme_constant_override("separation", 4)
        content.add_child(seed_box)
        _seed_box = seed_box
        var seed_title := W.label(_loc("opt_seed") + " — " + _loc("opt_seed_sub"), "Caption",
                HORIZONTAL_ALIGNMENT_LEFT)
        seed_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        seed_box.add_child(seed_title)
        _seed_edit = LineEdit.new()
        _seed_edit.placeholder_text = _loc("opt_seed_hint")
        _seed_edit.custom_minimum_size = Vector2(0, 52)
        _seed_edit.max_length = 4
        _seed_edit.clear_button_enabled = true
        seed_box.add_child(_seed_edit)
        _seed_msg = W.label("", "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        _seed_msg.add_theme_color_override("font_color", TB.COL_DANGER)
        seed_box.add_child(_seed_msg)

        # ---- rules note for the special board modes
        var note := W.label(_loc("gmode_corner_win") + " • " + _loc("gmode_center_win"), "Caption",
                HORIZONTAL_ALIGNMENT_LEFT)
        note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        content.add_child(note)

        # ---- Start button: FIXED at the bottom, OUTSIDE the scroll — always
        # visible and tappable, one decisive touch starts the real match.
        var start := W.button(_loc("modes_start"), "BtnPrimary")
        start.custom_minimum_size = Vector2(0, 64)
        start.pressed.connect(_on_start_pressed)
        vb.add_child(start)

        _refresh_chips()


func _mode_card(spec: Dictionary) -> PanelContainer:
        var panel := PanelContainer.new()
        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 4)
        panel.add_child(vb)

        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        vb.add_child(row)
        var glyph := W.IconGlyph.new(spec["icon"], TB.COL_PURPLE)
        glyph.custom_minimum_size = Vector2(30, 30)
        row.add_child(glyph)
        var name_label := W.label(_loc(str(spec["name"])), "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(name_label)
        # Clear selected-state badge (upgraded together with the border glow).
        var state_lbl := W.label("", "Caption")
        state_lbl.name = "CardState"
        row.add_child(state_lbl)

        var desc := W.label(_loc(str(spec["desc"])), "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        vb.add_child(desc)

        var diff := W.label(_loc("menu_classic_sub") + " → " + _loc(str(spec["diff"])), "Caption",
                HORIZONTAL_ALIGNMENT_LEFT)
        diff.add_theme_color_override("font_color", TB.COL_GOLD)
        diff.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        vb.add_child(diff)

        panel.set_meta("mode_id", str(spec["id"]))
        panel.gui_input.connect(func(event: InputEvent) -> void:
                if event is InputEventMouseButton and event.pressed \
                                and event.button_index == MOUSE_BUTTON_LEFT:
                        selected_mode = str(panel.get_meta("mode_id"))
                        _apply_card_selection()
                        AudioManager.play("select"))
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        return panel


func _toggle_card(spec: Dictionary) -> PanelContainer:
        var panel := PanelContainer.new()
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        panel.add_child(row)

        var glyph := W.IconGlyph.new(spec["icon"], TB.COL_GOLD)
        glyph.custom_minimum_size = Vector2(30, 30)
        row.add_child(glyph)

        var texts := VBoxContainer.new()
        texts.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        texts.add_theme_constant_override("separation", 2)
        row.add_child(texts)
        var name_label := W.label(_loc(str(spec["name"])), "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        texts.add_child(name_label)
        var desc := W.label(_loc(str(spec["desc"])), "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        desc.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        texts.add_child(desc)
        var combines := W.label(_loc("modes_toggle_combines"), "Caption",
                HORIZONTAL_ALIGNMENT_LEFT)
        combines.add_theme_color_override("font_color", TB.COL_GOLD)
        combines.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        texts.add_child(combines)

        var right := VBoxContainer.new()
        right.alignment = BoxContainer.ALIGNMENT_CENTER
        right.add_theme_constant_override("separation", 2)
        row.add_child(right)
        var check := CheckTick.new()
        check.name = "FeatureCheck"
        check.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        right.add_child(check)
        var state_lbl := W.label("", "Caption")
        state_lbl.name = "FeatureState"
        right.add_child(state_lbl)

        panel.set_meta("feature_id", str(spec["id"]))
        panel.gui_input.connect(func(event: InputEvent) -> void:
                if event is InputEventMouseButton and event.pressed \
                                and event.button_index == MOUSE_BUTTON_LEFT:
                        _flip_feature(str(panel.get_meta("feature_id")))
                        AudioManager.play("select"))
        panel.mouse_filter = Control.MOUSE_FILTER_STOP
        return panel


## Vector-drawn on/off checkbox (the "تیک خاموش روشن" of the directive): an
## empty rounded square when OFF, a filled accent square with a white tick
## when ON. Pure _draw() — no binary assets, consistent with the theme.
class CheckTick:
        extends Control

        var checked := false:
                set(value):
                        checked = value
                        queue_redraw()

        func _init() -> void:
                custom_minimum_size = Vector2(30, 30)
                mouse_filter = Control.MOUSE_FILTER_IGNORE

        func _draw() -> void:
                var u: float = minf(size.x, size.y)
                var c := Vector2(size.x, size.y) * 0.5
                var top_left := c - Vector2(u, u) * 0.5
                if checked:
                        draw_rect(Rect2(top_left, Vector2(u, u)), TB.COL_PRIMARY)
                        draw_polyline(PackedVector2Array([
                                top_left + Vector2(u * 0.24, u * 0.52),
                                top_left + Vector2(u * 0.42, u * 0.70),
                                top_left + Vector2(u * 0.78, u * 0.30),
                        ]), Color.WHITE, maxf(2.0, u * 0.12), true)
                else:
                        draw_rect(Rect2(top_left, Vector2(u, u)), Color(1, 1, 1, 0.10))
                        draw_rect(Rect2(top_left, Vector2(u, u)), Color(1, 1, 1, 0.45), false, 2.0)


func _flip_feature(fid: String) -> void:
        if fid == "preplaced":
                preplaced_on = not preplaced_on
        elif fid == "breaker":
                breaker_on = not breaker_on
        _apply_feature_state()
        _refresh_chips()


func _feature_on(fid: String) -> bool:
        return preplaced_on if fid == "preplaced" else breaker_on


func _apply_card_selection() -> void:
        for mode_id in _cards.keys():
                var panel: PanelContainer = _cards[mode_id]
                var selected: bool = mode_id == selected_mode
                panel.add_theme_stylebox_override("panel", _card_style(selected))
                var state_lbl: Label = panel.find_child("CardState", true, false)
                if state_lbl != null:
                        state_lbl.text = _loc("card_selected") if selected else ""
                        if selected:
                                state_lbl.add_theme_color_override("font_color", TB.COL_PRIMARY)


func _apply_feature_state() -> void:
        for fid in _toggle_cards.keys():
                var panel: PanelContainer = _toggle_cards[fid]
                var on: bool = _feature_on(fid)
                panel.add_theme_stylebox_override("panel", _card_style(on))
                var check: Node = panel.find_child("FeatureCheck", true, false)
                if check != null:
                        check.set("checked", on)
                var state_lbl: Label = panel.find_child("FeatureState", true, false)
                if state_lbl != null:
                        state_lbl.text = _loc("toggle_on") if on else _loc("toggle_off")
                        state_lbl.add_theme_color_override("font_color",
                                TB.COL_PRIMARY if on else Color(1, 1, 1, 0.5))


## Shared card style: glowing accent border for the active state (selected
## board mode OR turned-on feature tick), subtle border otherwise.
func _card_style(active: bool) -> StyleBoxFlat:
        var sb := StyleBoxFlat.new()
        sb.bg_color = TB.COL_CARD
        sb.set_corner_radius_all(TB.RADIUS_LG)
        sb.content_margin_left = 16
        sb.content_margin_right = 16
        sb.content_margin_top = 12
        sb.content_margin_bottom = 12
        if active:
                sb.set_border_width_all(2)
                sb.border_color = TB.COL_PRIMARY
                sb.shadow_color = Color(TB.COL_PRIMARY.r, TB.COL_PRIMARY.g, TB.COL_PRIMARY.b, 0.4)
                sb.shadow_size = 12
        else:
                sb.set_border_width_all(1)
                sb.border_color = Color(1, 1, 1, 0.10)
                sb.shadow_color = Color(0, 0, 0, 0.3)
                sb.shadow_size = 6
        return sb


func _chip(text: String) -> Button:
        var b := W.button(text, "ChipOff")
        b.custom_minimum_size = Vector2(0, 52)
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        return b


func _refresh_chips() -> void:
        if _chip_ai == null:
                return
        _chip_ai.theme_type_variation = "ChipOn" if opponent == "ai" else "ChipOff"
        _chip_local.theme_type_variation = "ChipOn" if opponent == "local" else "ChipOff"
        # Difficulty belongs to the computer fight only — hidden in hot-seat.
        _diff_row.visible = opponent == "ai"
        for diff_id in _diff_chips.keys():
                var chip: Button = _diff_chips[diff_id]
                chip.theme_type_variation = "ChipOn" if difficulty == diff_id else "ChipOff"
        # Seed belongs to the Preplaced tick — visible in ANY board mode.
        _seed_box.visible = preplaced_on


## Collect the match options; validate the seed and report problems inline.
## These options go straight into GameManager.start_match — the match runs
## with the selected board mode's REAL rules plus every ticked feature
## (preplaced walls / wall breaker) inside that mode.
func _on_start_pressed() -> void:
        _seed_msg.text = ""
        var seed_text := ""
        if _seed_edit != null:
                seed_text = _seed_edit.text
        var seed_check: Dictionary = Rules.normalize_seed(seed_text)
        if not bool(seed_check.get("ok", false)):
                _seed_msg.text = _loc_err(str(seed_check.get("error", "INVALID_SEED")))
                return
        var spec := _current_spec()
        start_requested.emit({
                # The card id IS the board mode in the v0.6.1 layout
                # (classic / corner / center); the two ticks ride on top of it.
                "board_mode": str(spec.get("id", "classic")),
                "preplaced": preplaced_on,
                "wall_breaker": breaker_on,
                "seed": int(seed_check.get("seed", 0)),
                "opponent": opponent,
                "difficulty": difficulty,
        })


func _current_spec() -> Dictionary:
        for spec in MODE_SPECS:
                if str(spec["id"]) == selected_mode:
                        return spec
        return MODE_SPECS[0]


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key


func _loc_err(code: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("err"):
                return l.err(code)
        return code
