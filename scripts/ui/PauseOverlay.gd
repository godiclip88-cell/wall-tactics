# PauseOverlay — in-game pause menu.
#
# The tree is paused by MainController; this overlay runs with
# PROCESS_MODE_ALWAYS so its buttons keep working while paused.
class_name PauseOverlay
extends Control

signal resumed
signal restart_requested
signal main_menu_requested

const W := preload("res://scripts/ui/Widgets.gd")
const TB := preload("res://scripts/ui/ThemeBuilder.gd")

var _btn_sound: Button
var _card: PanelContainer


func _ready() -> void:
        theme = TB.shared()
        mouse_filter = Control.MOUSE_FILTER_STOP
        process_mode = Node.PROCESS_MODE_ALWAYS
        visible = false

        var dim := ColorRect.new()
        dim.color = Color(0, 0, 0, 0.66)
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
        vb.custom_minimum_size = Vector2(420, 0)
        vb.add_theme_constant_override("separation", 14)
        _card.add_child(vb)

        var pause_glyph := W.IconGlyph.new(W.Icon.PAUSE, TB.COL_GOLD)
        pause_glyph.custom_minimum_size = Vector2(48, 48)
        pause_glyph.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
        vb.add_child(pause_glyph)

        var title := W.label(_loc("pause_title"), "Title")
        vb.add_child(title)

        var btn_resume := W.button(_loc("btn_resume"), "BtnPrimary")
        btn_resume.custom_minimum_size = Vector2(0, 58)
        btn_resume.pressed.connect(func() -> void: resumed.emit())
        vb.add_child(btn_resume)

        var btn_restart := W.button(_loc("btn_restart"), "BtnGhost")
        btn_restart.custom_minimum_size = Vector2(0, 54)
        btn_restart.pressed.connect(func() -> void:
                visible = false
                restart_requested.emit())
        vb.add_child(btn_restart)

        _btn_sound = W.button(_sound_text(), "BtnGhost")
        _btn_sound.custom_minimum_size = Vector2(0, 54)
        _btn_sound.pressed.connect(_toggle_sound)
        vb.add_child(_btn_sound)

        var btn_menu := W.button(_loc("btn_main_menu"), "BtnGhost")
        btn_menu.custom_minimum_size = Vector2(0, 54)
        btn_menu.pressed.connect(func() -> void:
                visible = false
                main_menu_requested.emit())
        vb.add_child(btn_menu)

        var l := get_node_or_null("/root/L")
        if l != null and l.has_signal("locale_changed"):
                l.locale_changed.connect(func(_locale: String) -> void: call_deferred("_rebuild_texts", vb))


func open() -> void:
        visible = true
        _card.pivot_offset = _card.size * 0.5
        _card.scale = Vector2(0.88, 0.88)
        var tw := create_tween()
        tw.set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
        tw.tween_property(_card, "scale", Vector2.ONE, 0.2)


func close() -> void:
        visible = false


func _toggle_sound() -> void:
        var sm := get_node_or_null("/root/SaveManager")
        var current := true
        if sm != null and sm.has_method("get_setting"):
                current = bool(sm.get_setting("sound", true))
                sm.set_setting("sound", not current)
        _btn_sound.text = _sound_text()
        AudioManager.play("click")


func _sound_text() -> String:
        var sm := get_node_or_null("/root/SaveManager")
        var on := true
        if sm != null and sm.has_method("get_setting"):
                on = bool(sm.get_setting("sound", true))
        return "%s: %s" % [_loc("settings_sound"), _loc("on") if on else _loc("off")]


func _rebuild_texts(_vb: VBoxContainer) -> void:
        # Locale switched while paused (unlikely, but keep consistent).
        _btn_sound.text = _sound_text()


func _loc(key: String) -> String:
        var l := get_node_or_null("/root/L")
        if l != null and l.has_method("tr_key"):
                return l.tr_key(key)
        return key
