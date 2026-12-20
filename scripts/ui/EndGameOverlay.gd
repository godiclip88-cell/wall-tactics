# EndGameOverlay — post-match screen.
#
# Winner banner with colored pawn, match facts (moves, walls used, duration),
# record/points badges, confetti on a win, and the two standard actions.
class_name EndGameOverlay
extends Control

signal play_again_requested
signal main_menu_requested

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")

var _card: PanelContainer
var _banner_vb: VBoxContainer
var _rows_vb: VBoxContainer
var _badges_row: HBoxContainer
var _confetti: CPUParticles2D
var _last_summary := {}


func _ready() -> void:
        _build()
        var l := get_node_or_null("/root/L")
        if l != null and l.has_signal("locale_changed"):
                l.locale_changed.connect(func(_locale: String) -> void: call_deferred("_build"))


## Full (re)construction — also used for locale changes.
func _build() -> void:
        for child in get_children():
                child.queue_free()
        var summary := _last_summary
        var was_visible := visible

        theme = TB.shared()
        mouse_filter = Control.MOUSE_FILTER_STOP
        visible = false

        var dim := ColorRect.new()
        dim.color = Color(0.02, 0.03, 0.07, 0.8)
        dim.set_anchors_preset(Control.PRESET_FULL_RECT)
        dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(dim)

        _confetti = CPUParticles2D.new()
        _confetti.position = Vector2(360, -20)
        _confetti.amount = 90
        _confetti.lifetime = 2.6
        _confetti.one_shot = true
        _confetti.explosiveness = 0.95
        _confetti.direction = Vector2(0, 1)
        _confetti.spread = 55.0
        _confetti.gravity = Vector2(0, 420)
        _confetti.initial_velocity_min = 220.0
        _confetti.initial_velocity_max = 520.0
        _confetti.scale_amount_min = 3.0
        _confetti.scale_amount_max = 7.0
        var grad := Gradient.new()
        grad.colors = PackedColorArray([
                TB.COL_RED, TB.COL_PAWN_BLUE, TB.COL_PURPLE, TB.COL_GOLD, Color.WHITE,
        ])
        grad.offsets = PackedFloat32Array([0.0, 0.25, 0.5, 0.75, 1.0])
        _confetti.color_ramp = grad
        add_child(_confetti)

        var center := CenterContainer.new()
        center.set_anchors_preset(Control.PRESET_FULL_RECT)
        center.mouse_filter = Control.MOUSE_FILTER_IGNORE
        add_child(center)

        _card = PanelContainer.new()
        _card.theme_type_variation = "DarkPanel"
        center.add_child(_card)

        var vb := VBoxContainer.new()
        vb.custom_minimum_size = Vector2(480, 0)
        vb.add_theme_constant_override("separation", 14)
        _card.add_child(vb)

        _banner_vb = VBoxContainer.new()
        _banner_vb.add_theme_constant_override("separation", 6)
        vb.add_child(_banner_vb)

        _rows_vb = VBoxContainer.new()
        _rows_vb.add_theme_constant_override("separation", 8)
        vb.add_child(_rows_vb)

        _badges_row = HBoxContainer.new()
        _badges_row.alignment = BoxContainer.ALIGNMENT_CENTER
        _badges_row.add_theme_constant_override("separation", 8)
        vb.add_child(_badges_row)

        var btn_again := W.button(_loc("btn_play_again"), "BtnPrimary")
        btn_again.custom_minimum_size = Vector2(0, 58)
        btn_again.pressed.connect(func() -> void:
                visible = false
                play_again_requested.emit())
        vb.add_child(btn_again)

        var btn_menu := W.button(_loc("btn_main_menu"), "BtnGhost")
        btn_menu.custom_minimum_size = Vector2(0, 54)
        btn_menu.pressed.connect(func() -> void:
                visible = false
                main_menu_requested.emit())
        vb.add_child(btn_menu)

        if was_visible and not summary.is_empty():
                show_summary(summary)


## summary: {winner, mode, moves:{1,2}, walls_used:{1,2}, duration, record?}
func show_summary(summary: Dictionary) -> void:
        _last_summary = summary.duplicate(true)
        for child in _banner_vb.get_children():
                child.queue_free()
        for child in _rows_vb.get_children():
                child.queue_free()
        for child in _badges_row.get_children():
                child.queue_free()

        var winner := int(summary.get("winner", 0))
        var mode := str(summary.get("mode", "ai"))
        var pm := get_node_or_null("/root/PlayerManager")
        var winner_name := "%s (%s)" % [
                pm.name_of(winner) if pm != null else "P%d" % winner,
                pm.color_label_of(winner) if pm != null else "",
        ]

        # ---- banner
        var pawn := W.IconGlyph.new(W.Icon.PAWN, TB.COL_RED if winner == 1 else TB.COL_PAWN_BLUE)
        pawn.custom_minimum_size = Vector2(64, 64)
        pawn.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        _banner_vb.add_child(pawn)

        var title_text: String
        if mode == "challenge":
                title_text = _loc("challenge_win_title") if winner == 1 else _loc("challenge_lose_title")
        elif mode == "ai" or mode == "classic":
                # Classic tournament matches are vs-computer like AI matches:
                # the banner addresses the player directly.
                title_text = _loc("end_you_win") if not pm.is_ai(winner) else _loc("end_you_lose")
        else:
                title_text = _loc("end_winner_fmt") % winner_name
        var title := W.label(title_text, "Title")
        title.add_theme_color_override(
                "font_color",
                TB.COL_GOLD if (mode == "local" or (mode != "challenge" and not pm.is_ai(winner))
                        or (mode == "challenge" and winner == 1)) else TB.COL_TEXT_DIM)
        _banner_vb.add_child(title)

        var sub := W.label(winner_name, "Caption")
        _banner_vb.add_child(sub)

        # ---- rows
        var moves: Dictionary = summary.get("moves", {1: 0, 2: 0})
        var walls_used: Dictionary = summary.get("walls_used", {1: 0, 2: 0})
        var duration := int(summary.get("duration", 0))
        _rows_vb.add_child(_fact_row(_loc("end_moves"),
                "%s — %s  •  %s — %s" % [
                        _color_chip(1), _num(int(moves.get(1, 0))),
                        _color_chip(2), _num(int(moves.get(2, 0))),
                ]))
        _rows_vb.add_child(_fact_row(_loc("end_walls_used"),
                "%s — %s  •  %s — %s" % [
                        _color_chip(1), _num(int(walls_used.get(1, 0))),
                        _color_chip(2), _num(int(walls_used.get(2, 0))),
                ]))
        _rows_vb.add_child(_fact_row(_loc("end_duration"), _time(duration)))

        # ---- record / points badges
        var record: Dictionary = summary.get("record", {})
        if not record.is_empty():
                var delta := int(record.get("points_delta", 0))
                if delta != 0:
                        _badges_row.add_child(W.badge(
                                _loc("points_earned_fmt") % _num(delta),
                                TB.COL_PRIMARY if delta > 0 else TB.COL_DANGER))
                if bool(record.get("new_record", false)):
                        _badges_row.add_child(W.badge(_loc("new_record"), TB.COL_GOLD))
                if bool(record.get("level_up", false)):
                        _badges_row.add_child(W.badge(
                                _loc("level_up_fmt") % _num(int(record.get("level", 1))),
                                TB.COL_PURPLE))

        # ---- show + effects
        visible = true
        var is_loss: bool = mode != "local" and pm != null and pm.is_ai(winner)
        _confetti.emitting = not is_loss
        _card.pivot_offset = _card.size * 0.5
        _card.scale = Vector2(0.85, 0.85)
        _card.modulate.a = 0.0
        var tw := create_tween().set_parallel()
        tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
        tw.tween_property(_card, "scale", Vector2.ONE, 0.26)
        tw.tween_property(_card, "modulate:a", 1.0, 0.18)


func _fact_row(caption: String, value: String) -> HBoxContainer:
        var row := HBoxContainer.new()
        var cap := W.label(caption, "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        cap.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        row.add_child(cap)
        var val := W.label(value, "Body", HORIZONTAL_ALIGNMENT_RIGHT)
        row.add_child(val)
        return row


func _color_chip(pid: int) -> String:
        var pm := get_node_or_null("/root/PlayerManager")
        var color_name: String = pm.color_label_of(pid) if pm != null else ("red" if pid == 1 else "blue")
        return "● %s" % color_name


func _time(seconds: int) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("time_str"):
                return l.time_str(seconds)
        return "%02d:%02d" % [seconds / 60, seconds % 60]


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
