# MainMenuScreen — the app's landing screen (v0.6.0).
#
# Per the two-panel reference and the v0.6.0 directive: a player profile
# strip (points / streak / level) on top, the WALL TACTICS emblem + wordmark,
# a big green "Continue" button backed by the autosave, ONE primary "Play"
# button that opens the game-mode selection page (the old Classic / vs
# Computer / Two Players / Game Modes entries all live there now — opponent
# type and difficulty are chosen on that page too), a prominent standalone
# Customization button, then Challenges + Training and the secondary row
# (Stats / HowTo / Settings). Buttons are large and touch-friendly; the
# layout stays clean in portrait.
class_name MainMenuScreen
extends Control

signal start_training
signal start_challenge
signal continue_game
signal open_modes
signal open_customize
signal open_stats
signal open_settings
signal open_howto

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")
const CA := preload("res://scripts/ui/CharacterArtist.gd")

var _content: VBoxContainer


func _ready() -> void:
        theme = TB.shared()
        _build()
        var l := get_node_or_null("/root/L")
        if l != null and l.has_signal("locale_changed"):
                l.locale_changed.connect(func(_locale: String) -> void: call_deferred("_build"))


func _build() -> void:
        for child in get_children():
                child.queue_free()

        var scroll := ScrollContainer.new()
        scroll.set_anchors_preset(Control.PRESET_FULL_RECT)
        scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
        add_child(scroll)

        _content = VBoxContainer.new()
        _content.alignment = BoxContainer.ALIGNMENT_CENTER
        _content.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        _content.add_theme_constant_override("separation", 12)
        scroll.add_child(_content)

        var margin := MarginContainer.new()
        margin.add_theme_constant_override("margin_left", 30)
        margin.add_theme_constant_override("margin_right", 30)
        margin.add_theme_constant_override("margin_top", 20)
        margin.add_theme_constant_override("margin_bottom", 22)
        _content.add_child(margin)

        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 12)
        vb.alignment = BoxContainer.ALIGNMENT_CENTER
        margin.add_child(vb)

        var sm := get_node_or_null("/root/SaveManager")
        var points := 0
        var level := 1
        var streak := 0
        var progress := 0.0
        if sm != null and sm.has_method("level_for_points"):
                points = int(sm.stats.get("points", 0))
                level = int(sm.level_for_points())
                streak = int(sm.stats.get("best_streak", 0))
                progress = float(sm.level_progress())

        # ---- profile strip (points trophy + streak star + level crown chip)
        var profile := W.card()
        vb.add_child(profile)
        var p_hb := HBoxContainer.new()
        p_hb.add_theme_constant_override("separation", 14)
        profile.add_child(p_hb)

        var avatar := ProfileAvatar.new()
        avatar.custom_minimum_size = Vector2(56, 56)
        p_hb.add_child(avatar)

        var p_vb := VBoxContainer.new()
        p_vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        p_vb.add_theme_constant_override("separation", 4)
        p_hb.add_child(p_vb)

        var level_label := W.label("%s %s" % [_loc("menu_level"), _num(level)],
                "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        p_vb.add_child(level_label)

        var bar := ProgressBar.new()
        bar.min_value = 0
        bar.max_value = 100
        bar.value = progress * 100.0
        bar.show_percentage = false
        bar.custom_minimum_size = Vector2(0, 10)
        var bg := StyleBoxFlat.new()
        bg.bg_color = Color(1, 1, 1, 0.12)
        bg.set_corner_radius_all(5)
        var fill := StyleBoxFlat.new()
        fill.bg_color = TB.COL_PRIMARY
        fill.set_corner_radius_all(5)
        bar.add_theme_stylebox_override("background", bg)
        bar.add_theme_stylebox_override("fill", fill)
        p_vb.add_child(bar)

        var record_label := W.label(
                "%s %s   •   %s %s" % [
                        _loc("menu_points"), _num(points),
                        _loc("menu_best_streak"), _num(streak),
                ], "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        p_vb.add_child(record_label)

        var trophy := W.IconGlyph.new(W.Icon.TROPHY, TB.COL_GOLD)
        trophy.custom_minimum_size = Vector2(40, 40)
        p_hb.add_child(trophy)

        vb.add_child(W.spacer(true, 6))

        # ---- logo emblem + wordmark
        var emblem := LogoView.new()
        emblem.custom_minimum_size = Vector2(132, 132)
        emblem.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        vb.add_child(emblem)

        var title := W.label(_loc("app_title"), "Title")
        title.add_theme_font_size_override("font_size", 50)
        title.add_theme_color_override("font_color", TB.COL_TEXT)
        vb.add_child(title)

        var tagline := W.label(_loc("app_tagline"), "Caption")
        vb.add_child(tagline)

        vb.add_child(W.spacer(true, 6))

        # ---- continue unfinished match (big green button, reference style)
        if sm != null and sm.has_method("is_resumable") and bool(sm.is_resumable()):
            var btn_continue := W.button(_loc("btn_continue"), "BtnSuccess")
            btn_continue.custom_minimum_size = Vector2(0, 64)
            btn_continue.pressed.connect(func() -> void: continue_game.emit())
            vb.add_child(btn_continue)
            vb.add_child(W.spacer(true, 4))

        # ---- primary PLAY button (opens the game-mode selection page)
        var btn_play := _primary_button(W.Icon.PLAYS, _loc("menu_play"),
                func() -> void: open_modes.emit())
        vb.add_child(btn_play)
        var play_hint := W.label(_loc("menu_play_sub"), "Caption")
        vb.add_child(play_hint)

        # ---- customization: standalone, prominent
        var btn_customize := W.button("  %s — %s" % [_loc("menu_customize"),
                _loc("menu_customize_sub")], "BtnPurple")
        btn_customize.custom_minimum_size = Vector2(0, 64)
        btn_customize.pressed.connect(func() -> void: open_customize.emit())
        vb.add_child(btn_customize)

        vb.add_child(W.spacer(true, 4))

        # ---- training + challenge row
        var modes_row := HBoxContainer.new()
        modes_row.add_theme_constant_override("separation", 10)
        vb.add_child(modes_row)
        modes_row.add_child(_mode_button(W.Icon.BOOK, _loc("menu_training"),
                _loc("menu_training_sub"), func() -> void: start_training.emit()))
        modes_row.add_child(_mode_button(W.Icon.TROPHY, _loc("menu_challenge"),
                _loc("menu_challenge_sub"), func() -> void: start_challenge.emit()))

        vb.add_child(W.spacer(true, 6))

        # Online: real button, intentionally disabled with Coming Soon badge
        # (kept from previous versions — no feature was removed by the redesign).
        var online_wrap := Control.new()
        online_wrap.custom_minimum_size = Vector2(0, 58)
        vb.add_child(online_wrap)
        var btn_online := W.button(_loc("menu_play_online"), "BtnGhost")
        btn_online.set_anchors_preset(Control.PRESET_FULL_RECT)
        btn_online.disabled = true
        btn_online.focus_mode = Control.FOCUS_NONE
        online_wrap.add_child(btn_online)
        var soon := W.badge(_loc("coming_soon"))
        soon.set_anchors_preset(Control.PRESET_CENTER_RIGHT)
        soon.offset_right = 14
        soon.offset_left = -104
        soon.offset_top = 14
        soon.offset_bottom = 44
        online_wrap.add_child(soon)

        # ---- secondary row
        var row := HBoxContainer.new()
        row.add_theme_constant_override("separation", 10)
        vb.add_child(row)
        row.add_child(_menu_button(W.Icon.CHART, _loc("menu_stats"), func() -> void: open_stats.emit()))
        row.add_child(_menu_button(W.Icon.QUESTION, _loc("menu_how_to"), func() -> void: open_howto.emit()))
        row.add_child(_menu_button(W.Icon.GEAR, _loc("menu_settings"), func() -> void: open_settings.emit()))

        var footer := W.label("v0.6.0 • Quoridor", "Caption")
        vb.add_child(footer)


func _menu_button(icon_kind: int, text: String, on_pressed: Callable) -> Button:
        var b := W.button("", "BtnGhost")
        b.custom_minimum_size = Vector2(0, 66)
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

        # Vertical glyph-over-text layout inside the button.
        var inner := VBoxContainer.new()
        inner.set_anchors_preset(Control.PRESET_FULL_RECT)
        inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
        inner.alignment = BoxContainer.ALIGNMENT_CENTER
        inner.add_theme_constant_override("separation", 2)
        b.add_child(inner)

        var glyph := W.IconGlyph.new(icon_kind, TB.COL_TEXT_DIM)
        glyph.custom_minimum_size = Vector2(26, 26)
        glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        inner.add_child(glyph)

        var lbl := W.label(text, "Caption")
        # No overrun trimming here: with SHRINK_CENTER the label's minimum
        # width IS its text width — trimming would collapse it to 1px.
        lbl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        inner.add_child(lbl)

        b.pressed.connect(on_pressed)
        return b


## The ONE primary action of the menu: big, blue, glyph + label, opens the
## game-mode selection page (which carries mode / opponent / difficulty).
func _primary_button(icon_kind: int, text: String, on_pressed: Callable) -> Button:
        var b := W.button("", "BtnPrimary")
        b.custom_minimum_size = Vector2(0, 74)
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

        var inner := HBoxContainer.new()
        inner.set_anchors_preset(Control.PRESET_FULL_RECT)
        inner.offset_left = 22
        inner.offset_right = -22
        inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
        inner.add_theme_constant_override("separation", 12)
        b.add_child(inner)

        var glyph := W.IconGlyph.new(icon_kind, Color(1, 1, 1, 0.95))
        glyph.custom_minimum_size = Vector2(30, 30)
        glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        inner.add_child(glyph)

        var lbl := W.label(text, "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        lbl.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        lbl.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        inner.add_child(lbl)

        b.pressed.connect(on_pressed)
        return b


## Wider mode card button: glyph + title + one-line subtitle.
func _mode_button(icon_kind: int, text: String, subtitle: String, on_pressed: Callable) -> Button:
        var b := W.button("", "BtnGhost")
        b.custom_minimum_size = Vector2(0, 76)
        b.size_flags_horizontal = Control.SIZE_EXPAND_FILL

        var inner := HBoxContainer.new()
        inner.set_anchors_preset(Control.PRESET_FULL_RECT)
        inner.offset_left = 14
        inner.offset_right = -14
        inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
        inner.add_theme_constant_override("separation", 10)
        b.add_child(inner)

        var glyph := W.IconGlyph.new(icon_kind, TB.COL_PURPLE)
        glyph.custom_minimum_size = Vector2(30, 30)
        glyph.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        inner.add_child(glyph)

        var vb := VBoxContainer.new()
        vb.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        vb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
        vb.alignment = BoxContainer.ALIGNMENT_CENTER
        vb.add_theme_constant_override("separation", 2)
        vb.mouse_filter = Control.MOUSE_FILTER_IGNORE
        inner.add_child(vb)

        var lbl := W.label(text, "Body", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(lbl)
        var sub := W.label(subtitle, "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        sub.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        vb.add_child(sub)

        b.pressed.connect(on_pressed)
        return b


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


# ------------------------------------------------------------ logo emblem

class LogoView:
        extends Control

        func _draw() -> void:
                var u: float = minf(size.x, size.y)
                var rect := Rect2(Vector2.ZERO, Vector2(u, u))
                # Rounded primary tile with soft shadow.
                var sb := StyleBoxFlat.new()
                sb.bg_color = TB.COL_PRIMARY
                sb.set_corner_radius_all(28)
                sb.shadow_color = Color(0, 0, 0.05, 0.4)
                sb.shadow_size = 14
                sb.shadow_offset = Vector2(0, 5)
                draw_style_box(sb, rect)

                # 3x3 mini grid.
                var pad := u * 0.2
                var grid := u - pad * 2.0
                var cell := grid / 3.0
                var line := Color(1, 1, 1, 0.75)
                for i in 4:
                        var off := pad + float(i) * cell
                        draw_line(Vector2(off, pad), Vector2(off, u - pad), line, u * 0.018, true)
                        draw_line(Vector2(pad, off), Vector2(u - pad, off), line, u * 0.018, true)
                # Purple wall between cells.
                var wall_sb := StyleBoxFlat.new()
                wall_sb.bg_color = TB.COL_PURPLE
                wall_sb.set_corner_radius_all(3)
                draw_style_box(wall_sb, Rect2(
                        Vector2(pad + cell * 2.0 - u * 0.03, pad),
                        Vector2(u * 0.06, cell * 2.0)))
                # Red pawn (top-left area) with gloss.
                _pawn(Vector2(pad + cell * 0.5, pad + cell * 0.5), cell * 0.33, TB.COL_RED, TB.COL_RED_DEEP)
                # Blue pawn (bottom-right area).
                _pawn(Vector2(pad + cell * 2.5, pad + cell * 2.5), cell * 0.33, TB.COL_PAWN_BLUE, TB.COL_PAWN_BLUE_DEEP)

        func _pawn(center: Vector2, r: float, body: Color, deep: Color) -> void:
                draw_circle(center + Vector2(0, r * 0.3), r * 1.05, Color(0, 0, 0.05, 0.3))
                draw_circle(center, r, deep)
                draw_circle(center + Vector2(0, -r * 0.06), r * 0.85, body)
                draw_circle(center + Vector2(-r * 0.3, -r * 0.34), r * 0.3, Color(1, 1, 1, 0.4))


## The profile strip avatar: the red player's customized character.
class ProfileAvatar:
        extends Control

        func _draw() -> void:
                var sb := StyleBoxFlat.new()
                sb.bg_color = Color(1, 1, 1, 0.08)
                sb.set_corner_radius_all(16)
                sb.set_border_width_all(1)
                sb.border_color = Color(1, 1, 1, 0.18)
                draw_style_box(sb, Rect2(Vector2.ZERO, size))
                var sm := get_node_or_null("/root/SaveManager")
                var character := "knight"
                var outfit := "classic"
                if sm != null and sm.has_method("get_customization"):
                        var custom: Dictionary = sm.get_customization(1)
                        character = str(custom.get("character", "knight"))
                        outfit = str(custom.get("outfit", "classic"))
                CharacterArtist.draw_character(self,
                        Rect2(Vector2(size.x * 0.1, size.y * 0.04),
                                Vector2(size.x * 0.8, size.y * 0.92)),
                        character, outfit, TB.COL_RED, TB.COL_RED_DEEP)
