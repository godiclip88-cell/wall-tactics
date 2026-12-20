# HowToPlayScreen — paged tutorial with vector mini-diagrams.
#
# Pages: goal, pawn moves, jumps, walls, touch controls, hammer, game modes,
# customization. Each page pairs a drawn 5x5 mini board with localized text;
# prev/next buttons navigate.
class_name HowToPlayScreen
extends Control

signal back_requested

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")

const PAGE_COUNT := 8

var _page := 0
var _card: PanelContainer
var _diagram: MiniDiagram
var _subtitle: Label
var _body: Label
var _page_label: Label
var _btn_prev: Button
var _btn_next: Button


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
        margin.add_theme_constant_override("margin_left", 28)
        margin.add_theme_constant_override("margin_right", 28)
        margin.add_theme_constant_override("margin_top", 18)
        margin.add_theme_constant_override("margin_bottom", 24)
        add_child(margin)

        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 12)
        margin.add_child(vb)

        # ---- header
        var header := HBoxContainer.new()
        vb.add_child(header)
        var back := W.icon_button(W.Icon.BACK, 50)
        back.pressed.connect(func() -> void: back_requested.emit())
        header.add_child(back)
        var title := W.label(_loc("howto_title"), "Title")
        title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        header.add_child(title)

        vb.add_child(W.spacer(true, 6))

        # ---- page card
        _card = W.card()
        _card.size_flags_vertical = Control.SIZE_EXPAND_FILL
        vb.add_child(_card)
        var card_vb := VBoxContainer.new()
        card_vb.add_theme_constant_override("separation", 12)
        _card.add_child(card_vb)

        _diagram = MiniDiagram.new(_page)
        _diagram.custom_minimum_size = Vector2(0, 300)
        card_vb.add_child(_diagram)

        _subtitle = W.label("", "Subtitle")
        card_vb.add_child(_subtitle)
        _body = W.label("", "Body")
        _body.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
        _body.size_flags_vertical = Control.SIZE_EXPAND_FILL
        card_vb.add_child(_body)

        # ---- pager
        var pager := HBoxContainer.new()
        pager.add_theme_constant_override("separation", 10)
        vb.add_child(pager)

        _btn_prev = W.button(_loc("howto_prev"), "BtnGhost")
        _btn_prev.custom_minimum_size = Vector2(140, 54)
        _btn_prev.pressed.connect(func() -> void: _go(-1))
        pager.add_child(_btn_prev)

        var center := VBoxContainer.new()
        center.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        center.alignment = BoxContainer.ALIGNMENT_CENTER
        pager.add_child(center)
        _page_label = W.label("", "Caption")
        center.add_child(_page_label)

        _btn_next = W.button(_loc("howto_next"), "BtnPrimary")
        _btn_next.custom_minimum_size = Vector2(140, 54)
        _btn_next.pressed.connect(func() -> void: _go(1))
        pager.add_child(_btn_next)

        _refresh()


func _go(delta: int) -> void:
        _page = wrapi(_page + delta, 0, PAGE_COUNT)
        _diagram.kind = _page
        _diagram.queue_redraw()
        _refresh()
        AudioManager.play("click")


func _refresh() -> void:
        var keys := ["howto_goal", "howto_moves", "howto_jumps", "howto_walls",
                "howto_touch", "howto_hammer", "howto_modes", "howto_customize"]
        var key: String = keys[_page]
        _subtitle.text = _loc(key)
        _body.text = _loc("%s_text" % key)
        _page_label.text = _loc("howto_page_fmt") % [_num(_page + 1), _num(PAGE_COUNT)]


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


# ============================================================ mini diagrams

class MiniDiagram:
        extends Control

        const N := 5

        var kind := 0   # 0 goal, 1 moves, 2 jumps, 3 walls, 4 touch,
                        # 5 hammer, 6 modes, 7 customization

        func _init(p_kind := 0) -> void:
                kind = p_kind

        func _draw() -> void:
                var board := minf(size.x, size.y) * 0.92
                var cell := board / float(N)
                var origin := Vector2((size.x - board) * 0.5, (size.y - board) * 0.5)

                # Board tile + grid.
                var tile := StyleBoxFlat.new()
                tile.bg_color = Color("eef1f8")
                tile.set_corner_radius_all(14)
                tile.shadow_color = Color(0, 0, 0, 0.3)
                tile.shadow_size = 8
                tile.shadow_offset = Vector2(0, 3)
                draw_style_box(tile, Rect2(origin, Vector2(board, board)))
                var grid := Color(0.18, 0.21, 0.31, 0.16)
                for i in N + 1:
                        var off := float(i) * cell
                        draw_line(origin + Vector2(off, 0), origin + Vector2(off, board), grid, 1.0)
                        draw_line(origin + Vector2(0, off), origin + Vector2(board, off), grid, 1.0)

                match kind:
                        0:
                                _goal(origin, cell)
                        1:
                                _moves(origin, cell)
                        2:
                                _jumps(origin, cell)
                        3:
                                _walls(origin, cell)
                        4:
                                _touch(origin, cell)
                        5:
                                _hammer(origin, cell)
                        6:
                                _modes(origin, cell)
                        7:
                                _customize(origin, cell)

        func _hammer(origin: Vector2, cell: float) -> void:
                # A red wall with its left segment broken + a hammer glyph.
                var t := cell * 0.18
                var y := origin.y + cell * 2.5
                var sb := StyleBoxFlat.new()
                sb.bg_color = TB.COL_RED
                sb.set_corner_radius_all(4)
                draw_style_box(sb, Rect2(origin + Vector2(cell * 1.5, y - t * 0.5), Vector2(cell, t)))
                # Gap marker on the broken first half.
                draw_arc(origin + Vector2(cell * 1.0, y), cell * 0.22, 0, TAU, 24,
                        Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.9), 2.5, true)
                draw_line(origin + Vector2(cell * 0.85, y), origin + Vector2(cell * 1.15, y),
                        Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.8), 2.0, true)
                # Blue pawn walking through the gap.
                CharacterArtist.draw_character(self,
                        Rect2(origin + Vector2(cell * 0.65, y - cell * 0.85),
                                Vector2(cell * 0.9, cell * 1.15)),
                        "knight", "classic", TB.COL_PAWN_BLUE, TB.COL_PAWN_BLUE_DEEP)
                # Hammer glyph at top-right (drawn directly — no child nodes
                # inside _draw).
                var hb := StyleBoxFlat.new()
                hb.bg_color = Color(1, 1, 1, 0.10)
                hb.set_corner_radius_all(10)
                draw_style_box(hb, Rect2(origin + Vector2(cell * 3.1, cell * 0.35),
                        Vector2(cell * 1.3, cell * 1.3)))
                var hc := origin + Vector2(cell * 3.75, cell * 1.0)
                draw_rect(Rect2(hc + Vector2(-cell * 0.22, -cell * 0.24), Vector2(cell * 0.34, cell * 0.16)),
                        TB.COL_GOLD)
                draw_line(hc + Vector2(-cell * 0.07, -cell * 0.02),
                        hc + Vector2(cell * 0.22, cell * 0.26), TB.COL_GOLD, cell * 0.07, true)

        func _modes(origin: Vector2, cell: float) -> void:
                # Corner-mode mini board: red start bottom-left, gold target top-right.
                CharacterArtist.draw_character(self,
                        Rect2(origin + Vector2(cell * 0.15, cell * 3.6), Vector2(cell, cell * 1.25)),
                        "warrior", "classic", TB.COL_RED, TB.COL_RED_DEEP)
                CharacterArtist.draw_character(self,
                        Rect2(origin + Vector2(cell * 3.85, cell * 0.1), Vector2(cell, cell * 1.25)),
                        "robot", "classic", TB.COL_PAWN_BLUE, TB.COL_PAWN_BLUE_DEEP)
                draw_circle(origin + Vector2(cell * 4.35, cell * 0.65), cell * 0.2,
                        Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.9))
                draw_circle(origin + Vector2(cell * 0.65, cell * 4.35), cell * 0.2,
                        Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, 0.9))
                # A black system wall in the middle.
                var sysb := StyleBoxFlat.new()
                sysb.bg_color = Color("181c28")
                sysb.set_corner_radius_all(3)
                draw_style_box(sysb, Rect2(origin + Vector2(cell * 1.6, cell * 2.5 - cell * 0.09),
                        Vector2(cell * 1.8, cell * 0.18)))

        func _customize(origin: Vector2, cell: float) -> void:
                # Two characters side by side + a wood-skin wall between them.
                CharacterArtist.draw_character(self,
                        Rect2(origin + Vector2(cell * 0.4, cell * 1.4), Vector2(cell * 1.5, cell * 1.9)),
                        "ninja", "armor", TB.COL_RED, TB.COL_RED_DEEP)
                CharacterArtist.draw_character(self,
                        Rect2(origin + Vector2(cell * 3.1, cell * 1.4), Vector2(cell * 1.5, cell * 1.9)),
                        "mage", "war", TB.COL_PAWN_BLUE, TB.COL_PAWN_BLUE_DEEP)
                var wsb := StyleBoxFlat.new()
                wsb.bg_color = CharacterArtist.wall_palette(1, "gold")[0]
                wsb.set_corner_radius_all(3)
                draw_style_box(wsb, Rect2(origin + Vector2(cell * 1.9, cell * 2.35),
                        Vector2(cell * 1.2, cell * 0.28)))

        func _cc(origin: Vector2, cell: float, c: Vector2i) -> Vector2:
                return origin + Vector2(c.x * cell + cell * 0.5, c.y * cell + cell * 0.5)

        func _pawn(center: Vector2, r: float, body: Color, deep: Color) -> void:
                draw_circle(center + Vector2(0, r * 0.3), r * 1.02, Color(0, 0, 0.05, 0.25))
                draw_circle(center, r, deep)
                draw_circle(center + Vector2(0, -r * 0.05), r * 0.84, body)
                draw_circle(center + Vector2(-r * 0.3, -r * 0.34), r * 0.28, Color(1, 1, 1, 0.38))

        func _wall_rect(origin: Vector2, cell: float, anchor: Vector2i, horizontal: bool) -> Rect2:
                var t := cell * 0.2
                var center := origin + Vector2((anchor.x + 1) * cell, (anchor.y + 1) * cell)
                var sz := Vector2(cell * 2.0, t) if horizontal else Vector2(t, cell * 2.0)
                return Rect2(center - sz * 0.5, sz)

        func _arrow(from: Vector2, to: Vector2, color: Color) -> void:
                draw_line(from, to, color, 4.0, true)
                var dir := (to - from).normalized()
                var perp := Vector2(-dir.y, dir.x)
                var head := 12.0
                draw_colored_polygon(PackedVector2Array([
                        to + dir * head,
                        to - dir * head * 0.5 + perp * head * 0.6,
                        to - dir * head * 0.5 - perp * head * 0.6,
                ]), color)

        # ------------------------------------------------------ scenarios
        func _goal(origin: Vector2, cell: float) -> void:
                # Red starts bottom, target top (glow); blue opposite.
                var glow := Color(TB.COL_RED.r, TB.COL_RED.g, TB.COL_RED.b, 0.18)
                draw_rect(Rect2(origin, Vector2(cell * N, cell)), glow)
                draw_rect(Rect2(origin + Vector2(0, cell * (N - 1)), Vector2(cell * N, cell)),
                        Color(TB.COL_PAWN_BLUE.r, TB.COL_PAWN_BLUE.g, TB.COL_PAWN_BLUE.b, 0.18))
                _pawn(_cc(origin, cell, Vector2i(2, N - 1)), cell * 0.3, TB.COL_RED, TB.COL_RED_DEEP)
                _pawn(_cc(origin, cell, Vector2i(2, 0)), cell * 0.3, TB.COL_PAWN_BLUE, TB.COL_PAWN_BLUE_DEEP)
                _arrow(_cc(origin, cell, Vector2i(2, N - 1)) + Vector2(cell * 0.55, 0),
                        _cc(origin, cell, Vector2i(2, 1)) + Vector2(cell * 0.55, -cell * 0.2),
                        Color(TB.COL_RED.r, TB.COL_RED.g, TB.COL_RED.b, 0.85))
                _arrow(_cc(origin, cell, Vector2i(2, 0)) + Vector2(-cell * 0.55, 0),
                        _cc(origin, cell, Vector2i(2, N - 2)) + Vector2(-cell * 0.55, cell * 0.2),
                        Color(TB.COL_PAWN_BLUE.r, TB.COL_PAWN_BLUE.g, TB.COL_PAWN_BLUE.b, 0.85))

        func _moves(origin: Vector2, cell: float) -> void:
                var c := Vector2i(2, 2)
                _pawn(_cc(origin, cell, c), cell * 0.3, TB.COL_RED, TB.COL_RED_DEEP)
                for d in [Vector2i(0, -1), Vector2i(0, 1), Vector2i(-1, 0), Vector2i(1, 0)]:
                        var center := _cc(origin, cell, c + d)
                        draw_circle(center, cell * 0.18, Color(TB.COL_VALID.r, TB.COL_VALID.g, TB.COL_VALID.b, 0.75))
                        draw_arc(center, cell * 0.26, 0, TAU, 24,
                                Color(TB.COL_VALID.r, TB.COL_VALID.g, TB.COL_VALID.b, 0.4), 2.0, true)

        func _jumps(origin: Vector2, cell: float) -> void:
                var red := Vector2i(2, 2)
                var blue := Vector2i(2, 3)
                _pawn(_cc(origin, cell, red), cell * 0.3, TB.COL_RED, TB.COL_RED_DEEP)
                _pawn(_cc(origin, cell, blue), cell * 0.3, TB.COL_PAWN_BLUE, TB.COL_PAWN_BLUE_DEEP)
                # Wall right behind blue -> straight jump closed, diagonal open.
                draw_style_box(_wall_sb(), _wall_rect(origin, cell, Vector2i(1, 3), true))
                var from := _cc(origin, cell, red)
                var straight := _cc(origin, cell, Vector2i(2, 4))
                draw_line(from, straight, Color(0.6, 0.65, 0.75, 0.5), 3.0, true)
                var diag := _cc(origin, cell, Vector2i(1, 3))
                _arrow(from, diag, Color(TB.COL_VALID.r, TB.COL_VALID.g, TB.COL_VALID.b, 0.9))

        func _walls(origin: Vector2, cell: float) -> void:
                var red := Vector2i(1, 1)
                _pawn(_cc(origin, cell, red), cell * 0.3, TB.COL_RED, TB.COL_RED_DEEP)
                # One horizontal wall (valid) and a blocked move (danger dot).
                draw_style_box(_wall_sb(), _wall_rect(origin, cell, Vector2i(1, 2), true))
                var blocked := _cc(origin, cell, Vector2i(1, 3))
                draw_circle(blocked, cell * 0.18, Color(TB.COL_DANGER.r, TB.COL_DANGER.g, TB.COL_DANGER.b, 0.75))
                var free := _cc(origin, cell, Vector2i(2, 1))
                draw_circle(free, cell * 0.18, Color(TB.COL_VALID.r, TB.COL_VALID.g, TB.COL_VALID.b, 0.75))

        func _touch(origin: Vector2, cell: float) -> void:
                var red := Vector2i(2, 2)
                _pawn(_cc(origin, cell, red), cell * 0.3, TB.COL_RED, TB.COL_RED_DEEP)
                # Pulsing-style selection ring + tap target dots.
                draw_arc(_cc(origin, cell, red), cell * 0.42, 0, TAU, 32, Color(1, 1, 1, 0.9), 2.5, true)
                for d in [Vector2i(0, -1), Vector2i(1, 0)]:
                        var center := _cc(origin, cell, red + d)
                        draw_circle(center, cell * 0.16, Color(TB.COL_VALID.r, TB.COL_VALID.g, TB.COL_VALID.b, 0.8))
                draw_style_box(_wall_sb(), _wall_rect(origin, cell, Vector2i(2, 2), false))
                var preview := _wall_rect(origin, cell, Vector2i(0, 1), true)
                var sb := StyleBoxFlat.new()
                sb.bg_color = Color(TB.COL_PRIMARY.r, TB.COL_PRIMARY.g, TB.COL_PRIMARY.b, 0.35)
                sb.set_corner_radius_all(3)
                sb.set_border_width_all(2)
                sb.border_color = Color(TB.COL_PRIMARY.r, TB.COL_PRIMARY.g, TB.COL_PRIMARY.b, 0.8)
                draw_style_box(sb, preview)

        func _wall_sb() -> StyleBoxFlat:
                var sb := StyleBoxFlat.new()
                sb.bg_color = TB.COL_WALL
                sb.set_corner_radius_all(3)
                sb.shadow_color = Color(0, 0, 0.05, 0.3)
                sb.shadow_size = 4
                return sb
