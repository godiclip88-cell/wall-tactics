# BoardManager — renders the 9x9 board, characters, walls and highlights,
# and converts taps into game coordinates (Control-based, custom _draw).
#
# v0.5.0 additions:
#   - pawns render as full characters (CharacterArtist) with per-player
#     customization (character + outfit) — smooth slide animation kept
#   - walls draw per SEGMENT: a hammer gap opens a real passable hole while
#     the remaining segment keeps blocking
#   - SYSTEM walls (owner 0) are near-black with rivets — visually distinct
#     from red / blue player walls; wall skins re-tint owner colors
#   - HAMMER mode: pulsing outline on hammerable walls, red slash on system
#     walls, tap -> hammer_target_tapped(anchor, seg)
#   - goal highlight supports row goals (classic) and cell goals (corner /
#     center modes)
# Coordinate convention: Vector2i(x = column, y = row); row 0 = TOP.
class_name BoardManager
extends Control

signal cell_tapped(cell: Vector2i)
signal wall_anchor_tapped(anchor: Vector2i)
signal wall_preview_changed(anchor: Vector2i, orientation: String, valid: bool, armed: bool)
signal hammer_target_tapped(anchor: Vector2i, seg: int)

const TB := preload("res://scripts/ui/ThemeBuilder.gd")
const CA := preload("res://scripts/ui/CharacterArtist.gd")

const SIZE := 9
const EDGE_PAD := 18.0          # breathing room between frame and cells

var wall_mode := false
var hammer_mode := false
var input_enabled := true
var legal_cells: Array = []
var selected_cell := Vector2i(-1, -1)
var preview := {}               # {anchor: Vector2i, o: String, valid: bool, armed: bool}
var hammer_targets: Array = []  # [{pos, o}] of hammerable walls

var _cell := 64.0
var _origin := Vector2.ZERO     # top-left of the 9x9 cell area (local px)
var _pawn_nodes := {}
var _wall_nodes := {}           # key "x,y,o" -> WallNode
var _anim_time := 0.0
var _hammer_phase := 0.0
var _pressed := false
var _press_pos := Vector2.ZERO
var _press_time := 0.0
var _hover_pos := Vector2(-1, -1)
var _frame_sb := StyleBoxFlat.new()


func _ready() -> void:
        mouse_filter = Control.MOUSE_FILTER_STOP
        GameManager.state_changed.connect(_on_state_changed)
        _make_styleboxes()
        _build_children()
        _relayout()


func _make_styleboxes() -> void:
        _frame_sb.bg_color = TB.COL_FRAME
        _frame_sb.set_corner_radius_all(24)
        _frame_sb.shadow_color = Color(0, 0, 0.03, 0.45)
        _frame_sb.shadow_size = 16
        _frame_sb.shadow_offset = Vector2(0, 6)


func _build_children() -> void:
        for pid in [1, 2]:
                _pawn_nodes[pid] = PawnNode.new(TB.COL_RED if pid == 1 else TB.COL_PAWN_BLUE,
                        TB.COL_RED_DEEP if pid == 1 else TB.COL_PAWN_BLUE_DEEP)
                add_child(_pawn_nodes[pid])
        _apply_customization()


## Pull the per-player cosmetic profile (character / outfit / wall skin) from
## SaveManager. Pure presentation — never touches the rules state.
func _apply_customization() -> void:
        var sm := get_node_or_null("/root/SaveManager")
        for pid in [1, 2]:
                var custom := {"character": "knight", "outfit": "classic", "wall_skin": "wood"}
                if sm != null and sm.has_method("get_customization"):
                        custom = sm.get_customization(pid)
                var node: PawnNode = _pawn_nodes[pid]
                node.character = str(custom.get("character", "knight"))
                node.outfit = str(custom.get("outfit", "classic"))
                node.wall_skin = str(custom.get("wall_skin", "wood"))
                node.queue_redraw()
        for key in _wall_nodes.keys():
                var node: WallNode = _wall_nodes[key]
                node.owner_skin = str(_pawn_nodes[node.owner_id].wall_skin) if node.owner_id > 0 else "wood"
                node.refresh_colors()
        queue_redraw()


## Called when the customization screen saves (so the board repaints).
func refresh_customization() -> void:
        _apply_customization()


# ---------------------------------------------------------------- layout

func _notification(what: int) -> void:
        if what == NOTIFICATION_RESIZED:
                _relayout()


func _relayout() -> void:
        if _pawn_nodes.is_empty():
                return  # NOTIFICATION_RESIZED can arrive before _ready builds children
        var side: float = minf(size.x, size.y) - EDGE_PAD * 2.0
        _cell = side / float(SIZE)
        _origin = Vector2((size.x - side) * 0.5, (size.y - side) * 0.5)
        for pid in [1, 2]:
                _pawn_nodes[pid].radius = _cell * 0.30
        if GameManager.state.is_empty():
                return
        for pid in [1, 2]:
                _pawn_nodes[pid].position = _cell_center(GameManager.get_pawn(pid))
        _rebuild_walls(true)
        queue_redraw()


func _cell_center(cell: Vector2i) -> Vector2:
        return _origin + Vector2(cell.x * _cell + _cell * 0.5, cell.y * _cell + _cell * 0.5)


# -------------------------------------------------------------- selection

func set_selection(legal: Array, selected: Vector2i) -> void:
        legal_cells = legal
        selected_cell = selected
        for pid in [1, 2]:
                _pawn_nodes[pid].selected = (Vector2i(selected) == GameManager.get_pawn(pid))
        queue_redraw()


func clear_selection() -> void:
        legal_cells = []
        selected_cell = Vector2i(-1, -1)
        for pid in [1, 2]:
                _pawn_nodes[pid].selected = false
        queue_redraw()


func set_input_enabled(value: bool) -> void:
        input_enabled = value
        if not value:
                preview = {}
                queue_redraw()


## Highlight the walls the current player may smash with the hammer.
func set_hammer_targets(targets: Array) -> void:
        hammer_targets = targets
        queue_redraw()


# --------------------------------------------------------- state syncing

func _on_state_changed(new_state: Dictionary) -> void:
        _apply_customization()
        for pid in [1, 2]:
                var node: PawnNode = _pawn_nodes[pid]
                var target := _cell_center(new_state.pawns[pid])
                if node.position.distance_to(target) > _cell * 1.6 or not is_inside_tree():
                        node.position = target  # new game / teleport: no slide
                else:
                        # Smooth slide + a tiny hop so the character feels alive.
                        var tw := node.create_tween()
                        tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
                        tw.tween_property(node, "position", target, 0.26)
                        var hop := node.create_tween()
                        hop.tween_property(node, "scale", Vector2(1.12, 1.12), 0.10)
                        hop.tween_property(node, "scale", Vector2.ONE, 0.16)
        _rebuild_walls(false)
        queue_redraw()


func _rebuild_walls(instant: bool) -> void:
        var state: Dictionary = GameManager.get_state()
        var seen := {}
        for w in state.walls:
                var key := "%d,%d,%s" % [w.pos.x, w.pos.y, w.o]
                seen[key] = true
                var broken := int(w.get("broken", -1))
                var owner_id := int(w.get("by", 0))
                if not _wall_nodes.has(key):
                        var node := WallNode.new(w.o == "H", owner_id)
                        node.position = _wall_center(w.pos)
                        node.set_wall_size(_wall_size(w.o), _wall_thickness())
                        add_child(node)
                        move_child(node, _pawn_nodes[1].get_index())  # under pawns
                        _wall_nodes[key] = node
                        if not instant:
                                node.animate_in()
                var existing: WallNode = _wall_nodes[key]
                existing.owner_id = owner_id
                existing.broken = broken
                existing.owner_skin = str(_pawn_nodes[owner_id].wall_skin) if owner_id > 0 else "wood"
                existing.refresh_colors()
        for key in _wall_nodes.keys():
                if not seen.has(key):
                        _wall_nodes[key].queue_free()
                        _wall_nodes.erase(key)


func _reset_view() -> void:
        for pid in [1, 2]:
                _pawn_nodes[pid].position = _cell_center(GameManager.get_pawn(pid))
        _rebuild_walls(true)
        clear_selection()
        preview = {}
        queue_redraw()


# ------------------------------------------------------------------- input

func _gui_input(event: InputEvent) -> void:
        if not input_enabled:
                return
        if hammer_mode:
                _hammer_gui_input(event)
                return
        if wall_mode:
                _wall_gui_input(event)
                return
        if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
                if event.pressed:
                        var cell := _cell_from_point(event.position)
                        if cell.x >= 0:
                                cell_tapped.emit(cell)
                accept_event()


func _wall_gui_input(event: InputEvent) -> void:
        if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT:
                if event.pressed:
                        _pressed = true
                        _press_pos = event.position
                        _press_time = Time.get_ticks_msec()
                        _update_preview(event.position, false)
                elif _pressed:
                        _pressed = false
                        _resolve_release(event.position)
                accept_event()
        elif event is InputEventMouseMotion:
                _hover_pos = event.position
                if _pressed:
                        _update_preview(event.position, false)
                else:
                        # Desktop hover: light preview (no arm).
                        _update_preview(event.position, false)
                accept_event()


func _hammer_gui_input(event: InputEvent) -> void:
        if event is InputEventMouseButton and event.button_index == MOUSE_BUTTON_LEFT \
                        and event.pressed:
                var anchor := _nearest_anchor(event.position)
                var target: Array = GameManager.get_state().walls.filter(
                        func(w) -> bool: return w.pos == anchor)
                if target.is_empty():
                        accept_event()
                        return
                var wall: Dictionary = target[0]
                var seg := 0
                var center := _wall_center(anchor)
                if wall.o == "H":
                        seg = 0 if event.position.x < center.x else 1
                else:
                        seg = 0 if event.position.y < center.y else 1
                hammer_target_tapped.emit(anchor, seg)
                accept_event()


func _resolve_release(pos: Vector2) -> void:
        var anchor := _nearest_anchor(pos)
        var quick_tap := (Time.get_ticks_msec() - _press_time) < 260 \
                and pos.distance_to(_press_pos) < _cell * 0.35
        var valid := _preview_valid(anchor)
        if quick_tap and valid and not bool(preview.get("armed", false)) \
                        and Vector2i(anchor) == Vector2i(preview.get("anchor", Vector2i(-9, -9))):
                # First quick tap on a valid slot: arm it, wait for confirm tap.
                preview["armed"] = true
                wall_preview_changed.emit(anchor, _orientation(), true, true)
                queue_redraw()
                return
        if valid:
                preview = {}
                wall_anchor_tapped.emit(anchor)
        else:
                # Keep the red warning preview visible; MainController toasts.
                wall_preview_changed.emit(anchor, _orientation(), false, bool(preview.get("armed", false)))
        queue_redraw()


func _update_preview(pos: Vector2, armed_only: bool) -> void:
        var anchor := _nearest_anchor(pos)
        var valid := _preview_valid(anchor)
        var armed := bool(preview.get("armed", false)) and Vector2i(anchor) == Vector2i(preview.get("anchor", Vector2i(-9, -9)))
        preview = {"anchor": anchor, "o": _orientation(), "valid": valid, "armed": armed}
        wall_preview_changed.emit(anchor, _orientation(), valid, armed)
        queue_redraw()


func _preview_valid(anchor: Vector2i) -> bool:
        var player := TurnManager.current_player
        if player <= 0 or not GameManager.is_game_active():
                return false
        return GameManager.is_wall_preview_valid(player, anchor, _orientation())


func _orientation() -> String:
        # Orientation is owned by the game screen / MainController.
        return str(get_meta("wall_orientation", "H"))


func clear_preview() -> void:
        preview = {}
        queue_redraw()


func _cell_from_point(local_pos: Vector2) -> Vector2i:
        var rel := local_pos - _origin
        var cx := int(floor(rel.x / _cell))
        var cy := int(floor(rel.y / _cell))
        if cx >= 0 and cx < SIZE and cy >= 0 and cy < SIZE:
                return Vector2i(cx, cy)
        return Vector2i(-1, -1)


## Nearest 4-cell intersection for wall anchoring, clamped to 0..7 anchors.
func _nearest_anchor(pos: Vector2) -> Vector2i:
        var rel := pos - _origin
        var ix := clampi(roundi(rel.x / _cell), 1, SIZE - 1)
        var iy := clampi(roundi(rel.y / _cell), 1, SIZE - 1)
        return Vector2i(ix - 1, iy - 1)


# ------------------------------------------------------------- animation

func _process(delta: float) -> void:
        if legal_cells.size() > 0 or selected_cell.x >= 0 or not preview.is_empty() \
                        or (hammer_mode and not hammer_targets.is_empty()):
                _anim_time += delta
                _hammer_phase += delta
                queue_redraw()


# ---------------------------------------------------------------- drawing

func _draw() -> void:
        var side := _cell * float(SIZE)

        # Frame with soft shadow.
        var pad := EDGE_PAD * 0.55
        draw_style_box(_frame_sb, Rect2(_origin - Vector2(pad, pad), Vector2(side + pad * 2, side + pad * 2)))

        # Checker cells (light, modern).
        for y in SIZE:
                for x in SIZE:
                        var rect := Rect2(_origin + Vector2(x * _cell, y * _cell), Vector2(_cell, _cell))
                        draw_rect(rect, Color("eef1f8") if (x + y) % 2 == 0 else Color("e3e7f2"))

        _draw_goal_areas(side)

        # Grid.
        var grid := Color(0.18, 0.21, 0.31, 0.14)
        for i in SIZE + 1:
                var off := float(i) * _cell
                draw_line(_origin + Vector2(off, 0), _origin + Vector2(off, side), grid, 1.0)
                draw_line(_origin + Vector2(0, off), _origin + Vector2(side, off), grid, 1.0)

        # Legal-move dots (pulsing).
        if legal_cells.size() > 0:
                var pulse := 0.62 + 0.22 * sin(_anim_time * 5.0)
                for cell in legal_cells:
                        var center := _cell_center(cell)
                        draw_circle(center, _cell * 0.16, Color(TB.COL_VALID.r, TB.COL_VALID.g, TB.COL_VALID.b, pulse))
                        draw_arc(center, _cell * 0.24, 0, TAU, 32,
                                Color(TB.COL_VALID.r, TB.COL_VALID.g, TB.COL_VALID.b, pulse * 0.55), 2.0, true)

        # Selected-cell ring (under the pawn node).
        if selected_cell.x >= 0:
                draw_arc(_cell_center(selected_cell), _cell * 0.36, 0, TAU, 40,
                        Color(1, 1, 1, 0.9), 2.5, true)

        _draw_hammer_highlights()
        _draw_wall_preview()


## Row goals glow the whole target row; cell goals (corner / center) glow the
## exact target cells with the owner's color (shared cell = purple).
func _draw_goal_areas(side: float) -> void:
        var state: Dictionary = GameManager.get_state()
        var glow_a := 0.16
        var goal: Dictionary = state.get("goal", {})
        if goal.has("cells"):
                for pid in [1, 2]:
                        var col: Color = TB.COL_RED if pid == 1 else TB.COL_PAWN_BLUE
                        for c in goal["cells"].get(pid, []):
                                var cell := Vector2i(c)
                                var center := _cell_center(cell)
                                var rc := Rect2(_origin + Vector2(cell.x * _cell, cell.y * _cell), Vector2(_cell, _cell))
                                draw_rect(rc, Color(col.r, col.g, col.b, glow_a))
                                # Star marker on the target cell.
                                var pts := PackedVector2Array()
                                for i in 10:
                                        var ang := -PI * 0.5 + TAU * i / 10.0
                                        var r := _cell * (0.22 if i % 2 == 0 else 0.10)
                                        pts.append(center + Vector2(cos(ang), sin(ang)) * r)
                                draw_colored_polygon(pts, Color(col.r, col.g, col.b, 0.55))
        else:
                draw_rect(Rect2(_origin, Vector2(side, _cell)),
                        Color(TB.COL_RED.r, TB.COL_RED.g, TB.COL_RED.b, glow_a))
                draw_rect(Rect2(_origin + Vector2(0, side - _cell), Vector2(side, _cell)),
                        Color(TB.COL_PAWN_BLUE.r, TB.COL_PAWN_BLUE.g, TB.COL_PAWN_BLUE.b, glow_a))


## Hammer targeting: pulsing gold outline on hammerable walls, red slash on
## system walls (they can never break).
func _draw_hammer_highlights() -> void:
        if not hammer_mode or hammer_targets.is_empty():
                return
        var pulse := 0.55 + 0.30 * sin(_hammer_phase * 6.0)
        var target_keys := {}
        for t in hammer_targets:
                target_keys["%d,%d,%s" % [t.pos.x, t.pos.y, t.o]] = true
        # (outline loop works on state walls directly)
        var state: Dictionary = GameManager.get_state()
        for w in state.walls:
                var key := "%d,%d,%s" % [w.pos.x, w.pos.y, w.o]
                var rect := _wall_rect(Vector2i(w.pos), str(w.o))
                if int(w.get("by", 0)) == 0:
                        if key in target_keys or true:
                                # System wall: red slash = forbidden.
                                draw_line(rect.position + rect.size * 0.2,
                                        rect.position + rect.size * 0.8,
                                        Color(TB.COL_DANGER.r, TB.COL_DANGER.g, TB.COL_DANGER.b, 0.85), 3.0, true)
                elif key in target_keys:
                        var sb := StyleBoxFlat.new()
                        sb.bg_color = Color(0, 0, 0, 0)
                        sb.set_corner_radius_all(4)
                        sb.set_border_width_all(2)
                        sb.border_color = Color(TB.COL_GOLD.r, TB.COL_GOLD.g, TB.COL_GOLD.b, pulse)
                        var grow := 3.0
                        draw_style_box(sb, rect.grow(grow))


func _draw_wall_preview() -> void:
        if wall_mode and not preview.is_empty() and preview.has("anchor"):
                var anchor: Vector2i = preview["anchor"]
                var o: String = preview["o"]
                var valid := bool(preview.get("valid", false))
                var armed := bool(preview.get("armed", false))
                var a := 0.85 if armed else (0.5 if valid else 0.55)
                var player := TurnManager.current_player
                var pcol := TB.COL_RED if player == 1 else TB.COL_PAWN_BLUE
                var col := pcol if valid else TB.COL_DANGER
                var rect := _wall_rect(anchor, o)
                var sb := StyleBoxFlat.new()
                sb.bg_color = Color(col.r, col.g, col.b, a * 0.55)
                sb.set_corner_radius_all(4)
                sb.set_border_width_all(3 if armed else 2)
                sb.border_color = Color(col.r, col.g, col.b, a)
                if armed:
                        sb.border_color = Color(1, 1, 1, 0.85)
                draw_style_box(sb, rect)


# ------------------------------------------------------------ geometry

func _wall_thickness() -> float:
        return _cell * 0.16


func _wall_length(o: String) -> Vector2:
        return Vector2(_cell * 2.0, _wall_thickness()) if o == "H" else Vector2(_wall_thickness(), _cell * 2.0)


func _wall_size(o: String) -> Vector2:
        return _wall_length(o)


func _wall_center(anchor: Vector2i) -> Vector2:
        # Both orientations are centered on the same 4-cell intersection.
        return _origin + Vector2((anchor.x + 1) * _cell, (anchor.y + 1) * _cell)


func _wall_rect(anchor: Vector2i, o: String) -> Rect2:
        var sz := _wall_length(o)
        return Rect2(_wall_center(anchor) - sz * 0.5, sz)


# ============================================================= inner nodes

class PawnNode:
        extends Node2D

        var color: Color
        var deep: Color
        var radius := 22.0
        var selected := false
        var character := "knight"
        var outfit := "classic"
        var wall_skin := "wood"
        var _phase := 0.0

        func _init(body: Color, body_deep: Color) -> void:
                color = body
                deep = body_deep
                z_index = 5

        func _process(delta: float) -> void:
                if selected:
                        _phase += delta
                        queue_redraw()

        func _draw() -> void:
                # Full character art (head, torso, legs, gear) in the player's
                # colors; rect sized from the board cell so it never covers
                # neighbouring cells.
                var r := radius
                var rect := Rect2(Vector2(-r * 1.05, -r * 1.45), Vector2(r * 2.1, r * 2.75))
                CharacterArtist.draw_character(self, rect, character, outfit, color, deep)
                # Selection pulse.
                if selected:
                        var pr := r * (1.30 + 0.07 * sin(_phase * 4.5))
                        draw_arc(Vector2(0, -r * 0.2), pr, 0, TAU, 48, Color(1, 1, 1, 0.85), 2.6, true)
                        draw_arc(Vector2(0, -r * 0.2), pr + 5.0, 0, TAU, 48,
                                Color(color.r, color.g, color.b, 0.35), 2.0, true)


class WallNode:
        extends Node2D

        var horizontal := true
        var owner_id := 0                 # 0 = system (black), 1 = red, 2 = blue
        var owner_skin := "wood"
        var broken := -1                  # -1 intact, 0/1 one segment gone, 2 both
        var _size := Vector2(128, 12)
        var _thickness := 12.0
        var _body: Color = Color()
        var _deep: Color = Color()
        var _sb := StyleBoxFlat.new()
        var anchor_pos := Vector2.ZERO

        func _init(is_horizontal: bool, p_owner: int = 0) -> void:
                horizontal = is_horizontal
                owner_id = p_owner
                anchor_pos = Vector2.ZERO
                _sb.set_corner_radius_all(4)
                _sb.shadow_color = Color(0, 0, 0.05, 0.32)
                _sb.shadow_size = 5
                _sb.shadow_offset = Vector2(0, 2)

        func set_wall_size(wall_len: Vector2, thickness: float) -> void:
                _size = wall_len
                _thickness = thickness
                queue_redraw()

        func refresh_colors() -> void:
                if owner_id == 0:
                        # SYSTEM wall: near-black slate with a cold steel edge —
                        # impossible to confuse with red / blue player walls.
                        _body = Color("181c28")
                        _deep = Color("0c0f16")
                else:
                        var palette: Array = CharacterArtist.wall_palette(owner_id, owner_skin)
                        _body = palette[0]
                        _deep = palette[1]
                _sb.bg_color = _body
                queue_redraw()

        func animate_in() -> void:
                modulate.a = 0.0
                scale = Vector2(1.0, 0.4) if horizontal else Vector2(0.4, 1.0)
                var tw := create_tween().set_parallel()
                tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
                tw.tween_property(self, "modulate:a", 1.0, 0.16)
                tw.tween_property(self, "scale", Vector2.ONE, 0.2)

        func _draw() -> void:
                var t := _thickness
                var half := _size * 0.5
                # Per-SEGMENT rects: seg 0 = first half along the wall axis,
                # seg 1 = second half. Destroyed segments leave a real gap.
                var seg_rects: Array = []
                if horizontal:
                        seg_rects = [
                                Rect2(Vector2(-half.x, -t * 0.5), Vector2(_size.x * 0.5, t)),
                                Rect2(Vector2(0.0, -t * 0.5), Vector2(_size.x * 0.5, t)),
                        ]
                else:
                        seg_rects = [
                                Rect2(Vector2(-t * 0.5, -half.y), Vector2(t, _size.y * 0.5)),
                                Rect2(Vector2(-t * 0.5, 0.0), Vector2(t, _size.y * 0.5)),
                        ]
                for seg in [0, 1]:
                        var gone: bool = broken == seg or broken == 2
                        if gone:
                                # Rubble dots mark the passable gap.
                                var r: Rect2 = seg_rects[seg]
                                var c: Vector2 = r.get_center()
                                draw_circle(c + Vector2(-_thickness * 0.25, 0), _thickness * 0.10,
                                        Color(_deep.r, _deep.g, _deep.b, 0.5))
                                draw_circle(c + Vector2(_thickness * 0.3, _thickness * 0.12), _thickness * 0.07,
                                        Color(_deep.r, _deep.g, _deep.b, 0.4))
                                continue
                        draw_style_box(_sb, seg_rects[seg])
                        # Soft-3D shading per segment (owner's deep tone + light edge).
                        var rr: Rect2 = seg_rects[seg]
                        if horizontal:
                                draw_line(Vector2(rr.position.x + 2, rr.end.y - 1.0),
                                        Vector2(rr.end.x - 2, rr.end.y - 1.0),
                                        Color(_deep.r, _deep.g, _deep.b, 0.75), 1.4, true)
                                draw_line(Vector2(rr.position.x + 2, rr.position.y + 1.0),
                                        Vector2(rr.end.x - 2, rr.position.y + 1.0),
                                        Color(1, 1, 1, 0.28), 1.4, true)
                                # Wood/stone skin seams + system rivets.
                                if owner_id == 0:
                                        draw_circle(Vector2(rr.get_center().x, rr.position.y + t * 0.5),
                                                t * 0.10, Color(0.55, 0.58, 0.68, 0.8))
                                elif owner_skin == "stone" or owner_skin == "metal":
                                        draw_line(Vector2(rr.end.x - 2.5, rr.position.y + 2),
                                                Vector2(rr.end.x - 2.5, rr.end.y - 2),
                                                Color(_deep.r, _deep.g, _deep.b, 0.6), 1.0, true)
                        else:
                                draw_line(Vector2(rr.end.x - 1.0, rr.position.y + 2),
                                        Vector2(rr.end.x - 1.0, rr.end.y - 2),
                                        Color(_deep.r, _deep.g, _deep.b, 0.75), 1.4, true)
                                draw_line(Vector2(rr.position.x + 1.0, rr.position.y + 2),
                                        Vector2(rr.position.x + 1.0, rr.end.y - 2),
                                        Color(1, 1, 1, 0.28), 1.4, true)
                                if owner_id == 0:
                                        draw_circle(Vector2(rr.position.x + t * 0.5, rr.get_center().y),
                                                t * 0.10, Color(0.55, 0.58, 0.68, 0.8))
                                elif owner_skin == "stone" or owner_skin == "metal":
                                        draw_line(Vector2(rr.position.x + 2, rr.end.y - 2.5),
                                                Vector2(rr.end.x - 2, rr.end.y - 2.5),
                                                Color(_deep.r, _deep.g, _deep.b, 0.6), 1.0, true)
