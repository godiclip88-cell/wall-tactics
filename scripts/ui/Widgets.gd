# Widgets — reusable UI building blocks for the WALL TACTICS identity.
#
# Vector-drawn icon glyphs (no binary assets), styled buttons with press
# animation, cards, badges, modal confirm dialog and a self-hiding toast.
class_name Widgets
extends RefCounted

const TB := preload("res://scripts/ui/ThemeBuilder.gd")

enum Icon {
        PAUSE, UNDO, RESTART, QUESTION, GEAR, CHART, BOOK,
        WALL, WALL_V, PAWN, HOME, TROPHY, SOUND_ON, SOUND_OFF,
        CLOSE, BACK, GRID, COMPUTER, USERS, PLAYS, HAMMER, STAR,
}


# =========================================================== icon glyphs

class IconGlyph:
        extends Control

        var kind: int = Icon.PAUSE
        var color: Color = TB.COL_TEXT
        var _font: Font

        func _init(icon_kind: int = Icon.PAUSE, icon_color: Color = TB.COL_TEXT) -> void:
                kind = icon_kind
                color = icon_color
                mouse_filter = MOUSE_FILTER_IGNORE
                _font = TB.load_font(TB.FONT_BOLD)

        func _draw() -> void:
                var u: float = minf(size.x, size.y)
                var c := Vector2(size.x * 0.5, size.y * 0.5)
                var sw := u * 0.13
                match kind:
                        Icon.PAUSE:
                                var w := u * 0.16
                                var h := u * 0.44
                                draw_rect(Rect2(c + Vector2(-w * 1.7, -h * 0.5), Vector2(w, h)), color)
                                draw_rect(Rect2(c + Vector2(w * 0.7, -h * 0.5), Vector2(w, h)), color)
                        Icon.UNDO:
                                draw_arc(c, u * 0.3, -PI * 0.55, PI * 1.05, 32, color, sw, true)
                                _arrow(c + Vector2(u * 0.3 * cos(-PI * 0.55), u * 0.3 * sin(-PI * 0.55)), PI * 0.45)
                        Icon.RESTART:
                                draw_arc(c, u * 0.3, -PI * 0.5, PI * 0.85, 32, color, sw, true)
                                _arrow(c + Vector2(u * 0.3 * cos(-PI * 0.5), u * 0.3 * sin(-PI * 0.5)), PI * 0.5)
                        Icon.QUESTION:
                                draw_string(_font, Vector2(0, size.y * 0.5 + u * 0.18), "?",
                                        HORIZONTAL_ALIGNMENT_CENTER, size.x, int(u * 0.62), color)
                        Icon.GEAR:
                                draw_arc(c, u * 0.24, 0, TAU, 40, color, sw, true)
                                for i in 8:
                                        var a := TAU * i / 8.0
                                        draw_line(c + Vector2(cos(a), sin(a)) * u * 0.24,
                                                c + Vector2(cos(a), sin(a)) * u * 0.34, color, sw, true)
                        Icon.CHART:
                                var bw := u * 0.16
                                draw_rect(Rect2(c + Vector2(-u * 0.26, -u * 0.05), Vector2(bw, u * 0.28)), color)
                                draw_rect(Rect2(c + Vector2(-u * 0.06, -u * 0.2), Vector2(bw, u * 0.43)), color)
                                draw_rect(Rect2(c + Vector2(u * 0.14, -u * 0.34), Vector2(bw, u * 0.57)), color)
                        Icon.BOOK:
                                draw_rect(Rect2(c + Vector2(-u * 0.26, -u * 0.3), Vector2(u * 0.52, u * 0.6)), color, false, sw)
                                draw_line(c + Vector2(0, -u * 0.3), c + Vector2(0, u * 0.3), color, sw * 0.7, true)
                        Icon.WALL:
                                var brick := Rect2(c + Vector2(-u * 0.34, -u * 0.14), Vector2(u * 0.68, u * 0.28))
                                draw_rect(brick, color)
                                draw_line(c + Vector2(-u * 0.1, -u * 0.14), c + Vector2(-u * 0.1, u * 0.14),
                                        Color(0, 0, 0, 0.45), sw * 0.5, true)
                        Icon.WALL_V:
                                # Same brick rotated 90 degrees: reads as a vertical wall.
                                var vbrick := Rect2(c + Vector2(-u * 0.14, -u * 0.34), Vector2(u * 0.28, u * 0.68))
                                draw_rect(vbrick, color)
                                draw_line(c + Vector2(-u * 0.14, -u * 0.1), c + Vector2(u * 0.14, -u * 0.1),
                                        Color(0, 0, 0, 0.45), sw * 0.5, true)
                        Icon.PAWN:
                                draw_circle(c + Vector2(0, -u * 0.16), u * 0.17, color)
                                draw_colored_polygon(PackedVector2Array([
                                        c + Vector2(-u * 0.2, u * 0.3), c + Vector2(u * 0.2, u * 0.3),
                                        c + Vector2(u * 0.1, -u * 0.02), c + Vector2(-u * 0.1, -u * 0.02),
                                ]), color)
                        Icon.HOME:
                                draw_colored_polygon(PackedVector2Array([
                                        c + Vector2(-u * 0.32, -u * 0.02), c + Vector2(0, -u * 0.3), c + Vector2(u * 0.32, -u * 0.02),
                                ]), color)
                                draw_rect(Rect2(c + Vector2(-u * 0.22, -u * 0.02), Vector2(u * 0.44, u * 0.3)), color)
                        Icon.TROPHY:
                                draw_arc(c + Vector2(0, -u * 0.1), u * 0.2, 0, PI, 24, color, sw * 1.2, true)
                                draw_line(c + Vector2(-u * 0.2, -u * 0.1), c + Vector2(u * 0.2, -u * 0.1), color, sw * 1.2, true)
                                draw_line(c + Vector2(0, u * 0.1), c + Vector2(0, u * 0.24), color, sw, true)
                                draw_line(c + Vector2(-u * 0.14, u * 0.28), c + Vector2(u * 0.14, u * 0.28), color, sw, true)
                        Icon.SOUND_ON:
                                _speaker(c, u, color)
                                draw_arc(c + Vector2(u * 0.1, 0), u * 0.16, -PI * 0.35, PI * 0.35, 20, color, sw * 0.8, true)
                        Icon.SOUND_OFF:
                                _speaker(c, u, color)
                                draw_line(c + Vector2(u * 0.12, -u * 0.12), c + Vector2(u * 0.3, u * 0.12), color, sw * 0.8, true)
                                draw_line(c + Vector2(u * 0.12, u * 0.12), c + Vector2(u * 0.3, -u * 0.12), color, sw * 0.8, true)
                        Icon.CLOSE:
                                var d := u * 0.2
                                draw_line(c + Vector2(-d, -d), c + Vector2(d, d), color, sw, true)
                                draw_line(c + Vector2(-d, d), c + Vector2(d, -d), color, sw, true)
                        Icon.BACK:
                                draw_polyline(PackedVector2Array([
                                        c + Vector2(u * 0.1, -u * 0.2), c + Vector2(-u * 0.12, 0), c + Vector2(u * 0.1, u * 0.2),
                                ]), color, sw, true)
                        Icon.GRID:
                                var cell := u * 0.2
                                for gy in 3:
                                        for gx in 3:
                                                var cell_rect := Rect2(c + Vector2((gx - 1) * cell - cell * 0.45, (gy - 1) * cell - cell * 0.45), Vector2(cell * 0.9, cell * 0.9))
                                                draw_rect(cell_rect, color, false, sw * 0.55)
                                draw_circle(c + Vector2(-cell, -cell), u * 0.075, TB.COL_RED)
                                draw_circle(c + Vector2(cell, cell), u * 0.075, TB.COL_PAWN_BLUE)
                        Icon.COMPUTER:
                                draw_rect(Rect2(c + Vector2(-u * 0.3, -u * 0.26), Vector2(u * 0.6, u * 0.42)), color, false, sw)
                                draw_line(c + Vector2(0, u * 0.16), c + Vector2(0, u * 0.28), color, sw, true)
                                draw_line(c + Vector2(-u * 0.16, u * 0.28), c + Vector2(u * 0.16, u * 0.28), color, sw, true)
                        Icon.USERS:
                                draw_circle(c + Vector2(-u * 0.12, -u * 0.1), u * 0.12, color)
                                draw_circle(c + Vector2(u * 0.14, -u * 0.06), u * 0.1, color)
                                draw_arc(c + Vector2(-u * 0.12, u * 0.18), u * 0.16, PI, TAU, 20, color, sw * 0.9, true)
                                draw_arc(c + Vector2(u * 0.14, u * 0.22), u * 0.13, PI, TAU, 20, color, sw * 0.8, true)
                        Icon.PLAYS:
                                draw_circle(c, u * 0.3, color, false, sw)
                                draw_colored_polygon(PackedVector2Array([
                                        c + Vector2(-u * 0.08, -u * 0.14), c + Vector2(-u * 0.08, u * 0.14), c + Vector2(u * 0.16, 0),
                                ]), color)
                        Icon.HAMMER:
                                # Mallet head + angled handle.
                                var head := Rect2(c + Vector2(-u * 0.30, -u * 0.30), Vector2(u * 0.42, u * 0.20))
                                draw_rect(head, color)
                                draw_rect(Rect2(head.position + Vector2(0, u * 0.22), Vector2(head.size.x, u * 0.07)),
                                        Color(color.r, color.g, color.b, 0.55))
                                var hx := c + Vector2(-u * 0.10, -u * 0.02)
                                draw_line(hx, hx + Vector2(u * 0.30, u * 0.34), color, u * 0.09, true)
                        Icon.STAR:
                                # Five-point star (points precomputed on the unit circle).
                                var pts := PackedVector2Array()
                                for i in 10:
                                        var ang := -PI * 0.5 + TAU * i / 10.0
                                        var r := u * (0.32 if i % 2 == 0 else 0.14)
                                        pts.append(c + Vector2(cos(ang), sin(ang)) * r)
                                draw_colored_polygon(pts, color)


        func _arrow(tip: Vector2, angle: float) -> void:
                var u: float = minf(size.x, size.y)
                var a := u * 0.14
                var dir := Vector2(cos(angle), sin(angle))
                var perp := Vector2(-dir.y, dir.x)
                draw_colored_polygon(PackedVector2Array([
                        tip + dir * a * 0.6, tip - dir * a * 0.4 + perp * a * 0.55, tip - dir * a * 0.4 - perp * a * 0.55,
                ]), color)


        func _speaker(c: Vector2, u: float, col: Color) -> void:
                draw_colored_polygon(PackedVector2Array([
                        c + Vector2(-u * 0.3, -u * 0.08), c + Vector2(-u * 0.12, -u * 0.08),
                        c + Vector2(u * 0.02, -u * 0.2), c + Vector2(u * 0.02, u * 0.2),
                        c + Vector2(-u * 0.12, u * 0.08), c + Vector2(-u * 0.3, u * 0.08),
                ]), col)


## Button with the standard press animation (slight scale-down).
class PressableButton:
        extends Button

        func _ready() -> void:
                pivot_offset = size * 0.5
                resized.connect(func() -> void: pivot_offset = size * 0.5)
                button_down.connect(_press.bind(true))
                button_up.connect(_press.bind(false))

        func _press(down: bool) -> void:
                var tw := create_tween()
                tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
                tw.tween_property(self, "scale", Vector2(0.96, 0.96) if down else Vector2.ONE, 0.08)


# =========================================================== constructors

static func button(text: String, variation := "BtnGhost") -> PressableButton:
        var b := PressableButton.new()
        b.text = text
        b.theme_type_variation = variation
        b.focus_mode = Control.FOCUS_NONE
        return b


static func icon_button(icon_kind: int, side := 52.0, icon_color := TB.COL_TEXT) -> PressableButton:
        var b := PressableButton.new()
        b.theme_type_variation = "BtnIcon"
        b.focus_mode = Control.FOCUS_NONE
        b.custom_minimum_size = Vector2(side, side)
        b.icon_alignment = HORIZONTAL_ALIGNMENT_CENTER
        var glyph := IconGlyph.new(icon_kind, icon_color)
        glyph.set_anchors_preset(Control.PRESET_FULL_RECT)
        glyph.offset_left = side * 0.24
        glyph.offset_right = -side * 0.24
        glyph.offset_top = side * 0.24
        glyph.offset_bottom = -side * 0.24
        b.add_child(glyph)
        return b


static func label(text: String, variation := "Body", halign := HORIZONTAL_ALIGNMENT_CENTER) -> Label:
        var l := Label.new()
        l.text = text
        l.theme_type_variation = variation
        l.horizontal_alignment = halign
        l.focus_mode = Control.FOCUS_NONE
        return l


static func card() -> PanelContainer:
        var p := PanelContainer.new()
        p.theme_type_variation = "Card"
        return p


static func badge(text: String, bg := TB.COL_PURPLE) -> PanelContainer:
        var p := PanelContainer.new()
        var sb := StyleBoxFlat.new()
        sb.bg_color = bg
        sb.set_corner_radius_all(20)
        sb.content_margin_left = 10
        sb.content_margin_right = 10
        sb.content_margin_top = 3
        sb.content_margin_bottom = 3
        p.add_theme_stylebox_override("panel", sb)
        var l := label(text, "Caption")
        l.add_theme_color_override("font_color", Color.WHITE)
        p.add_child(l)
        return p


static func spacer(vertical := false, min_px := 8.0) -> Control:
        var c := Control.new()
        c.custom_minimum_size = Vector2(0, min_px) if vertical else Vector2(min_px, 0)
        c.mouse_filter = Control.MOUSE_FILTER_IGNORE
        return c


static func h_sep() -> HSeparator:
        var s := HSeparator.new()
        return s


## Wall-count pictogram: N small wall bricks (+ optional "+N" when clipped).
class WallCountView:
        extends HBoxContainer

        var count := 10
        var color: Color = TB.COL_WALL_EDGE
        var max_bricks := 5

        func set_count(value: int) -> void:
                count = value
                for child in get_children():
                        child.queue_free()
                var shown := mini(value, max_bricks)
                for i in shown:
                        var g := IconGlyph.new(Icon.WALL, color)
                        g.custom_minimum_size = Vector2(18, 12)
                        add_child(g)
                if value > max_bricks:
                        var more := Widgets.label("+%s" % str(value - max_bricks), "Caption")
                        add_child(more)
                elif value == 0:
                        add_child(Widgets.label("0", "Caption"))


## Player wall inventory: a fixed 2x5 grid of brick glyphs (two rows of five,
## one slot per wall). Remaining walls render in the player's color; spent
## slots stay in place but fade out, so the inventory never reflows and the
## remaining count is readable at a glance without recounting.
class WallBrickGrid:
        extends GridContainer

        const BRICK_SIZE := Vector2(26, 15)
        const USED_ALPHA := 0.16

        var color: Color = TB.COL_WALL_EDGE
        var _bricks: Array = []

        func _init(total := 10) -> void:
                columns = 5
                add_theme_constant_override("h_separation", 6)
                add_theme_constant_override("v_separation", 3)
                mouse_filter = Control.MOUSE_FILTER_IGNORE
                for i in total:
                        var g := IconGlyph.new(Icon.WALL, color)
                        g.custom_minimum_size = BRICK_SIZE
                        add_child(g)
                        _bricks.append(g)

        func set_remaining(value: int) -> void:
                for i in _bricks.size():
                        var brick: IconGlyph = _bricks[i]
                        brick.modulate = Color(1, 1, 1, 1.0) if i < value \
                                        else Color(1, 1, 1, USED_ALPHA)


# ============================================================ confirm modal

class ConfirmDialog:
        extends Control

        signal decided(confirmed: bool)

        var _card: PanelContainer
        var _title: Label
        var _text: Label
        var _yes: PressableButton
        var _no: PressableButton

        func _init() -> void:
                theme = TB.shared()
                set_anchors_preset(Control.PRESET_FULL_RECT)
                mouse_filter = Control.MOUSE_FILTER_STOP
                visible = false
                process_mode = Node.PROCESS_MODE_ALWAYS

                var dim := ColorRect.new()
                dim.color = Color(0, 0, 0, 0.62)
                dim.set_anchors_preset(Control.PRESET_FULL_RECT)
                dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
                add_child(dim)

                var center := CenterContainer.new()
                center.set_anchors_preset(Control.PRESET_FULL_RECT)
                center.mouse_filter = Control.MOUSE_FILTER_IGNORE
                add_child(center)

                _card = PanelContainer.new()
                _card.theme_type_variation = "DarkPanel"
                center.add_child(_card)

                var vb := VBoxContainer.new()
                vb.custom_minimum_size = Vector2(430, 0)
                vb.add_theme_constant_override("separation", 12)
                _card.add_child(vb)

                _title = Widgets.label("", "Subtitle")
                _text = Widgets.label("", "Body")
                _text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
                _text.custom_minimum_size = Vector2(0, 40)
                vb.add_child(_title)
                vb.add_child(_text)

                var hb := HBoxContainer.new()
                hb.add_theme_constant_override("separation", 12)
                hb.alignment = BoxContainer.ALIGNMENT_END
                vb.add_child(hb)

                _no = Widgets.button("cancel_btn", "BtnGhost")
                _yes = Widgets.button("confirm_btn", "BtnPrimary")
                _no.custom_minimum_size = Vector2(140, 52)
                _yes.custom_minimum_size = Vector2(140, 52)
                hb.add_child(_no)
                hb.add_child(_yes)

                _no.pressed.connect(func() -> void: _finish(false))
                _yes.pressed.connect(func() -> void: _finish(true))

        func open(p_title: String, p_text: String, yes_label: String, no_label: String) -> void:
                _title.text = p_title
                _text.text = p_text
                _yes.text = yes_label
                _no.text = no_label
                visible = true
                _card.pivot_offset = _card.size * 0.5
                _card.scale = Vector2(0.85, 0.85)
                _card.modulate.a = 0.0
                var tw := create_tween().set_parallel()
                tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
                tw.tween_property(_card, "scale", Vector2.ONE, 0.22)
                tw.tween_property(_card, "modulate:a", 1.0, 0.15)

        func _finish(confirmed: bool) -> void:
                visible = false
                decided.emit(confirmed)


# ================================================================== toast

class Toast:
        extends Control

        var _label: Label
        var _panel: PanelContainer
        var _tw: Tween

        func _init() -> void:
                theme = TB.shared()
                set_anchors_preset(Control.PRESET_TOP_WIDE)
                mouse_filter = Control.MOUSE_FILTER_IGNORE
                visible = false
                _panel = PanelContainer.new()
                _panel.theme_type_variation = "DarkPanel"
                _panel.mouse_filter = Control.MOUSE_FILTER_IGNORE
                var center := CenterContainer.new()
                center.set_anchors_preset(Control.PRESET_FULL_RECT)
                center.mouse_filter = Control.MOUSE_FILTER_IGNORE
                add_child(center)
                center.add_child(_panel)
                _label = Widgets.label("", "Body")
                _panel.add_child(_label)

        func show_message(msg: String) -> void:
                if msg.is_empty():
                        visible = false
                        return
                _label.text = msg
                visible = true
                _panel.modulate.a = 0.0
                if _tw != null and _tw.is_valid():
                        _tw.kill()
                _tw = create_tween()
                _tw.tween_property(_panel, "modulate:a", 1.0, 0.15)
                _tw.tween_interval(1.6)
                _tw.tween_property(_panel, "modulate:a", 0.0, 0.3)
                _tw.tween_callback(func() -> void: visible = false)
