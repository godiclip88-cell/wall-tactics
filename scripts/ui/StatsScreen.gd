# StatsScreen — player profile statistics (points, level, records).
class_name StatsScreen
extends Control

signal back_requested

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")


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

        var margin := MarginContainer.new()
        margin.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        margin.add_theme_constant_override("margin_left", 28)
        margin.add_theme_constant_override("margin_right", 28)
        margin.add_theme_constant_override("margin_top", 18)
        margin.add_theme_constant_override("margin_bottom", 24)
        scroll.add_child(margin)

        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 12)
        margin.add_child(vb)

        # ---- header
        var header := HBoxContainer.new()
        vb.add_child(header)
        var back := W.icon_button(W.Icon.BACK, 50)
        back.pressed.connect(func() -> void: back_requested.emit())
        header.add_child(back)
        var title := W.label(_loc("stats_title"), "Title")
        title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        header.add_child(title)

        vb.add_child(W.spacer(true, 4))

        var sm := get_node_or_null("/root/SaveManager")
        var stats := {}
        var level := 1
        var progress := 0.0
        if sm != null and sm.has_method("level_for_points"):
                stats = sm.stats
                level = int(sm.level_for_points())
                progress = float(sm.level_progress())

        # ---- level card
        var level_card := W.card()
        vb.add_child(level_card)
        var lv := VBoxContainer.new()
        lv.add_theme_constant_override("separation", 8)
        level_card.add_child(lv)

        var lv_row := HBoxContainer.new()
        lv_row.add_theme_constant_override("separation", 14)
        lv.add_child(lv_row)
        var trophy := W.IconGlyph.new(W.Icon.TROPHY, TB.COL_GOLD)
        trophy.custom_minimum_size = Vector2(46, 46)
        lv_row.add_child(trophy)
        var lv_text := VBoxContainer.new()
        lv_text.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        lv_row.add_child(lv_text)
        var lvl_label := W.label("%s %s" % [_loc("stats_level"), _num(level)], "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        lv_text.add_child(lvl_label)
        var pts_label := W.label("%s: %s" % [_loc("stats_points"), _num(int(stats.get("points", 0)))], "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        lv_text.add_child(pts_label)

        var bar := ProgressBar.new()
        bar.max_value = 100
        bar.value = progress * 100.0
        bar.show_percentage = false
        bar.custom_minimum_size = Vector2(0, 10)
        var bg := StyleBoxFlat.new()
        bg.bg_color = Color(1, 1, 1, 0.12)
        bg.set_corner_radius_all(5)
        var fill := StyleBoxFlat.new()
        fill.bg_color = TB.COL_PURPLE
        fill.set_corner_radius_all(5)
        bar.add_theme_stylebox_override("background", bg)
        bar.add_theme_stylebox_override("fill", fill)
        lv.add_child(bar)

        vb.add_child(W.spacer(true, 4))

        # ---- numbers grid
        var grid := GridContainer.new()
        grid.columns = 2
        grid.add_theme_constant_override("h_separation", 12)
        grid.add_theme_constant_override("v_separation", 12)
        vb.add_child(grid)

        var games := int(stats.get("games", 0))
        var wins := int(stats.get("wins", 0))
        var losses := int(stats.get("losses", 0))
        var win_rate := 0.0
        if games > 0:
                win_rate = float(wins) / float(games) * 100.0
        var best_win := int(stats.get("best_win_moves", 0))

        grid.add_child(_stat_card(_loc("stats_games"), _num(games)))
        grid.add_child(_stat_card(_loc("stats_wins"), _num(wins)))
        grid.add_child(_stat_card(_loc("stats_losses"), _num(losses)))
        grid.add_child(_stat_card(_loc("stats_win_rate"), "%s%%" % _numf(win_rate, 0)))
        grid.add_child(_stat_card(_loc("stats_streak"), _num(int(stats.get("win_streak", 0)))))
        grid.add_child(_stat_card(_loc("stats_best_streak"), _num(int(stats.get("best_streak", 0)))))
        var best_text := _loc("stats_no_win_yet")
        if best_win > 0:
                best_text = "%s %s" % [_num(best_win), _loc("stats_moves_unit")]
        grid.add_child(_stat_card(_loc("stats_best_win"), best_text))
        grid.add_child(_stat_card(_loc("menu_points"), _num(int(stats.get("points", 0)))))
        grid.add_child(_stat_card(_loc("stats_walls_used_total"), _num(int(stats.get("walls_used_total", 0)))))
        grid.add_child(_stat_card(_loc("stats_challenges_done"), _num(int(stats.get("challenges_done", []).size()))))
        grid.add_child(_stat_card(_loc("stats_training_done"), _num(int(stats.get("training_lessons", []).size()))))

        # ---- per-difficulty section
        vb.add_child(W.spacer(true, 6))
        var section := W.label(_loc("stats_by_difficulty"), "Subtitle")
        vb.add_child(section)
        var diff_grid := GridContainer.new()
        diff_grid.columns = 3
        diff_grid.add_theme_constant_override("h_separation", 10)
        diff_grid.add_theme_constant_override("v_separation", 10)
        vb.add_child(diff_grid)
        var by_diff: Dictionary = stats.get("by_difficulty", {})
        for key in ["easy", "medium", "hard"]:
                var bucket: Dictionary = by_diff.get(key, {"games": 0, "wins": 0})
                var d_games := int(bucket.get("games", 0))
                var d_wins := int(bucket.get("wins", 0))
                var rate := 0.0
                if d_games > 0:
                        rate = float(d_wins) / float(d_games) * 100.0
                var detail := _loc("stats_games_fmt") % [_num(d_games), _num(d_wins)]
                diff_grid.add_child(_difficulty_card(_diff_name(key), detail, rate))


func _stat_card(caption: String, value: String) -> PanelContainer:
        var card := W.card()
        card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 2)
        card.add_child(vb)
        var cap := W.label(caption, "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(cap)
        var val := W.label(value, "Subtitle", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(val)
        return card


func _diff_name(key: String) -> String:
        match key:
                "easy":
                        return _loc("difficulty_easy")
                "hard":
                        return _loc("difficulty_hard")
        return _loc("difficulty_medium")


## Compact difficulty card: name, games/wins detail and a win-rate bar.
func _difficulty_card(title: String, detail: String, win_rate: float) -> PanelContainer:
        var card := W.card()
        card.size_flags_horizontal = Control.SIZE_EXPAND_FILL
        var vb := VBoxContainer.new()
        vb.add_theme_constant_override("separation", 4)
        card.add_child(vb)
        var name_lbl := W.label(title, "Body", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(name_lbl)
        var detail_lbl := W.label(detail, "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        detail_lbl.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
        vb.add_child(detail_lbl)
        var rate_lbl := W.label("%s%%" % _numf(win_rate, 0), "Caption", HORIZONTAL_ALIGNMENT_LEFT)
        vb.add_child(rate_lbl)
        var bar := ProgressBar.new()
        bar.max_value = 100
        bar.value = win_rate
        bar.show_percentage = false
        bar.custom_minimum_size = Vector2(0, 8)
        var bg := StyleBoxFlat.new()
        bg.bg_color = Color(1, 1, 1, 0.12)
        bg.set_corner_radius_all(4)
        var fill := StyleBoxFlat.new()
        fill.bg_color = TB.COL_PRIMARY
        fill.set_corner_radius_all(4)
        bar.add_theme_stylebox_override("background", bg)
        bar.add_theme_stylebox_override("fill", fill)
        vb.add_child(bar)
        return card


func _num(value: int) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("num"):
                return l.num(value)
        return str(value)


func _numf(value: float, decimals := 0) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("numf"):
                return l.numf(value, decimals)
        return String.num(value, decimals)


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key
