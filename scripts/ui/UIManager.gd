# UIManager — professional in-game HUD (CanvasLayer).
#
# Layout (design space 720x1280, anchored so it adapts to any screen):
#   top bar    — pause button, mode name + turn indicator, guide toggle
#   cards row  — two player cards (name, color, 2x5 wall inventory, counter)
#   hint line  — contextual help message
#   bottom bar — undo | segmented action control | restart
#
# Segmented action control (stage 5 UI rework):
#   [ Move ] [ Vertical Wall ] [ Horizontal Wall ]
#   - the default mode is always MOVE; every new turn snaps back to it
#   - wall segments activate wall placement with a fixed orientation
#   - the selected segment is marked with a bordered, glowing stylebox
#
# Wall inventory (per player card):
#   - ten brick glyphs in two rows of five, colored by player (red/blue)
#   - spent walls fade to a dim ghost of themselves (no reflow)
#   - a numeric counter shows the exact remainder, e.g. "Walls: 8 of 10"
#
# All texts go through the L localization service; the whole HUD rebuilds
# on locale change.
class_name UIManager
extends Control

# Bottom action control modes. The default is always MOVE; every new turn
# snaps back to it (enforced in MainController). HAMMER appears only in
# Wall Breaker matches and is disabled once spent.
signal action_mode_changed(mode: String)
signal restart_requested
signal undo_requested
signal pause_requested
signal guide_toggled(enabled: bool)

const MODE_MOVE := "move"
const MODE_WALL_V := "wall_v"
const MODE_WALL_H := "wall_h"
const MODE_HAMMER := "hammer"

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")
const CA := preload("res://scripts/ui/CharacterArtist.gd")

var action_mode := MODE_MOVE
var guide_active := true
var _training_lock := false
var _hammer_enabled := false
var _hammer_left := 0

var _root: VBoxContainer
var _mode_label: Label
var _turn_label: Label
var _hint_label: Label
var _btn_pause: Button
var _btn_guide: Button
var _btn_undo: Button
var _btn_move: Button
var _btn_wall_v: Button
var _btn_wall_h: Button
var _btn_hammer: Button
var _btn_restart: Button
var _segments: Array = []
var _cards := {}           # pid -> {panel, name, avatar, bricks, count}
var _cards_row: Control
var _card1: Control
var _card2: Control


func _ready() -> void:
        set_anchors_preset(Control.PRESET_FULL_RECT)
        mouse_filter = Control.MOUSE_FILTER_IGNORE
        _build()
        var l := get_node_or_null("/root/L")
        if l != null and l.has_signal("locale_changed"):
                l.locale_changed.connect(func(_locale: String) -> void: call_deferred("_build"))


# ------------------------------------------------------------------ build

func _build() -> void:
        if _root != null and is_instance_valid(_root):
                _root.queue_free()
        _cards = {}

        # CanvasLayer breaks theme propagation — apply the shared theme here.
        # LTR layout direction: containers must keep deterministic geometry;
        # Persian text inside labels is still shaped bidi-correctly.
        var margin := MarginContainer.new()
        margin.theme = TB.shared()
        margin.layout_direction = Control.LAYOUT_DIRECTION_LTR
        margin.set_anchors_preset(Control.PRESET_FULL_RECT)
        margin.mouse_filter = Control.MOUSE_FILTER_IGNORE
        margin.add_theme_constant_override("margin_left", 14)
        margin.add_theme_constant_override("margin_right", 14)
        margin.add_theme_constant_override("margin_top", 12)
        margin.add_theme_constant_override("margin_bottom", 14)
        _root = VBoxContainer.new()
        _root.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _root.add_theme_constant_override("separation", 6)
        margin.add_child(_root)
        add_child(margin)

        # ---- top bar
        var top := HBoxContainer.new()
        top.mouse_filter = Control.MOUSE_FILTER_IGNORE
        top.add_theme_constant_override("separation", 10)
        _root.add_child(top)

        _btn_pause = W.icon_button(W.Icon.PAUSE, 62)
        top.add_child(_btn_pause)

        var center := VBoxContainer.new()
        center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        center.alignment = BoxContainer.ALIGNMENT_CENTER
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        top.add_child(center)
        _mode_label = W.label("", "Caption")
        center.add_child(_mode_label)
        _turn_label = W.label("", "Subtitle")
        center.add_child(_turn_label)

        _btn_guide = W.icon_button(W.Icon.QUESTION, 62)
        _btn_guide.toggle_mode = true
        _btn_guide.button_pressed = guide_active
        top.add_child(_btn_guide)

        # ---- player cards
        # Anchored halves instead of an expanding HBox: container re-sorts are
        # nondeterministic when card styleboxes swap during live updates.
        var cards_row := Control.new()
        cards_row.custom_minimum_size = Vector2(0, 108)
        cards_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _root.add_child(cards_row)
        _cards_row = cards_row
        _card1 = _build_player_card(1)
        cards_row.add_child(_card1)
        _card2 = _build_player_card(2)
        cards_row.add_child(_card2)
        # Manual card layout: container/anchor passes proved nondeterministic
        # while label metrics settle, so the rects are set explicitly.
        cards_row.resized.connect(_layout_cards)
        _layout_cards.call_deferred()
        _late_finalize.call_deferred()

        # ---- hint line
        _hint_label = W.label("", "Caption")
        _hint_label.custom_minimum_size = Vector2(0, 34)
        _hint_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
        _hint_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        _root.add_child(_hint_label)

        # ---- middle spacer (the board shows through here)
        var mid := Control.new()
        mid.mouse_filter = Control.MOUSE_FILTER_IGNORE
        mid.size_flags_vertical = Control.SIZE_EXPAND_FILL
        _root.add_child(mid)

        # ---- bottom bar: undo | [Move | Vertical Wall | Horizontal Wall] | restart
        var bottom := HBoxContainer.new()
        bottom.mouse_filter = Control.MOUSE_FILTER_PASS
        bottom.add_theme_constant_override("separation", 10)
        _root.add_child(bottom)

        _btn_undo = _bar_button("", W.Icon.UNDO)
        bottom.add_child(_btn_undo)

        _btn_move = _segment_button(_loc("btn_move_mode"), W.Icon.PAWN)
        _btn_wall_v = _segment_button(_loc("btn_wall_v"), W.Icon.WALL_V)
        _btn_wall_h = _segment_button(_loc("btn_wall_h"), W.Icon.WALL)
        _btn_hammer = _segment_button(_loc("btn_hammer"), W.Icon.HAMMER)
        _segments = [_btn_move, _btn_wall_v, _btn_wall_h, _btn_hammer]
        for b in _segments:
                b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
                b.size_flags_stretch_ratio = 1.0
                bottom.add_child(b)

        # Hammer count badge ("۱" while available) — visible only in Wall
        # Breaker matches; disappears once the hammer is spent.
        var badge_sb := StyleBoxFlat.new()
        badge_sb.bg_color = TB.COL_PURPLE
        badge_sb.set_corner_radius_all(9)
        badge_sb.content_margin_left = 7
        badge_sb.content_margin_right = 7
        badge_sb.content_margin_top = 1
        badge_sb.content_margin_bottom = 1
        var badge_panel := PanelContainer.new()
        badge_panel.add_theme_stylebox_override("panel", badge_sb)
        badge_panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
        var badge_label := W.label("", "Caption")
        badge_label.add_theme_color_override("font_color", Color.WHITE)
        badge_label.add_theme_font_size_override("font_size", 12)
        badge_label.name = "HammerCount"
        badge_panel.add_child(badge_label)
        badge_panel.name = "HammerBadge"
        badge_panel.set_anchors_preset(Control.PRESET_CENTER_TOP)
        badge_panel.offset_top = -5
        badge_panel.offset_bottom = 15
        badge_panel.offset_left = 26
        badge_panel.offset_right = 48
        badge_panel.visible = false
        _btn_hammer.add_child(badge_panel)

        _btn_restart = _bar_button("", W.Icon.RESTART)
        bottom.add_child(_btn_restart)

        # ---- signals
        _btn_pause.pressed.connect(func() -> void: pause_requested.emit())
        _btn_guide.toggled.connect(func(on: bool) -> void: guide_toggled.emit(on))
        _btn_undo.pressed.connect(func() -> void: undo_requested.emit())
        _btn_move.pressed.connect(func() -> void: _on_segment_pressed(MODE_MOVE))
        _btn_wall_v.pressed.connect(func() -> void: _on_segment_pressed(MODE_WALL_V))
        _btn_wall_h.pressed.connect(func() -> void: _on_segment_pressed(MODE_WALL_H))
        _btn_hammer.pressed.connect(func() -> void: _on_segment_pressed(MODE_HAMMER))
        _btn_restart.pressed.connect(func() -> void: restart_requested.emit())

        # Re-apply current state onto the fresh controls.
        set_action_mode(action_mode, false)
        set_guide_active(guide_active)
        set_hammer_state(_hammer_enabled, _hammer_left)


## Second-chance layout: runs a few frames after build, when font metrics
## and label minimum sizes have fully settled.
func _late_finalize() -> void:
        for i in 6:
                await get_tree().process_frame
        _layout_cards()


## Deterministic half-width rects for both player cards.
func _layout_cards() -> void:
        if _cards_row == null or not is_instance_valid(_cards_row):
                return
        var w := _cards_row.size.x
        if w <= 0.0:
                return
        var cw := (w - 12.0) * 0.5
        _card1.position = Vector2(0, 0)
        _card1.size = Vector2(cw, _cards_row.size.y)
        _card2.position = Vector2(cw + 12.0, 0)
        _card2.size = Vector2(cw, _cards_row.size.y)


func _build_player_card(pid: int) -> PanelContainer:
        var panel := PanelContainer.new()
        panel.custom_minimum_size = Vector2(0, 108)
        panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 3)
        panel.add_child(vb)

        var name_row := HBoxContainer.new()
        name_row.add_theme_constant_override("separation", 8)
        vb.add_child(name_row)

        # Character avatar (per-player customization, presentation only).
        var avatar := AvatarGlyph.new(pid == 1)
        avatar.custom_minimum_size = Vector2(34, 34)
        name_row.add_child(avatar)

        var name_label := W.label("", "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        name_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        name_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        name_row.add_child(name_label)

        var turn_dot := W.IconGlyph.new(W.Icon.PLAYS, TB.COL_GOLD)
        turn_dot.custom_minimum_size = Vector2(20, 20)
        turn_dot.name = "TurnDot"
        name_row.add_child(turn_dot)

        # 2x5 wall inventory, colored by the player's own color.
        var bricks := W.WallBrickGrid.new(10)
        bricks.color = TB.COL_RED if pid == 1 else TB.COL_PAWN_BLUE
        vb.add_child(bricks)

        # Exact numeric remainder, e.g. "دیوار: ۸ از ۱۰" / "Walls: 8 of 10".
        var count_label := W.label("", "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        count_label.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        # Ellipsis overrun keeps the label's minimum width at ~1px — without
        # it a transient font fallback inflates the card and breaks the row.
        count_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        vb.add_child(count_label)

        _cards[pid] = {
                "panel": panel,
                "name": name_label,
                "avatar": avatar,
                "bricks": bricks,
                "count": count_label,
        }
        _apply_card_style(pid, false)
        return panel


func _bar_button(text: String, icon_kind: int) -> Button:
        var b := W.button(text, "BtnGhost")
        b.custom_minimum_size = Vector2(64, 56)
        b.focus_mode = Control.FOCUS_NONE
        var glyph := W.IconGlyph.new(icon_kind, TB.COL_TEXT_DIM)
        glyph.custom_minimum_size = Vector2(24, 24)
        glyph.set_anchors_preset(Control.PRESET_CENTER_LEFT)
        glyph.offset_left = 10
        glyph.offset_top = -12
        glyph.offset_bottom = 12
        b.add_child(glyph)
        return b


## One segment of the bottom action control (icon + label, touch-sized).
func _segment_button(text: String, icon_kind: int) -> Button:
        var b := W.button(text, "SegOff")
        b.custom_minimum_size = Vector2(0, 56)
        b.focus_mode = Control.FOCUS_NONE
        b.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        var glyph := W.IconGlyph.new(icon_kind, TB.COL_TEXT_DIM)
        glyph.custom_minimum_size = Vector2(22, 22)
        glyph.name = "SegIcon"
        glyph.set_anchors_preset(Control.PRESET_CENTER_LEFT)
        glyph.offset_left = 12
        glyph.offset_top = -11
        glyph.offset_bottom = 11
        b.add_child(glyph)
        return b


func _apply_card_style(pid: int, active: bool) -> void:
        if not _cards.has(pid):
                return
        var panel: PanelContainer = _cards[pid]["panel"]
        var sb := StyleBoxFlat.new()
        sb.bg_color = TB.COL_CARD
        sb.set_corner_radius_all(TB.RADIUS_LG)
        sb.content_margin_left = 16
        sb.content_margin_right = 16
        sb.content_margin_top = 10
        sb.content_margin_bottom = 10
        if active:
                sb.set_border_width_all(2)
                sb.border_color = Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.9)
                sb.shadow_color = Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.25)
                sb.shadow_size = 12
        else:
                sb.shadow_color = Color(0, 0, 0, 0.3)
                sb.shadow_size = 8
                sb.shadow_offset = Vector2(0, 3)
        panel.add_theme_stylebox_override("panel", sb)


# ------------------------------------------------------------- public API

func set_mode_name(text: String) -> void:
        if _mode_label != null:
                _mode_label.text = text


func set_turn_text(text: String) -> void:
        if _turn_label != null:
                _turn_label.text = text


func update_player(pid: int, display_name: String, walls_left: int, walls_total: int, active: bool) -> void:
        if not _cards.has(pid):
                return
        _layout_cards()
        var card: Dictionary = _cards[pid]
        card["name"].text = display_name
        card["count"].text = _walls_text(walls_left, walls_total)
        card["bricks"].set_remaining(walls_left)
        var avatar: AvatarGlyph = card["avatar"]
        avatar.refresh_from_settings()
        _apply_card_style(pid, active)
        var turn_dot: Control = card["panel"].find_child("TurnDot", true, false)
        if turn_dot != null:
                turn_dot.modulate = Color.WHITE if active else Color(1, 1, 1, 0.12)


## Wall Breaker UI state: show/hide the hammer control, update its count
## badge and spent look. `left` is the CURRENT player's remaining hammer.
func set_hammer_state(enabled: bool, left: int) -> void:
        _hammer_enabled = enabled
        _hammer_left = left
        if _btn_hammer == null:
                return
        _btn_hammer.visible = enabled
        var badge: Control = _btn_hammer.find_child("HammerBadge", true, false)
        if badge != null:
                badge.visible = enabled and left > 0
                var lbl: Label = badge.find_child("HammerCount", true, false)
                if lbl != null:
                        lbl.text = _num(left)
        if not enabled and action_mode == MODE_HAMMER:
                set_action_mode(MODE_MOVE, false)


func show_message(text: String) -> void:
        if _hint_label != null:
                _hint_label.text = text


## Switch the bottom action control to a new mode. Emits `action_mode_changed`
## unless the caller explicitly silences it (guard: same mode = no-op).
func set_action_mode(mode: String, emit_signal := true) -> void:
        if mode == action_mode and emit_signal:
                return
        action_mode = mode
        _apply_segment_styles()
        if emit_signal:
                action_mode_changed.emit(mode)


func set_guide_active(active: bool) -> void:
        guide_active = active
        if _btn_guide != null:
                _btn_guide.button_pressed = active


func set_undo_enabled(enabled: bool) -> void:
        if _btn_undo != null:
                _btn_undo.disabled = not enabled


func set_buttons_locked(locked: bool) -> void:
        for b in _segments:
                b.disabled = locked or _training_lock


## Training lessons that drill only one skill disable the wall controls.
func set_training_lock(locked: bool) -> void:
        _training_lock = locked
        set_buttons_locked(not PlayerManager.is_human(TurnManager.current_player)
                or not GameManager.is_game_active())
        if locked and action_mode != MODE_MOVE:
                set_action_mode(MODE_MOVE)


# -------------------------------------------------------------- internals

## Exact remainder in the reference "۱۰/۱۰" style.
func _walls_text(walls_left: int, walls_total: int) -> String:
        return "%s/%s" % [_num(walls_left), _num(walls_total)]


## Player-card avatar: the customized character drawn in the player color.
class AvatarGlyph:
        extends Control

        var pid := 1
        var character := "knight"
        var outfit := "classic"

        func _init(red_player: bool) -> void:
                pid = 1 if red_player else 2
                mouse_filter = Control.MOUSE_FILTER_IGNORE

        func refresh_from_settings() -> void:
                var sm := get_node_or_null("/root/SaveManager")
                if sm != null and sm.has_method("get_customization"):
                        var custom: Dictionary = sm.get_customization(pid)
                        character = str(custom.get("character", "knight"))
                        outfit = str(custom.get("outfit", "classic"))
                queue_redraw()

        func _draw() -> void:
                var body := TB.COL_RED if pid == 1 else TB.COL_PAWN_BLUE
                var deep := TB.COL_RED_DEEP if pid == 1 else TB.COL_PAWN_BLUE_DEEP
                CA.draw_character(self, Rect2(Vector2.ZERO, size), character, outfit, body, deep)


func _num(value: int) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("num"):
                return l.num(value)
        return str(value)


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key


func _on_segment_pressed(mode: String) -> void:
        if mode == action_mode:
                # Re-tapping the active mode (e.g. hammer) cancels back to MOVE;
                # nothing is consumed — MainController just resets the board.
                if mode == MODE_HAMMER:
                        set_action_mode(MODE_MOVE)
                        AudioManager.play("click")
                return
        set_action_mode(mode)
        AudioManager.play("click")


func _apply_segment_styles() -> void:
        var selected := {
                MODE_MOVE: _btn_move,
                MODE_WALL_V: _btn_wall_v,
                MODE_WALL_H: _btn_wall_h,
                MODE_HAMMER: _btn_hammer,
        }
        for mode in selected.keys():
                var b: Button = selected[mode]
                if b == null:
                        continue
                b.theme_type_variation = "SegOn" if mode == action_mode else "SegOff"
                var glyph: Control = b.find_child("SegIcon", true, false)
                if glyph != null and glyph is W.IconGlyph:
                        glyph.color = Color(1, 1, 1) if mode == action_mode else TB.COL_TEXT_DIM
                        glyph.queue_redraw()
